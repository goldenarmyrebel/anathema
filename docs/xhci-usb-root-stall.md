# Diagnosing xHCI USB root stalls

When the firmware sees a USB disk but macOS waits for its root device, separate
USB enumeration, the first completed block read, APFS publication, and root
mount. A disk appearing in the log does not show that its I/O is completing.
Record the loader and OS build, the controller PCI address, USB transport, and
whether the test was native or virtual. Keep the image and port fixed when
comparing interrupt modes.

## A controlled comparison

On a disposable Windows QEMU/WHPX guest with a macOS 27.3 beta (26C5056a)
collection, the same virtual USB image produced:

| Interrupt selection and completion routing | First observed reads | BSD root | launchd |
| --- | ---: | ---: | ---: |
| Forced INTx, original routing | None during observation | Not reached | Not reached |
| Stock MSI, original routing | 3 s into storage tracing | 48.09 s | 53.75 s |
| Forced INTx, primary completion ring | 3 s into storage tracing | 48.17 s | 55.30 s |
| Stock MSI, primary completion ring | 3 s into storage tracing | 48.42 s | 54.08 s |

Root and launchd times are elapsed host timings; the first-read time is
relative to the guest storage tracer. The primary-ring experiment routed
control and bulk transfer completions to interrupter 0, without changing
isochronous transfers. Stock MSI already passed in this VM, so this matrix
does not show that primary routing is required under MSI.

## Native result and limits

An ASUS Zenbook S 16 UM5606WA booted from a Seagate Expansion
(`0bc2:231a`) attached to AMD xHCI `1022:151f` at `c6:00.0`. A single
reported native beta run reached the menu bar and Dock with stock interrupt
selection, primary-ring routing, and IOMMU left enabled. The bootloader
change was applied in memory; the files containing the kernel and kext
collection on the disk were not replaced. There is no matched native
counter trace or repeat cold-boot result yet.

This is a beta-build result, not evidence that the routing change applies
to the driver in 26C62 or later. Do not generalize the experimental layout
to another build without verifying its driver and testing that a mismatch
leaves the collection unchanged. For native follow-up, capture the
controller and boot logs before another run overwrites them. Compare
completed transfers against serviced interrupts on the same controller;
an unavailable counter is not zero. Leave IOMMU and unrelated firmware
settings alone for the repeat test.
