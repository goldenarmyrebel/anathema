#include "capture_topology.h"
#include "zenbook_output.h"
#include <cassert>
#include <cstring>

struct Fixture {
    unsigned param(unsigned n, unsigned p) {
        if (p == 0x0c) return n == 8 ? 0x10 : 0x20;
        if (n == 2) return 0x100100;  // analog ADC
        if (n == 3) return 0x300100;  // selector
        if (n == 4) return 0x200100;  // mixer with cycle
        if (n == 9) return 0x100300;  // digital ADC
        return 0x400000;             // pin complex
    }
    unsigned verb12(unsigned n, unsigned verb, unsigned arg) {
        assert(verb == 0xF1C && arg == 0);
        return n == 7 ? 0x40000000 : 0x90a00000;
    }
    int connections(unsigned n, unsigned char *out, int cap) {
        assert(cap == 32);
        if (n == 2) { const unsigned char list[] = {3, 4, 99}; std::memcpy(out, list, 3); return 3; }
        if (n == 3) { const unsigned char list[] = {4, 5, 7, 8}; std::memcpy(out, list, 4); return 4; }
        if (n == 4) { const unsigned char list[] = {3, 5}; std::memcpy(out, list, 2); return 2; }
        if (n == 9) { out[0] = 6; return 1; }
        return 0;
    }
};

int main() {
    assert(anaZenbookCodec(0x10ec0294, 0x1df31043));
    assert(!anaZenbookCodec(0x10ec0294, 0x10431df3));
    assert(!anaZenbookCodec(0x10ec0295, 0x1df31043));
    assert(!anaOutputConnection(true, 0x15, 6));
    assert(anaOutputConnection(true, 0x15, 2));
    assert(anaOutputConnection(true, 0x15, 3));
    assert(anaOutputConnection(false, 0x15, 6));
    assert(anaOutputConnection(true, 0x14, 6));
    Fixture f;
    unsigned matches = 0;
    auto record = [&](unsigned adc, unsigned pin, unsigned cfg, unsigned pc, bool digital,
                      const AnaHDACaptureEdge *path, unsigned len) {
        assert(cfg == 0x90a00000 && pc == 0x20);
        if (adc == 2) {
            assert(len == 2);
            assert(path[0].consumer == 3 && path[0].source == 5 && path[0].index == 1);
            assert(path[1].consumer == 2 && path[1].source == 3 && path[1].index == 0);
            assert(pin == 5 && !digital && !(matches & 1)); matches |= 1; }
        else { assert(len == 1 && path[0].consumer == 9 && path[0].source == 6 && path[0].index == 0); assert(adc == 9 && pin == 6 && digital && !(matches & 2)); matches |= 2; }
    };
    anaHDACaptureRoutes(2, 8, f, record);
    assert(matches == 3);
    anaHDACaptureRoutes(255, 2, f, [](auto...) { assert(false); });
    anaHDACaptureRoutes(2, ~0u, f, [](auto...) { assert(false); });
    anaHDACaptureRoutes(2, 0, f, [](auto...) { assert(false); });
}
