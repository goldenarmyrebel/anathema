# Anathema on an existing PS5 Linux host (experimental)

This is a QEMU guest compatibility experiment, not native PS5 support. Start with a
working x86-64 Linux userspace. This plan does not install or modify the Linux host,
console firmware, boot chain, or storage configuration.

## Preflight

Run as the account that would launch QEMU, without sudo:

```sh
uname -m
qemu-system-x86_64 --version
qemu-system-x86_64 -accel help
if test -c /dev/kvm && test -r /dev/kvm && test -w /dev/kvm; then
    printf '%s\n' 'KVM device is accessible; actual VM initialization still needs testing'
else
    printf '%s\n' 'KVM device missing or not accessible to this account'
fi
```

Use the matching x86-64 OVMF code and a disposable copy of its variables file. Use
an already-tested 27.3 image from your own local build. Record the loader, kernel
collection, image identity, and QEMU version. Keep the original image read-only and
put writes in a fresh overlay. Use only virtual disks and a virtual display; no
physical storage or device passthrough. Do not submit guest images with your report.

## First comparison

1. Confirm the pinned image boots on a known-good x86-64 Linux/QEMU control. Use the
   [existing Linux boot workflow](m27-linux.md) as a reference,
   not as instructions to rebuild an already-working image.
2. On the candidate host, check whether a trivial QEMU VM can actually initialize
   KVM. An available device or listed accelerator alone is not proof.
3. If KVM initializes, repeat the control guest configuration with the same assets,
   CPU model where supported, virtual devices, and a fresh overlay. If KVM does not
   initialize, record that failure; any TCG run is a separate functional smoke test,
   not a performance comparison.
4. Record the last confirmed milestone within five minutes: firmware/loader,
   kernel, root mount, login, or an interactive Finder opening a populated folder.
   Save local serial output. Report boot results separately from performance and
   do not infer native storage, graphics, or peripheral support.

Status: untested on PS5 hardware. This experiment does not require changes to the
Anathema loader, kernel, or host boot chain.
