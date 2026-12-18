// MT7925 Wi-Fi inventory. Opt in with a boot-arg, never claims the card, never changes its power state, never enables bus
// mastering, never writes a register of the chip.
//   anmt7925probe=1  config space only: IDs, class, command, BAR0 as the firmware left it, the capability list, the PCIe
//                    link (speed and width, maximum and trained), and the 256 bytes.
//   anmt7925probe=2  and then BAR0 read-only: it sets memory space on (the one write, to the command register, without which
//                    the card does not answer) and reads a fixed list of dwords. 0xffffffff for all of them means the
//                    card is not answering (powered down, or the address map differs); that is the answer step 1 of
//                    docs/zenbook-mt7925-scope.md wants.
#include <IOKit/IOLib.h>
#include <IOKit/IOService.h>
#include <IOKit/pci/IOPCIDevice.h>
#include <pexpert/pexpert.h>
#include "mt7925_pci.h"

class AnathemaMT7925Probe : public IOService {
    OSDeclareDefaultStructors(AnathemaMT7925Probe)
public:
    IOService *probe(IOService *provider, SInt32 *score) override;
};
OSDefineMetaClassAndStructors(AnathemaMT7925Probe, IOService)

// BAR0 offsets of the MT7921's map (mt76_regs.h) that are plain BAR0 addresses: WFDMA0 (the host DMA engine: reset,
// interrupt status and enable, global config, the first ring), PCIE_MAC (0x10000 +), CONN_INFRA host CSR and the L1 remap
// window. Whether they mean the same on connac3 is what the reads show. Dwords only, no side effect on a normal register.
static const uint32_t kReads[] = {
    0x000000, 0x000004, 0x010000, 0x010188, 0x010194,
    0x0d4100, 0x0d41f0, 0x0d4200, 0x0d4204, 0x0d4208, 0x0d4300, 0x0d4304, 0x0d4308, 0x0d430c,
    0x0e0000, 0x0f0000, 0x0fe24c,
};

