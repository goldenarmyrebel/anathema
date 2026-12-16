# Zenbook port onto upstream main

Base: upstream `4d5065f`. Scope: ASUS Zenbook S 16 UM5606WA only. This local
branch ports diagnostics and targeted changes without replaying the old
core-integrate installer or changing upstream security settings.

- USB: xHCI inventory and reconnect-aware storage tracing. Inventory and
  completions do not measure serviced interrupts. Native root still stalls.
- Audio: ALC294 capture-candidate inventory on upstream azalia, plus offline
  acceptance tools. Old DAC routing was not imposed on the replacement driver;
  playback, bass, and microphone remain unverified on hardware.
- Input: guarded ACPI addresses and opt-in touchscreen versus touchpad
  identification and first HID call status. Call success is not a gesture.
- MediaTek: MT7925 offline preflight and USB Bluetooth model tests only. No
  changes to active device matching and no native Wi-Fi or pairing.
- Radeon 880M: experimental source and offline fixtures, not part of the
  default boot path. No proven acceleration, Metal support, or safe native probe.
- Windows QEMU profiling helpers do not establish laptop hardware support.

Offline Python and host C/C++ suites passed. No full macOS SDK, Windows installer
bundle, VM run on this port, or native build has been verified. Preserve Windows
and its internal NVMe. A checksum-matched installer input and a separately
vetted boot artifact are needed before the Seagate rebuild. Keep the old branch
and its handoff as the historical reference, not as a boot recommendation.

## 2026-12-16 native boot and driver review

Both supplied progress runs kept MSI. The first ended at the call to
ExitBootServices and the other at the start of IOMMU disable. Neither
contains a kernel log. Both added 16 old firmware tables as overrides.
Use the existing saved-table filter and keep firmware DMA protection on.
The beta backport also honors no-xintx and adds verbose high-GOP bands.
Blue, green, yellow and cyan show post-exit progress. Magenta means the
loader reached the jump, not that XNU ran.

A final-release loader on the beta VM rejected mismatched patches and exited
at 14 s. Do not mix kernel generations. With the rebuilt beta loader on
the pinned 26C5056a guest in a disposable USB overlay, WHPX 4 vCPU reached
root 46.5 s, launchd 52.2 s, loginwindow 95.0 s, Applications list and Dock
by 250 s and exited normally after 280 s. Wallpaper remained black.
No physical drive or firmware settings were changed. The 26C62 port
still needs a matching guest and a separate native test.

Local Mach-O builds passed for HDA, I2C HID, Platform and the separate
MT7925 probe. Synthetic azalia routing, ACPI, HID, MediaTek and Radeon
host tests passed. No physical device is verified. anpadpoll=1 bypasses GPIO
only on I2CC.ETPD at address 0x15, descriptor register 1. The optional
MT7925 diagnostic reads PCI capabilities and issues a USB status query.
Battery decoding handles 64-bit unknown values. Backlight initialization
uses the applicable firmware default if there is no current-level query.
Radeon checks staged CPU pages only. No GPU commands were issued.
