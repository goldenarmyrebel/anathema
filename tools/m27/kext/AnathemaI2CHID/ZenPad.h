#pragma once
// ASUF1209 precision report 4 -> existing 5-byte relative mouse report 1.
// Scale with residuals so slow moves accumulate. Never bridge contact changes.
struct ZenPad {
    unsigned ids = 0;
    uint16_t lastScan = 0;
    int x = 0, y = 0, rx = 0, ry = 0;
    bool pressed = false;
    static int step(int delta, int &residual, int scale) {
        int total = residual + delta;
        int value = total / scale;
        residual = total % scale;
        return value < -127 ? -127 : value > 127 ? 127 : value;
    }
    bool convert(const uint8_t *p, size_t n, uint8_t out[5]) {
        unsigned mask = 0, active = 0;
        int sx = 0, sy = 0;
        bool good = n == 50 && p[0] == 4 && p[28] <= 5;
        for (unsigned i = 0; good && i < p[28]; ++i) {
            const uint8_t *f = p + 1 + 5*i;
            if (!(f[0] & 2)) continue;
            unsigned id = f[0] >> 4;
            int a = f[1] | (f[2] << 8), b = f[3] | (f[4] << 8);
            if (!(f[0] & 1) || id > 5 || (mask & (1u << id)) ||
                a > 4762 || b > 3099 || ++active > 2) { good = false; break; }
            mask |= 1u << id;
            sx += a;
            sy += b;
        }
        if (!good) mask = 0;
        bool click = good && (p[29] & 1);
        bool change = click != pressed;
        pressed = click;
        out[0] = 1; out[1] = click; out[2] = out[3] = out[4] = 0;
        // A lost lift can leave the same contact ID at a distant position.
        // HID Scan Time uses 100 us ticks and wraps at 16 bits. Re-anchor
        // after a gap over 100 ms, preserving ordinary timestamp rollover.
        const uint16_t scan = good ? (uint16_t)(p[26] | (p[27] << 8)) : 0;
        const uint16_t elapsed = (uint16_t)(scan - lastScan);
        lastScan = scan;
        if (!mask || mask != ids || elapsed > 1000) {
            rx = ry = 0;
        } else if (active == 1) {
            out[2] = (uint8_t)step(sx - x, rx, 3);
            out[3] = (uint8_t)step(sy - y, ry, 3);
        } else {
            // Sum of two coordinates, 60 units per finger per wheel tick.
            out[4] = (uint8_t)step(y - sy, ry, 120);
        }
        ids = mask; x = sx; y = sy;
        return change || out[2] || out[3] || out[4];
    }
};
