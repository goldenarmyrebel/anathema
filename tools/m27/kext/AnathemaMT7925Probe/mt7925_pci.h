#pragma once
// MT7925 (PCI 14c3:7925) inventory from config space alone: what the card says about itself, before anything is written.
// Pure C++ so the host test can run it. Reads nothing and writes nothing by itself: it decodes a 256-byte copy.
#include <stdint.h>
#include <stddef.h>

namespace mt7925 {

enum : uint16_t { kVendor = 0x14c3, kDevice = 0x7925 };
enum : unsigned { kConfig = 256, kMaxCaps = 16 };

struct Cap { uint8_t id, offset; };
struct Link { uint8_t maxSpeed, maxWidth, speed, width; };   // speed: 1 2.5, 2 5, 3 8, 4 16 GT/s
struct Inventory {
    uint16_t vendor, device, command, status, subVendor, subDevice;
    uint8_t revision, progIf, subClass, baseClass;
    uint32_t bar0;                       // as the firmware left it (bit 0 memory/io, bits 2:1 type, 3 prefetch)
    bool bar0Memory, bar0Is64, bar0Prefetch;
    uint64_t bar0Base;                   // with the upper dword when it is 64-bit
    Cap caps[kMaxCaps];
    unsigned capCount;
    bool hasPcie;
    uint8_t pcieOffset;
    Link link;
    bool capsLoop;                       // the capability list went round or left the config space: not trusted
};

static inline uint16_t get16(const uint8_t *c, unsigned o) { return (uint16_t)(c[o] | c[o + 1] << 8); }
static inline uint32_t get32(const uint8_t *c, unsigned o) { return get16(c, o) | (uint32_t)get16(c, o + 2) << 16; }

static inline bool expected(const Inventory &i) { return i.vendor == kVendor && i.device == kDevice; }

static inline void decode(const uint8_t cfg[kConfig], Inventory &i) {
    i = Inventory{};
    i.vendor = get16(cfg, 0x00); i.device = get16(cfg, 0x02);
    i.command = get16(cfg, 0x04); i.status = get16(cfg, 0x06);
    i.revision = cfg[0x08]; i.progIf = cfg[0x09]; i.subClass = cfg[0x0a]; i.baseClass = cfg[0x0b];
    i.subVendor = get16(cfg, 0x2c); i.subDevice = get16(cfg, 0x2e);
    i.bar0 = get32(cfg, 0x10);
    i.bar0Memory = !(i.bar0 & 1);
    i.bar0Is64 = i.bar0Memory && (i.bar0 >> 1 & 3) == 2;
    i.bar0Prefetch = i.bar0Memory && (i.bar0 & 8);
    i.bar0Base = (uint64_t)(i.bar0 & ~0xfu) | (i.bar0Is64 ? (uint64_t)get32(cfg, 0x14) << 32 : 0);
    if (!(i.status & 0x10)) return;                       // no capability list
    unsigned p = cfg[0x34] & ~3u;
    for (unsigned n = 0; p && n < 48; ++n) {
        if (p < 0x40 || p + 2 > kConfig) { i.capsLoop = true; return; }
        if (i.capCount < kMaxCaps) i.caps[i.capCount++] = {cfg[p], (uint8_t)p};
        if (cfg[p] == 0x10 && !i.hasPcie) {
            i.hasPcie = true; i.pcieOffset = (uint8_t)p;
            if (p + 0x14 <= kConfig) {
                const uint32_t lcap = get32(cfg, p + 0x0c);
                const uint16_t lsta = get16(cfg, p + 0x12);
                i.link = {(uint8_t)(lcap & 15), (uint8_t)(lcap >> 4 & 63), (uint8_t)(lsta & 15), (uint8_t)(lsta >> 4 & 63)};
            }
        }
        const unsigned next = cfg[p + 1] & ~3u;
        if (next == p) { i.capsLoop = true; return; }
        p = next;
    }
    if (p) i.capsLoop = true;                             // 48 steps and still going
}

// 2.5, 5, 8, 16 GT/s as tenths: 25, 50, 80, 160 (0 when unknown)
static inline unsigned gtenths(unsigned speed) {
    static const unsigned t[] = {0, 25, 50, 80, 160, 320};
    return speed < sizeof(t) / sizeof(t[0]) ? t[speed] : 0;
}

}  // namespace mt7925
