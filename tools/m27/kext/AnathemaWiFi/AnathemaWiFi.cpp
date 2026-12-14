/* AnathemaWiFi, stage 1: find an Intel Wi-Fi card, read what silicon and radio it has, and publish
 * that in the registry. It does not load firmware or create a network interface yet
 * (tools/m27/drivers/WIFI.md has the stages). */
#include <IOKit/IOLib.h>
#include <IOKit/IOService.h>
#include <IOKit/pci/IOPCIDevice.h>
#include <IOKit/usb/IOUSBHostInterface.h>
#include "mediatek.h"

class AnathemaMediaTekBT : public IOService {
    OSDeclareDefaultStructors(AnathemaMediaTekBT)
public:
    IOService *probe(IOService *provider, SInt32 *score) override {
        auto usb = OSDynamicCast(IOUSBHostInterface, provider);
        if (!usb || !IOService::probe(provider, score)) return nullptr;
        auto config = reinterpret_cast<const UInt8 *>(usb->getConfigurationDescriptor());
        auto iface = reinterpret_cast<const UInt8 *>(usb->getInterfaceDescriptor());
        if (!config || !iface || config[0] < 9 || config[1] != 2) return nullptr;
        unsigned size = config[2] | (config[3] << 8);
        uintptr_t off = uintptr_t(iface) - uintptr_t(config);
        mt7925::HciEndpoints endpoints;
        if (off >= config[0] && off < size && mt7925::hci(iface, size - off, endpoints))
            IOLog("AnathemaMediaTekBT: HCI event=%02x ACL rx=%02x tx=%02x\n",
                  endpoints.events, endpoints.rx, endpoints.tx);
        else
            IOLog("AnathemaMediaTekBT: unsupported HCI descriptors\n");
        return nullptr; // Do not take ownership until firmware and HCI are ready.
    }
};
OSDefineMetaClassAndStructors(AnathemaMediaTekBT, IOService)

#define CSR_HW_REV   0x028
#define CSR_HW_RF_ID 0x09c

class AnathemaWiFi : public IOService
{
	OSDeclareDefaultStructors(AnathemaWiFi)
public:
	bool start(IOService *provider) override;
};

OSDefineMetaClassAndStructors(AnathemaWiFi, IOService)

static const struct { uint16_t id; const char *name; const char *family; } chips[] = {
	{ 0x08b1, "Wireless-AC 7260", "7000" }, { 0x08b2, "Wireless-AC 7260", "7000" },
	{ 0x095a, "Wireless-AC 7265", "7000" }, { 0x095b, "Wireless-AC 7265", "7000" },
	{ 0x24f3, "Wireless-AC 8260", "8000" }, { 0x24fd, "Wireless-AC 8265", "8000" },
	{ 0x2526, "Wireless-AC 9260", "9000" }, { 0x9df0, "Wireless-AC 9462/9560", "9000" },
	{ 0xa370, "Wireless-AC 9462/9560", "9000" }, { 0x31dc, "Wireless-AC 9462/9560", "9000" },
	{ 0x30dc, "Wireless-AC 9462/9560", "9000" },
	{ 0x2723, "Wi-Fi 6 AX200", "22000" }, { 0x02f0, "Wi-Fi 6 AX201", "22000" },
	{ 0x06f0, "Wi-Fi 6 AX201", "22000" }, { 0x34f0, "Wi-Fi 6 AX201", "22000" },
	{ 0x3df0, "Wi-Fi 6 AX201", "22000" }, { 0x43f0, "Wi-Fi 6 AX201", "22000" },
	{ 0x4df0, "Wi-Fi 6 AX201", "22000" }, { 0xa0f0, "Wi-Fi 6 AX201", "22000" },
	{ 0x2725, "Wi-Fi 6E AX210", "AX210" }, { 0x51f0, "Wi-Fi 6E AX211", "AX210" },
	{ 0x51f1, "Wi-Fi 6E AX211", "AX210" }, { 0x54f0, "Wi-Fi 6E AX211", "AX210" },
	{ 0x7a70, "Wi-Fi 6E AX211", "AX210" }, { 0x7af0, "Wi-Fi 6E AX211", "AX210" },
};

bool AnathemaWiFi::start(IOService *provider)
{
	if (!IOService::start(provider))
		return false;
	IOPCIDevice *pci = OSDynamicCast(IOPCIDevice, provider);
	if (!pci)
		return false;

	uint16_t dev = pci->configRead16(kIOPCIConfigDeviceID);
	const uint16_t vendor = pci->configRead16(kIOPCIConfigVendorID);
	if (vendor == 0x14c3 && dev == 0x7925) {
		mt7925::Transport t;
		if (mt7925::transport([pci](unsigned reg) { return pci->configRead8(reg); }, t))
			IOLog("AnathemaWiFi: MT7925 subsystem=%08x PCIe gen%u x%u MSI=%02x MSI-X=%02x\n",
			      pci->configRead32(0x2c), t.speed, t.lanes, t.msi, t.msix);
		else
			IOLog("AnathemaWiFi: MT7925 invalid PCIe link or capability chain\n");
		return false; // Leave unclaimed. Intel CSR offsets do not apply.
	}
	// WIFI_MOCK also matches QEMU's pci-testdev.
	if (vendor != 0x8086 && !(vendor == 0x1b36 && dev == 5)) return false;
	const char *name = "unknown device", *family = "?";
	for (unsigned i = 0; i < sizeof(chips) / sizeof(chips[0]); i++)
		if (pci->configRead16(kIOPCIConfigVendorID) == 0x8086 && chips[i].id == dev) {
			name = chips[i].name;
			family = chips[i].family;
		}

	pci->setMemoryEnable(true);
	IOMemoryMap *map = pci->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0);
	if (!map || map->getLength() < 0x1000) {
		IOLog("AnathemaWiFi: %s (%04x): no usable BAR0\n", name, dev);
		OSSafeReleaseNULL(map);
		return false;
	}
	volatile uint8_t *regs = (volatile uint8_t *)map->getVirtualAddress();
	uint32_t rev = *(volatile uint32_t *)(regs + CSR_HW_REV);
	uint32_t rf = *(volatile uint32_t *)(regs + CSR_HW_RF_ID);
	map->release();

	IOLog("AnathemaWiFi: %s (%04x) hw_rev=0x%08x rf_id=0x%08x\n", name, dev, rev, rf);
	setProperty("Chip", name);
	setProperty("Family", family);
	setProperty("HardwareRevision", rev, 32);
	setProperty("RadioID", rf, 32);
	registerService();
	return true;
}
