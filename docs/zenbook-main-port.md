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

## December 17 — Zenbook software display trial

Branch zenbook-graphics-182588e merges upstream/main 182588e. The experimental
AnathemaAccel services accept the existing virtual VGA device or, with
anzenpipe=1, the exact Zenbook PCI identity 1002:150e, subsystem 1043:1df3,
revision c4, class 038000. This enables software display service matching.
It does not upload firmware, own a GPU queue or implement Metal. The shadow
copy path validates the frame before touching the display, compares cached
rows and writes changed 256-byte chunks. A 2880x1800 fixture checks a full
20,736,000-byte copy, an unchanged frame, one changed pixel, pitch padding,
partial surfaces, short mappings and operation without shadow memory.

Run the portable checks from tools/m27/kext/AnathemaAccel on Linux.

```sh
set -e
tmp=$(mktemp -d)
for t in test_display_provider.cpp test_scanout.cpp; do
    clang++ -std=c++17 -O1 -Wall -Wextra -Werror -fsanitize=address,undefined "$t" -o "$tmp/test"
    "$tmp/test"
done
```

Run sh tools/m27/zenbook-check.sh from a copy of this checkout in macOS.
Check hw.activecpu, hw.memsize, service presence and display details separately.
A service match does not establish frame delivery. Look for anathema-dp
transaction and scanout counters while opening or moving a window. Driver
messages may be unavailable to a normal user. The Wi-Fi port list only
reports published interfaces. MT7925 PCI detection does not establish network
association. The 26C5056a trial uses a cached beta diagnostic Wi-Fi bundle
and the early CPU registration driver. Do not use the main installer to
reproduce the beta trial without verifying its kernel and asset versions.

## December 17 — VirtIO and input experiments

The user confirmed the uncapped Seagate trial reached the desktop. Input
remained jerky with no gestures. Active processor count, memory and native
GPU execution have not been measured. No new Seagate writes in this session.

The Windows QEMU runner accepts --video virtio-vga-gl, --video virtio-vga
or --video VGA+virtio-gpu-gl with the same video string in the pin. Use
--cpus 20 --zenbook-io for the Zenbook lab configuration. The latter uses
PS/2 input, silent HDA and a late Applications/List view check. The default
remains standard VGA with four virtual processors. Use
python tools/m27/r273/virtio_display_report.py RUN_DIR to separate PCI
enumeration, guest driver logs and command counts. A missing serial marker
may be interleaved or lost. Counts include firmware. Neither QMP screenshots
nor fence responses alone demonstrate 3D or Metal execution.

All runs used 6144 MiB WHPX, QEMU 11.1, 20 vCPUs, disposable overlays and
a 280 s final frame. Primary VirtIO VGA GL runs ended on the text console.
- jyf7hylp baseline, no Anathema graphics match.
- by3e693v anvirtpipe=1, graphics service with IONDRVFramebuffer.
- 8t3vcuxc same flag with AnathemaFB, 1280x800 and 15 modes. The display
  machine never logged the found_framebuffer callback or pipe initialization.
- zo1mbeqd synthetic QEMU EDID experiment, no desktop improvement. Fixture
  archived with the VM logs. No fake monitor block in the driver.
In each primary run QEMU logged virgl 0 and no context submissions. Keep
anvirtpipe disabled outside these tests. The new --virtio Metal probe option
requires a macOS SDK build and a matching guest Metal provider.

ASUF1209 testing uses anpadgesture=1 only on I2CC.ETPD at 0x15 with register 1
and 52-byte maximum I2C input. Windows local HID parsing confirmed report 4
with five contact slots and feature report 3 for input mode. The host tests
cover pointer movement, click release, confidence, invalid reports and
two-finger vertical scrolling. This translates into relative mouse reports.
No pinch, swipe or native gesture stack. Cross-built in ~/zenpad.KCj9KZ.
No native feature request or deployment yet.

anpadgesture=2 (new, host-tested and cross-built only): the same pad, but its up to five
contacts go to Apple's own multitouch stack as an Apple "Trackpad Intel MT2"
(AnathemaPadDevice, ZenTrackpad.h), for two-finger scroll and zoom, rotate, smart
zoom, three- and four-finger swipes, five-finger pinch, tap, drag and secondary
click. The image needs M27_LAPTOP=1 M27_MULTITOUCH=1 (70-stick-portable.sh). On the
first boot read the log lines "AnathemaI2CHID: trackpad: host get/set report ...":
they say what Apple's driver asked for. anpadpoll=1 is still needed as before.

antouch=1 (new, host-tested and cross-built only): the ELAN9008 touchscreen on I2CA.TPL0 as an
absolute pointer, with tap, drag and two-finger scroll (ZenTouch.h); M27_TOUCHSCREEN=1 in
70-stick-portable.sh. Report 1: five contacts of 11 bytes, X 0..3984, Y 0..2256. Unknown until
a boot: whether the pointer lands where the finger is, and whether the screen answers at all.

PR 274 (xusb-primary): its six patch sites and the addTD anchor all match AppleUSBXHCI in the
27.3 KDK build 26C60 (x86_64; the anchor is unique at 0x3c32). Not tested on a boot.

MT7925 firmware files from linux-firmware 15110556531b are in WSL
~/mt7925-local.eTDBic only. check_mt7925_transfer.py verifies the pinned
files and exercises six regions, 314 chunks, 1275712 bytes with an offline
sink. No PCI firmware upload, association or radio operation was tested.

