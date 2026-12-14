#pragma once

// Parent and selector index for each widget in the discovered path.
struct AnaHDACaptureEdge { unsigned char consumer, source, index; };

// HDA connection lists point from a consumer widget to its input sources.
// Inspect capture paths without setting a selector, pin bias, or stream.
template <class Read, class Report>
void anaHDACaptureRoutes(unsigned first, unsigned count, Read &read, Report report)
{
    if (!count || first >= 256 || count > 256 - first)
        return;
    const unsigned end = first + count;
    for (unsigned adc = first; adc < end; ++adc) {
        const unsigned wc = read.param(adc, 0x09);
        if (((wc >> 20) & 15) != 1)
            continue;
        unsigned char queue[256] = {};
        bool seen[256] = {};
        unsigned char parent[256] = {}, index[256] = {};
        AnaHDACaptureEdge path[256];
        unsigned head = 0, tail = 1;
        queue[0] = (unsigned char)adc;
        seen[adc] = true;
        while (head < tail) {
            const unsigned node = queue[head++];
            const unsigned caps = node == adc ? wc : read.param(node, 0x09);
            const unsigned kind = (caps >> 20) & 15;
            if (kind == 4) {
                const unsigned pinCaps = read.param(node, 0x0c);
                const unsigned cfg = read.verb12(node, 0xF1C, 0);
                if (((cfg >> 30) & 3) != 1 && (pinCaps & 0x20)) {
                    unsigned length = 0;
                    for (unsigned n = node; n != adc; n = parent[n])
                        path[length++] = {parent[n], (unsigned char)n, index[n]};
                    report(adc, node, cfg, pinCaps, (wc & 0x200) != 0, path, length);
                }
                continue;
            }
            if (!(caps & 0x100) || (node != adc && kind != 2 && kind != 3))
                continue;
            unsigned char links[32];
            const int n = read.connections(node, links, 32);
            for (int i = 0; i < n && i < 32; ++i) {
                const unsigned link = links[i];
                if (link < first || link >= end || seen[link])
                    continue;
                seen[link] = true;
                parent[link] = (unsigned char)node;
                index[link] = (unsigned char)i;
                queue[tail++] = (unsigned char)link;
            }
        }
    }
}
