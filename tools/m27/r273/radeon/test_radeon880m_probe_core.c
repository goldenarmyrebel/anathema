#include "radeon880m_probe_core.h"
#include <assert.h>

int main(void)
{
    PciId virt = {0x1af4, 0x1050, 0x1af4, 0x1100};
    assert(virtio_vga(virt) && !zenbook(virt));
    assert(!virtio_vga((PciId){0x1002, 0x150e, 0x1043, 0x1df3}));
    assert(!virtio_vga((PciId){0x1af4, 0x1050, 0x1af4, 0x0001}));
    assert(zenbook((PciId){0x1002, 0x150e, 0x1043, 0x1df3}));
    assert(!zenbook((PciId){0x1002, 0x150e, 0x1043, 0x0001}));
    assert(!zenbook((PciId){0x1002, 0x150e, UINT32_MAX, UINT32_MAX}));
    assert(!zenbook((PciId){0x1b36, 0x000d, 0x1043, 0x1df3}));
    uint32_t words[256];
    for (uint32_t i = 0; i < 256; ++i) words[i] = 0xdeadbeefu;
    assert(first_bad_word(words, 256) == 0);
    for (uint32_t i = 0; i < 256; ++i) words[i] = probe_expected(i);
    assert(words[0] == 0x13579bdfu);
    assert(words[1] == 0x8d60e26fu);
    assert(first_bad_word(words, 256) == 256);
    words[127] ^= 1;
    assert(first_bad_word(words, 256) == 127);
    assert(valid_gpu_clock(0.01, 0.02));
    assert(!valid_gpu_clock(0, 0.02));
    assert(!valid_gpu_clock(0.02, 0.02));
    assert(!valid_gpu_clock(0.02, 0.01));
    assert(!valid_gpu_clock(0.02, INFINITY));
    assert(!valid_gpu_clock(NAN, 0.02));
}