IOService *AnathemaMT7925Probe::probe(IOService *provider, SInt32 *) {
    unsigned mode = 0;
    if (!PE_parse_boot_argn("anmt7925probe", &mode, sizeof(mode)) || (mode != 1 && mode != 2)) return nullptr;
    auto *card = OSDynamicCast(IOPCIDevice, provider);
    if (!card) return nullptr;
    // the config space is read first and the time it takes is logged: a probe that "prints nothing" and a probe that never
    // returns look the same from outside, and the card sits behind a link that may be asleep
    // The first native boot showed the card answering at 0.4 s (kernel enumeration) and a config read at 21.7 s taking 14.7 s and
    // returning ffffffff: the link was down by then, and that read blocked the matching thread (and the input drivers behind it).
    // So the bus is only touched with anmt7925cfg=1. Without it the probe logs what the registry already holds, and the
    // card's power state, and leaves.
    IOLog("AnathemaMT7925Probe: probe entered (mode %u), power state %u\n", mode, (unsigned)card->getPowerState());
    unsigned cfgArg = 0;
    if (!PE_parse_boot_argn("anmt7925cfg", &cfgArg, sizeof(cfgArg)) || cfgArg != 1) {
        const char *keys[] = { "vendor-id", "device-id", "subsystem-vendor-id", "subsystem-id", "revision-id", "class-code" };
        for (const char *k : keys) {
            OSData *d = OSDynamicCast(OSData, card->getProperty(k));
            uint32_t v = 0;
            if (d && d->getLength() >= 4) memcpy(&v, d->getBytesNoCopy(), 4);
            IOLog("AnathemaMT7925Probe: registry %s %08x\n", k, (unsigned)v);
        }
        IOLog("AnathemaMT7925Probe: config space not read (add anmt7925cfg=1 to read it)\n");
        return nullptr;
    }
    IOLog("AnathemaMT7925Probe: reading config space\n");
    uint64_t t0 = mach_absolute_time();
    uint8_t cfg[mt7925::kConfig];
    for (unsigned o = 0; o < sizeof(cfg); o += 4) {
        const uint32_t v = card->configRead32(o);
        cfg[o] = (uint8_t)v; cfg[o + 1] = (uint8_t)(v >> 8); cfg[o + 2] = (uint8_t)(v >> 16); cfg[o + 3] = (uint8_t)(v >> 24);
    }
    {
        uint64_t ns = 0;
        absolutetime_to_nanoseconds(mach_absolute_time() - t0, &ns);
        IOLog("AnathemaMT7925Probe: config read took %llu us, vendor/device dword %08x\n", (unsigned long long)(ns / 1000),
              (unsigned)cfg[0] | (unsigned)cfg[1] << 8 | (unsigned)cfg[2] << 16 | (unsigned)cfg[3] << 24);
    }
    mt7925::Inventory i;
    mt7925::decode(cfg, i);
    if (!mt7925::expected(i)) { IOLog("AnathemaMT7925Probe: not the card (vendor %04x device %04x), leaving\n", i.vendor, i.device); return nullptr; }
    IOLog("AnathemaMT7925Probe: %04x:%04x subsystem %04x:%04x rev %02x class %02x%02x%02x command %04x status %04x\n",
          i.vendor, i.device, i.subVendor, i.subDevice, i.revision, i.baseClass, i.subClass, i.progIf, i.command, i.status);
    IOLog("AnathemaMT7925Probe: BAR0 %08x: %s%s%s base %llx\n", i.bar0, i.bar0Memory ? "memory" : "i/o",
          i.bar0Is64 ? " 64-bit" : "", i.bar0Prefetch ? " prefetchable" : "", (unsigned long long)i.bar0Base);
    for (unsigned n = 0; n < i.capCount; ++n)
        IOLog("AnathemaMT7925Probe: capability %02x at %02x\n", i.caps[n].id, i.caps[n].offset);
    if (i.capsLoop) IOLog("AnathemaMT7925Probe: the capability list is broken (loop or outside config space)\n");
    if (i.hasPcie)
        IOLog("AnathemaMT7925Probe: PCIe at %02x: link up to %u.%u GT/s x%u, trained at %u.%u GT/s x%u\n", i.pcieOffset,
              mt7925::gtenths(i.link.maxSpeed) / 10, mt7925::gtenths(i.link.maxSpeed) % 10, i.link.maxWidth,
              mt7925::gtenths(i.link.speed) / 10, mt7925::gtenths(i.link.speed) % 10, i.link.width);
    for (unsigned o = 0; o < sizeof(cfg); o += 16) {
        IOLog("AnathemaMT7925Probe: cfg %02x: %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x\n", o,
              cfg[o+3], cfg[o+2], cfg[o+1], cfg[o], cfg[o+7], cfg[o+6], cfg[o+5], cfg[o+4],
              cfg[o+11], cfg[o+10], cfg[o+9], cfg[o+8], cfg[o+15], cfg[o+14], cfg[o+13], cfg[o+12]);
    }
    if (mode == 2 && i.bar0Memory) {
        card->setMemoryEnable(true);
        IOMemoryMap *map = card->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0);
        if (!map) {
            IOLog("AnathemaMT7925Probe: BAR0 could not be mapped\n");
        } else {
            const uint64_t size = map->getLength();
            volatile uint32_t *base = (volatile uint32_t *)map->getVirtualAddress();
            IOLog("AnathemaMT7925Probe: BAR0 mapped, %llu bytes\n", (unsigned long long)size);
            for (unsigned n = 0; n < sizeof(kReads) / sizeof(kReads[0]); ++n) {
                if ((uint64_t)kReads[n] + 4 > size) { IOLog("AnathemaMT7925Probe: bar0 %06x: outside the mapping\n", kReads[n]); continue; }
                IOLog("AnathemaMT7925Probe: bar0 %06x: %08x\n", kReads[n], base[kReads[n] / 4]);
            }
            map->release();
        }
    }
    return nullptr;        // inventory only: never claims the card
}