The dual-adapter control ttlvrahj used the unchanged zen-all-wifi guest
with standard VGA and a secondary virtio-gpu-gl-pci display controller.
The standard VGA pipe initialized but no desktop was visible at 280 s.
Two 640x480 VirtIO 2D setups, two control 0x103 errors 0x1203 and two
fence replies were logged. These could be firmware traffic. No context
submission, no VirGL feature enablement, no accelerated output verified.
The 7na03dg_ non-GL VirtIO VGA run used the same collection as 8t3vcuxc
and also ended on the text console. Neither test justifies replacing VGA.
Next isolate why dm.found_framebuffer is missing with a sole VirtIO adapter.
Use a timestamped trace to separate OVMF activity from macOS. The fallback
registers follow https://github.com/qemu/qemu/blob/master/hw/display/virtio-vga.c.

### December 17 — MT7925 patch ownership
The startup wrapper in mt7925_download.h validates both images before
acquiring the patch semaphore, skips an already installed patch, releases
once on every acquired path and blocks RAM startup on release failure.
It preserves the original transfer error if cleanup also fails. The older
downloadDetailed API remains available for callers managing ownership.
The pinned offline replay passed failure injection at 314 chunk boundaries
plus acquisition, begin, finish, release and combined failures. Four C++
fixtures passed ASan/UBSan and five Python preflight tests passed. No
physical adapter was touched. Next implement acknowledged MCU transport
with bounded waits and cancellation before native firmware loading.

### December 17 — end of overnight work
Main-port ASUF1209 precision translation now resets motion and scroll baselines
when scan time advances by more than 100 ms. This handles a lost lift and
reused contact IDs. The threshold is experimental. Tests covered 16-bit
rollover, click continuity and discarded pointer and scroll residuals.
Both I2C fixtures passed ASan/UBSan and the x86_64 kext linked in WSL
~/zenpad.oecpuP. No deployment or native validation. The earlier beta
candidate does not include this change. Next capture native report timing
and verify scrolling before tuning the gap or scaling factors.

### Metal draw test for native and VirtIO boots
Updated the shared Metal client to draw from compute output and blit a private
RGBA8Uint target to a separate CPU buffer. All five portable C tests passed
under Clang 18 with address and undefined behavior sanitizers, including
individual mutations of all 1,024 bytes. The manual metal-probe workflow
has only been parsed locally. No Mac build or GPU execution verified.
Run the same executable separately with --virtio in QEMU and without
arguments on the Zenbook. Record the registry ID, PCI match and exit status.
Exit 4 means the device selection failed before any GPU work. The software
display path still needs a Metal provider on each target. No boot media changed.

### Diskless VirtIO submission and native coherent ring
Run from this checkout on Windows with QEMU installed.

```powershell
py -3 tools/m27/r273/virtio_gpu_qtest.py --qemu 'C:\Program Files\qemu\qemu-system-x86_64.exe' --gl
```

The qtest client drives a fixed QEMU PC slot 4 modern PCI layout with a
halted CPU, no disks and no guest OS. Omit --gl for GET_DISPLAY_INFO only.
Windows GL completed all 13 fenced requests including VirGL context,
surface, clear, transfer and teardown. All 16 BGRA pixels changed from
red to green across the eight-entry queue wrap. A separate run starting
above 2^32 timed out on context creation. Keep small fences until isolated.
WSL passed display info only. Its EGL render node was inaccessible.
This confirms host VirGL functionality, without identifying the renderer
or proving macOS submission. Next port the sequence to an owned guest
control queue with discovered PCI capabilities and mapped DMA buffers.
Recheck the same pixels in the guest before claiming a guest render path.

Native radeon_aql_coherent_ring.h publishes the fixed packet to a serialized
coherent queue. Six host C tests passed Clang 18 ASan and UBSan. Simulated
notification failure freezes the queue and requires resource retention.
Still missing verified device queue ownership, GPU mappings, real doorbell
and completion signal integration. Neither path exposes Metal yet.
No physical deployment.

### December 17 — secondary VirtIO guest checkpoint
The C++ diagnostic queue passed diskless Windows QEMU qtest: the test
client got both 4x4 colors and completed teardown. This exercises the
queue implementation against the virtual device, not the macOS IOKit
adapter, Radeon hardware, or Metal. On the interrupted dual-display
macOS run, QEMU enumerated 1af4:1050 and the guest held anvirtcheck=1 and
started the primary VGA display pipe. No zenvirt probe line or VirGL
context submission was observed in the saved run. The report now
distinguishes requested/no-probe, entry, and guest-reported readback and
reset. Seven report tests passed; the saved run classified as
requested_no_probe_observed. Before changing queue logic, verify
publication of the secondary device and matching of the diagnostic
personality in IOKit with a read-only check. No guest was booted anew
and no physical disk was attached or modified.

### December 17 - native touchpad trial and main sync
Merged main c4d139f as 945fdbe. Its three changed files are documentation;
there is no upstream driver source change in this merge. Uncommitted
graphics work was preserved. The rebuilt 26C5056a touchpad trial reached
Finder in a disposable VGA VM but did not reach macOS on the Zenbook.
Windows read-back confirmed that both one-shot files were consumed and
the four-CPU fallback and loader still match their saved hashes. The
native log confirms anpadgesture=1, no explicit CPU cap and xusb-primary
applied, and ends with leaving boot services next. No usable kernel log
was recovered; the failure does not establish that touchpad code ran.
Do not re-stage the failed bundle as-is. Confirm the unchanged fallback
boots natively before designing a single-variable touchpad A/B test.
