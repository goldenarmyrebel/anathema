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
