// Initial native Radeon driver component: opt-in inventory only. Never claims the device,
// enables bus mastering, changes its power state, maps the BAR, or writes registers.
#include <IOKit/IOLib.h>
#include <IOKit/IOService.h>
#include <IOKit/pci/IOPCIDevice.h>
#include <pexpert/pexpert.h>
#include "radeon_zenbook_id.h"

#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
#include "radeon_iokit_scratch_dma.h"
#endif

class AnathemaRadeonProbe : public IOService {
    OSDeclareDefaultStructors(AnathemaRadeonProbe)
#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
    anathema_radeon::IokitScratchDma scratch_;
#endif
public:
    IOService *probe(IOService *provider, SInt32 *score) override;
#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
    bool start(IOService *provider) override;
#endif
};

OSDefineMetaClassAndStructors(AnathemaRadeonProbe, IOService)

IOService *AnathemaRadeonProbe::probe(IOService *provider, SInt32 *) {
    unsigned flag=0;
#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
    constexpr auto arg = "anradeondmacheck";
#else
    constexpr auto arg = "anradeonprobe";
#endif
    if (!PE_parse_boot_argn(arg, &flag, sizeof(flag)) || flag != 1) return nullptr;
    auto *gpu = OSDynamicCast(IOPCIDevice, provider);
    if (!gpu) return nullptr;
    const auto id=anathema_radeon::PciIdentity{
        gpu->configRead16(kIOPCIConfigVendorID), gpu->configRead16(kIOPCIConfigDeviceID),
        gpu->configRead16(0x2c), gpu->configRead16(0x2e),
        gpu->configRead8(0x08), gpu->configRead32(0x08)>>8
    };
    if (!anathema_radeon::exact_zenbook(id)) return nullptr;
    IOLog("AnathemaRadeonProbe: %04x:%04x subsystem %04x:%04x rev %02x; firmware display unchanged, no GPU queue\n",
          id.vendor,id.device,id.subsystem_vendor,id.subsystem_device,id.revision);
#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
    return this; // Separate match category in the diagnostic bundle only.
#else
    return nullptr;
#endif
}

#if defined(ANATHEMA_RADEON_DMA_DIAGNOSTIC)
bool AnathemaRadeonProbe::start(IOService *provider) {
    // One shot, even if IOKit rematches. Run in the matching thread, not
    // in probe, an interrupt routine, or a workloop gate.
    static unsigned tried = 0;
    if (__atomic_exchange_n(&tried, 1u, __ATOMIC_RELAXED)) return false;
    using anathema_radeon::ScratchDmaResult;
    const auto result = scratch_.prepare_for_device(provider);
    const bool staged = result == ScratchDmaResult::Ready && scratch_.stage_uninstalled_ring();
    const bool cleaned = scratch_.close(false, false); // never exposed a GPU VA
    if (!cleaned) {
        // Quarantine a single retained diagnostic instance until reboot.
        retain();
        IOLog("AnathemaRadeonProbe: DMA diagnostic cleanup incomplete; backing retained; no GPU command\n");
        return false;
    }
    const char *status = "allocation-failed";
    if (result == ScratchDmaResult::Ready)
        status = staged ? "idle-ring-sync-and-cleanup-ok" : "idle-ring-stage-or-sync-failed";
    else if (result == ScratchDmaResult::NoDeviceMapper) status = "no-device-mapper";
    else if (result == ScratchDmaResult::WrongDevice) status = "wrong-device";
    else if (result == ScratchDmaResult::InvalidInput) status = "invalid-state";
    IOLog("AnathemaRadeonProbe: DMA diagnostic %s; no GPU command\n", status);
    return false; // no lasting service attachment and no display takeover
}
#endif
