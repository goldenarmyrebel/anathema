#include <cassert>
#include <cstdint>
#include <cstddef>
#include "ZenPad.h"
int main() {
    ZenPad pad;
    uint8_t p[50] = {4, 3, 100, 0, 100}, mouse[5]{};
    p[28] = 1;
    auto sample = [&] { return pad.convert(p, sizeof(p), mouse); };
    assert(!sample());
    p[2] += 2; assert(!sample());
    ++p[2]; assert(sample() && mouse[2] == 1);
    p[28] = 2; p[6] = 0x13; p[7] = 50; p[9] = 100;
    assert(!sample());
    p[4] -= 60; p[9] -= 60;
    assert(sample() && mouse[4] == 1 && !mouse[2] && !mouse[3]);
    p[4] += 60; p[9] += 60;
    assert(sample() && mouse[4] == 255);
    p[6] = 3; assert(!sample()); // duplicate ID
    p[28] = 1; p[2] = 221; assert(!sample());
    p[29] = 1; assert(sample() && mouse[1] == 1);
    p[1] = 2; assert(sample() && !mouse[1]); // lost confidence
    p[1] = 3; p[29] = 0; p[3] = 255; assert(!sample());
    p[28] = 6; assert(!sample());
    for (unsigned i = 0; i < 50; ++i) assert(!pad.convert(p, i, mouse));
    p[28] = 1; p[3] = 0; p[2] = 10;
    p[26] = 0xf0; p[27] = 0xff;
    assert(!sample());
    p[26] = 0x20; p[27] = 0; p[2] += 5;
    assert(sample() && mouse[2] == 1); // rollover and two residual units
    p[27] = 5; p[2] = 210; p[29] = 1;
    assert(sample() && mouse[1] == 1 && !mouse[2]); // click survives gap
    ++p[2]; assert(!sample()); // discarded old residual
    p[2] += 2; assert(sample() && mouse[2] == 1);
    p[28] = 2; p[6] = 0x13;
    assert(!sample());
    p[27] = 10; p[4] -= 80; p[9] -= 80;
    assert(!sample()); // stale pair must not scroll
    p[4] += 60; p[9] += 60;
    assert(sample() && mouse[4] == 255);
}
