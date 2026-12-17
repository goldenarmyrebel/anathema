#pragma once
#include "../AnathemaRadeonProbe/radeon_zenbook_id.h"

extern "C" boolean_t PE_parse_boot_argn(const char *, void *, int);

// Only the existing software display pipe. Never program the Radeon.
static inline bool allowDisplayProvider(IOService *provider)
{
    auto *pci = OSDynamicCast(IOPCIDevice, provider);
    if (!pci) return false;
    unsigned vendor = pci->configRead16(0), device = pci->configRead16(2);
    if (vendor == 0x1234 && device == 0x1111) return true;
    unsigned enabled = 0;
    if (!PE_parse_boot_argn("anzenpipe", &enabled, sizeof(enabled)) || enabled != 1)
        return false;
    return anathema_radeon::exact_zenbook({vendor, device, pci->configRead16(0x2c),
        pci->configRead16(0x2e), pci->configRead8(8), pci->configRead32(8) >> 8});
}
