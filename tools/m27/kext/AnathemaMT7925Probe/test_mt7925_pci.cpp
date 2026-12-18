#include <cassert>
#include <cstring>
#include "mt7925_pci.h"
using namespace mt7925;
static void put16(uint8_t *c, unsigned o, unsigned v) { c[o] = (uint8_t)v; c[o + 1] = (uint8_t)(v >> 8); }
static void put32(uint8_t *c, unsigned o, uint32_t v) { put16(c, o, v & 0xffff); put16(c, o + 2, v >> 16); }
int main() {
    uint8_t c[kConfig]; memset(c, 0, sizeof c);
    put16(c, 0, 0x14c3); put16(c, 2, 0x7925); put16(c, 4, 0x0006); put16(c, 6, 0x0010);
    c[8] = 0; c[0x0b] = 2; c[0x0a] = 0x80;                       // network controller, other
    put16(c, 0x2c, 0x1043); put16(c, 0x2e, 0x1234);
    put32(c, 0x10, 0xfc800004); put32(c, 0x14, 0);                // 64-bit memory
    c[0x34] = 0x40;
    c[0x40] = 0x01; c[0x41] = 0x50;                               // power management
    c[0x50] = 0x05; c[0x51] = 0x70;                               // MSI
    c[0x70] = 0x10; c[0x71] = 0x00;                               // PCIe, last
    put32(c, 0x7c, 0x00000000 | 3 | 2 << 4 | 0x400);              // link cap: 8 GT/s, x2 (speed 3, width 2)
    put16(c, 0x82, 3 | 1 << 4);                                   // link status: 8 GT/s, x1 (it trained narrower)
    Inventory i; decode(c, i);
    assert(expected(i) && i.revision == 0 && i.baseClass == 2 && i.subVendor == 0x1043 && i.subDevice == 0x1234);
    assert(i.bar0Memory && i.bar0Is64 && !i.bar0Prefetch && i.bar0Base == 0xfc800000);
    assert(i.capCount == 3 && i.caps[0].id == 1 && i.caps[1].id == 5 && i.caps[2].id == 0x10 && i.caps[2].offset == 0x70);
    assert(i.hasPcie && i.pcieOffset == 0x70 && i.link.maxSpeed == 3 && i.link.maxWidth == 2 && i.link.speed == 3 && i.link.width == 1);
    assert(!i.capsLoop && gtenths(i.link.speed) == 80 && gtenths(9) == 0);
    put32(c, 0x14, 1); decode(c, i); assert(i.bar0Base == 0x1fc800000ull);
    // a list that goes round is not followed for ever
    c[0x71] = 0x40; decode(c, i); assert(i.capsLoop && i.capCount <= kMaxCaps);
    // a list that points at itself, one below 0x40, one off the end
    c[0x71] = 0x70; decode(c, i); assert(i.capsLoop);
    c[0x71] = 0; c[0x34] = 0x10; decode(c, i); assert(i.capsLoop && i.capCount == 0);
    // no capability list bit: nothing walked
    put16(c, 6, 0); c[0x34] = 0x40; decode(c, i); assert(i.capCount == 0 && !i.capsLoop);
    // another device is not ours; an I/O BAR is not memory
    put16(c, 2, 0x7922); put32(c, 0x10, 1); decode(c, i); assert(!expected(i) && !i.bar0Memory && !i.bar0Is64);
    return 0;
}
