# Zenbook S 16 APFS build handoff

Last checked: 2026-12-13

### Confirmed loginwindow exit site

The qemu-login-debug-02 overlay did not register the job and is invalid. In qemu-login-debug-03 the corrected binary plist and built-in translator trace captured repeated normal exits from LoginPortJuggler init. SessionCreate and SessionGetInfo returned success. For PID 103 the session ID was 0x186a3. NSNumber creation succeeded and the same object reached SLSessionOwner sessionOwnerForNewSessionWithAuditSessionID: at ARM image offset 0x7cf4. The method returned nil. The error branch calls exit(0) at ARM offset 0x85c0, corresponding to the translated trace at +0x1710b0. Multiple processes followed that path. This explains the clean exits. The underlying owner creation failure remains open. Do not bypass the failure check or synthesize an owner. Trace the session manager and display server registration next.

### Unified logging experiment

Both manual-login overlays reached early boot and the ZLOG marker. In qemu-session-check-06 the translated log utility aborted while parsing the process predicate (NSInvalidArgumentException). In qemu-session-check-07 plain log stream with filtering downstream reached LoggingSupport, then log itself faulted with signal 11 at image+0xda42c during OSLogEventLiveStream handling. ZEND marks pipeline completion only. Neither run established the cause of loginwindow's exits. Capture persisted events or instrument process exits independently of this live log utility next.

Runs 02, 04, 05, 06 and 07 all recorded init_featureflags signal 6. The root preparation code already wraps this helper and ignores the exit. It is a recurring issue with no demonstrated causal link to the session loop.

The local 27.3 OS cryptex ARM cache index lists CoreRepairCore, CoreRepairKit and CoreRepairUI but no CoreRepairBase. The local private framework ZIP contains only the reconstructed file. Its ARM UUID is 554AA14A-CC52-3AF0-AF67-D992CA9DD07E. Use the version-matched Recovery cache and its subcaches for extraction work.

### Manual login comparison and Golden Gate preflight

The follow-up qemu-session-check-05 routed loginwindow stdout and stderr to /dev/console and retained the manual-login preference. The service manager confirmed both paths. The session instance showed seven starts and latest exit 0. No explicit cause surfaced on those streams. Next capture the guest's unified log for loginwindow, logind and WindowServer, correlated by session PID, and verify console ownership at exit. Avoid interpreting successful exit as successful authentication.

The framework preflight also counted no chained fixups payload in the extracted ARM library. Its x86 translation had 80 chained imports and chain starts only in __XDATA. The translated recoveryosd had 198 chained imports and chain starts in __DATA_CONST, __DATA and __XDATA. No new Recovery VM was warranted.

In qemu-session-check-04 the only change from the second diagnostic configuration was renaming the autoLoginUser preference in a disposable overlay. The credential file was unchanged. The session instance had eight starts, last exit code 0, another start scheduled, and the parent had zero starts. Logind was running and id resolved the test user as 501. Disabling this preference alone did not prevent the loop. Check the separate qemu-session-check-05 run for console output before drawing conclusions about the exit cause.

The read-only tools/m27/check-recovery-layout.py found the same five issues in CoreRepairBase.arm64e and CoreRepairBase.x86. The objc stubs violate their 32-byte alignment and the virtual/file offsets of __DATA_CONST, __AUTH_CONST, __AUTH and __DATA differ modulo 4096. The loader-relative x86 recoveryosd passed these two layout checks. Correct the standalone extraction before repeating translation. These checks do not establish binding or runtime compatibility.

### Follow-up on the per-session login job

The second disposable trace (`qemu-session-check-02/serial.log`, marker `ZJOB`) resolves the parent-counter ambiguity below. The UUID-qualified loginwindow instance reported seven starts, last exit code 0, job state exited and another start scheduled. The parent reported zero starts. The instance used the console argument and reported a 10-second minimum runtime. Only the latest exit status was observed. logind was running as PID 92 on its first start.

The guest resolved anathema as UID 501, staff, with local account and admin membership. The manifest assigns /Users/anathema to 501:20. This establishes account lookup, not successful authentication. Next compare a manual-login overlay with the same display settings and trace the session instance's stderr and exit timing. Preserve the original login settings on disk. If manual login also loops, investigate the console session lifecycle before changing GPU settings.

### Full-system session trace on the USB display settings

The disposable run in `qemu-session-check-01/serial.log` used `net-test.vmdk` with `anfb=5`. As in the earlier login trace, a diagnostic job occupied the PerfPowerServices slot in the overlay. All three ZCHECK samples returned UID 88 for /dev/console, zero starts and no exit for system/com.apple.loginwindow, and no gui/501 domain. The system job listed a separate UUID-qualified instance. Its state cannot be inferred from the parent's counters. The root builder assigns the test user UID 501 and the staged manifest includes the account record.

Next, query the UUID-qualified instance and logind directly, check live account lookup and compare with a manual-login overlay. An absent user session explains why an authenticated desktop was unavailable during these samples. The reason for that absence and the ability to present a login window remain unverified. Neither physical drive was attached to the test.

For the next experiments, see the [proposed 27.3 desktop and Recovery test plan](zenbook-27-3-test-plan.md). The latest Golden Gate loader result is [at the end of this log](#result-golden-gate-loader-relative-retest). The Seagate write and readback completed. Earlier instructions about an unwritten USB are historical.

## Recovery and Stambha test results

Updated 2026-12-13. The results below supersede the earlier note that a compatible Recovery candidate had not yet been located. The Seagate was not connected to any of these VMs and was not rewritten. QEMU Recovery tests are capped at five minutes; do not rebuild the full system just to repeat the same test.

### Tahoe Recovery in Anathema

- Apple's standalone Intel Recovery download was 916 MiB. The downloaded image matched Apple's signed chunk list. It expands to a 2.49 GiB virtual disk with an HFS+ `macOS Base System` partition. Its own `SystemVersion.plist` reports Tahoe 26.6.2, build `25G83`. This is not Golden Gate or the APFS BaseSystem used by upstream's documented install helper.
- The WSL-only test used Anathema's pinned UEFI loader `b566604`, with its AMD boot path, the 27.2.1 kernel from KDK `26B131`, and a separate collection using `25G342` and `26B131` kexts. The newly linked collection did not match the upstream reference checksum. No OpenCore and no latest Zenbook-specific Radeon/MediaTek changes were used. The 27.3 system image was not rebuilt.
- The five-minute VM reached the Recovery graphical session. Serial output showed Installer Progress and Language Chooser (PID 144) starting. The last saved frame at 280 seconds was identical to the 100-second frame: Apple logo and progress bar, no visible Language Chooser or working menu. The runner stopped the VM on schedule. This is evidence that Recovery starts and draws, not proof that it is interactive or that 27.3 works.
- Logs and frames: WSL build output, `qemu-recovery-20261213/recovery-prep.log`, `recovery-serial.log`, and `recovery-*.ppm`. The [TUF fork's Recovery notes](https://github.com/Giovix92/anathema/blob/main/tools/m27/tuf-recovery.md) document a Bluetooth-related chooser wait and a separate USB input issue. Those are leads, not confirmed causes here. Next comparison: change only the Bluetooth service in a disposable Recovery overlay, run at most five minutes, and require a visible chooser that responds to input. If that fails, trace what the chooser is waiting on before changing drivers.

### Golden Gate 27.3 Recovery compatibility check

- [Apple's 27.3 beta 3 build](https://developer.apple.com/news/releases/release-20261130d), `26C5056a`, has a UniversalMac restore archive. A range-only read from the Apple CDN inspected the ZIP directory and `BuildManifest.plist` using 2,000,888 bytes. The manifest identifies macOS 27.3 and lists Apple Silicon Mac targets. The Recovery-named ZIP members were firmware graphics; the Recovery manifest entries were RecoveryMode firmware graphics. No separately named Intel `BaseSystem` or drop-in x86 Recovery disk was exposed in that inspection. That does not mean the archive contains no Recovery components elsewhere.
- The checked IPSW is Apple Silicon restore media, not something the current x86 Anathema loader can boot as-is. This was a compatibility test, not a QEMU boot. The full archive was not downloaded. Keep the Tahoe Recovery control separate from the assembled Golden Gate image.

### Stambha comparison

- The [Stambha 0.6.5 release](https://github.com/garvitsurana271/stambha/releases/tag/v0.6.5) was checked in a separate, offline QEMU VM with only its released EFI loader and a disposable virtual FAT disk. The loader launched, initialized the virtual display, and stopped at its configuration check (`0x11`): no system, host-check, install, or storage-check entry was configured. No macOS guest was booted or installed, and no physical device was attached. Logs and frames are in `qemu-stambha-smoke-20261213/`.
- Stambha translates ARM at runtime; Anathema uses an x86 kernel and translates some user-space programs ahead of time. The loader smoke test is not a performance comparison. Keep Anathema as the primary path. Stambha's experimental MT7925 support and reported AMD laptop speaker output are references, not proof of support for this Zenbook's speakers, built-in mic, or Radeon acceleration.

## Current handoff: QEMU installer and Recovery investigation

Updated 2026-12-13. This section supersedes earlier notes about the USB being unwritten and about the expected first screen. The hardware inventory and historical runs below remain useful.

### Verified state

- The experimental macOS 27.3 (26C5056a) image was written to the external Seagate and passed the writer's readback verification. That verifies the write, not a successful bare-metal boot. Do not rewrite or reflash the Seagate for these tests. Do not write to the internal Windows SSD.
- The Seagate staging tree and the QEMU descriptor used the same APFS payload, `net-apfs.img`. That payload is an assembled macOS system built with a test-autologin profile, not a dedicated Apple Recovery BaseSystem image. Core's USB writer describes the intended live first screen as the Anathema installer; we have not verified that this assembled profile actually launches it.
- The Seagate uses `anfb=5`. The newer power-service and login traces used `anfb=1`. The earlier `net-display.log` run used `anfb=5` and still ended on boot text after five minutes. No installer, login screen, or authenticated desktop was verified.
- The single-vCPU 20-minute baseline showed a `PerfPowerServices` CPU warning. A one-block disposable QEMU overlay disabled that job and suppressed the warning, but the second 20-minute run still ended on boot text. This is not the desktop fix.
- A separate login trace showed `WindowServer` and `logind` running in all three samples. The system and per-session `loginwindow` jobs were registered but had no running PID in those samples. Asking launchd to start the system job spawned it once (PID 300); it exited with status 0 without opening a user session. That does not show why the per-session handoff failed, and a login screen is not the correct first-screen criterion for installer media. Generic `dyld` file-open errors also appear for jobs that continue, so those lines alone are not a root cause.
- The redundant Windows raw USB export was removed only after verifying it was not a QEMU backing file and the Seagate readback had passed. It freed 35.76 GiB (36.41 to 72.16 GiB free at that check). The installer cache, original APFS and QEMU backing files, diagnostic logs, and physical USB were retained.

### Next test: Recovery as a comparison

1. Check the current build and cache for a compatible Apple Recovery BaseSystem and verify its provenance and version before use. A compatible local image has not yet been confirmed. Do not reuse another project's Tahoe image as if it were part of this 27.3 build.
2. Boot Recovery separately in disposable QEMU storage, keeping the firmware, display and input settings as close as possible to the current USB test. Success means a visible, responsive Recovery menu or Terminal; boot text, a cursor or a running WindowServer does not count. No full-sized second system image is needed for this comparison if suitable Recovery media is available.
3. If Recovery draws, focus on the assembled root's installer/user-space startup and check the actual installer entry point. If it fails at a similar stage, investigate the boot and display initialization shared by both tests. Do not install onto a real disk to diagnose this.
4. [Giovix92's bare-metal Anathema fork](https://github.com/Giovix92/anathema) is a reference: it reached Recovery on an ASUS TUF A15 with Radeon 680M, and used Recovery to stage and write the system when the normal installer refused to run. Its desktop had no Radeon acceleration. It used a 27.2.1 kernel and Tahoe userspace, not this image.

Logs and frames are in the existing WSL build output under `qemu-graphics-wake-20261213/`, `qemu-graphics-perfpower-20261213/`, `qemu-login-trace-20261213/`, and `qemu-login-trigger-20261213/`.

### Zenbook hardware priorities and code provenance

- Built-in speakers and the built-in microphone are both required after a reliable desktop boot. Verify speaker playback and a clear mic recording separately after a cold boot. Windows reports the Realtek microphone array, but its capture path in macOS is not verified.
- Windows enumerates both ASUS FHD and IR cameras as USB Video Class interfaces on `3277:0059` (FHD interface 00, IR interface 02). Test the standard FHD camera on real hardware before considering a custom driver; IR is a separate test.
- The Radeon 880M firmware framebuffer is the first display milestone. Metal is separate. [The Strix Point reference project](https://github.com/Shrewdzl/strix-point-radeon-macos) reports Metal on a different 880M laptop with macOS 26 and OpenCore; it does not establish compatibility with the Zenbook, Anathema, or 27.3. The reference checkout stays local. Its acceleration bridge and Metal layer have noncommercial terms. Review provenance and license compatibility before pushing to a fork or opening any PR; do not publish code with unclear or incompatible terms.
- The MT7925 work is only a device/firmware-identification probe, not an operational Wi-Fi driver. The Seagate has the earlier kernel collection, not the newer Radeon 880M framebuffer handling or MediaTek probe.

## Current boot investigation

**Latest result (net-display.log, 300 seconds)**. The combined fix reached launchd early boot completion, continued through PID 483 and survived the previous sandbox_check_network crash window. The test harness stopped QEMU on schedule. No PID 1 panic or ignition shutdown was observed. WSL briefly timed out with 0x8007274c and recovered without a restart. The final net-300.ppm still showed verbose boot text with a pointer. No desktop or autologin was verified. Keep physical media untouched.

Next, preserve the existing logs and frames. Check the repeated dyld open() errno 2 messages against actual failing process paths and check WindowServer and loginwindow startup. AnaSurface and IOAccelDisplayPipeUserClient2 opened, but a display client alone does not demonstrate a functioning compositor. The serial console was redirected with serial=3. Compare a longer snapshot run and the firmware framebuffer path separately before changing the hardware build.

WSL tests passed for anathema-core (16, plus one ignored test requiring a Mac Rosetta cache path), anathema-kc (28), m27aot (24), macho_and_dt (11) and report_and_qemu (9). Windows lacked the Visual Studio linker in the active shell. The WSL build used the same source changes with local ACPI header compatibility shims for the driver checks.

The fork branch is [zenbook-apfs-26c5056a](https://github.com/sreevenk99/anathema/tree/zenbook-apfs-26c5056a). Source checkpoint 260680d includes both boot fixes. Commit 20e4d9f adds distinct early boot and PID 1 exit markers to the runner. All 9 runner integration tests passed. No binaries, installers, account data or images are in these commits.

### Reproduce the combined boot test

Use the existing WSL output directory below. The local descriptor `net-test.vmdk` needs all three adjacent extents in order. They are `net-esp.raw` (411648 sectors including the primary GPT and relinked collection), `net-apfs.img` (74575872 sectors), and `net-gpt.raw` (2048 sectors). QEMU reports 38,394,658,816 bytes. Keep the descriptor free of empty lines between the header and first extent. QEMU on this host counted the first extent twice with a blank line.

The APFS writer used the original tree, manifest, volume UUID and a private bind mount of launchd-net.x86 over tree/sbin/launchd. The original tree is unchanged. The new volume contains 219844 files. Only launchd was recompiled for this experiment. All 24 AOT tests passed. Do not substitute the earlier zenbook-macos-sdk.img when checking the network ABI fix.

Run `python3 net-display.py` from that directory for a five-minute snapshot-only test with KVM, q35, host CPU, one vCPU, 8 GiB and OVMF. Preserve net-display.log and net-*.ppm first because the local script reuses their names. These diagnostic scripts live on the workstation. The test stops the VM at the timeout even if macOS is still running.

Work in WSL Ubuntu-22.04 under /home/rebel/anathema-output/zenbook-apfs-26C5056a. The verified base zenbook-macos-sdk.img and physical USB are unchanged. Keep the base while qcow2 overlays reference it.

1. Verified 1b48abbbfa at byte 144165337 of tree/System/Library/dyld/dyld_shared_cache_x86_64. No further unwind273 change needed. The SDK runtime did not solve the shutdown. The disposable guest memory probe (workspace ignition_probe.py) recovered "failed to query hardware target: 22". The NVRAM errors were secondary.
2. Adding bridge-model=x86legacyap to xboot alone failed in bridge-test.qcow2. Reverted the experiment. The public SDK used reserved IOPlatformExpert slots 5 and 6. AnathemaPlatform had unresolved stubs at virtual offsets 0x980 and 0x988. The first returned false for hw.target. In anathema-kc/src/link.rs, resolve these for net.summyt.anathema.acpi to the kernel IODTPlatformExpert getTargetName and getProductName methods. Bumped LINK_REV to 5. The 28 KC tests passed. A clean link with the original kexts in vt-relinked/xkc.bin matches the test overlay byte for byte. Other unrelated unresolved imports remain.
3. vt-test.qcow2 with original loader passed early boot twice. Preboot lookup still logged error 1 but launchd continued. Both vt-probe.log and vt-display.log show launchd SIGSEGV in sandbox_check_network+0x2e at address 0x20, frame 2 image+0x226586. The guest panicked after PID 1 exited. No desktop.
4. ARM launchd at 0x10001a184 copies the 32-byte audit token before passing its address in x0. x86 expects it on the stack. Added typed bridge iK^v^ci^v to tools/m27/aot/src/bridge.rs. All 24 AOT tests passed. Built launchd-net.x86 with WSL tools/m27/aot/target/release/m27aot, the existing SDK runtime and original entitlements. The compiler warned about runtime timestamps. The asset directory still has the previous compiler. Retest before regenerating the whole AOT set.

## Hardware report: ASUS Zenbook S 16 (UM5606WA)

Inventory captured on 2026-12-13 from the laptop's Windows SMBIOS, storage and Plug and Play records. These results describe this machine, not every Zenbook S 16 configuration.

| Component | Observed on this laptop |
| --- | --- |
| Model and firmware | ASUS Zenbook S 16 UM5606WA; BIOS `UM5606WA.321`, dated 2025-10-13. Windows did not report a more specific retail SKU. |
| CPU | AMD Ryzen AI 9 365, 10 cores / 20 threads. |
| Integrated GPU | AMD Radeon 880M; PCI `1002:150e`, revision `c4`, subsystem `1043:1df3`. |
| Memory | 24 GiB installed (23.12 GiB usable in Windows); SMBIOS reports LPDDR5 at 7500 MT/s. |
| Internal SSD | 1 TB NVMe, model `MTFDKBA1T0QFM-1BD1AABGB`. |
| Internal display | Panel ID `SDC41AF`; Windows was running it at 2880 × 1800 and 60 Hz at capture. This is the active mode, not a measured maximum. |
| Touchscreen and touchpad | ELAN touchscreen on I²C HID, ACPI ID `ELAN9008`; ASUS Precision Touchpad on I²C HID, ACPI ID `ASUF1209`. |
| Wireless | MediaTek MT7925 Wi-Fi 7, PCI `14c3:7925`, subsystem `1a3b:6370`; MediaTek Bluetooth, USB `13d3:3608`. |
| Audio | AMD onboard HDA controller `1022:15e3`, subsystem `1043:1df3`; Realtek codec `10ec:0294`. Radeon display audio is a separate PCI function, `1002:1640`. |
| USB4 and battery | AMD USB4 host routers `1022:151c` and `1022:151d`; ACPI control-method battery `PNP0C0A`. |
| Inventory environment | Windows 11 Home Insider Preview, build `26340`. |

The Radeon, ELAN touchscreen and ASUS touchpad are separate validation targets. Windows enumeration confirms the devices are present; it does not establish Anathema support. The QEMU VGA tests do not validate Radeon acceleration, physical touch input, Wi-Fi, audio, suspend/resume or brightness on the laptop.

## Hardware probes

AnathemaFB recognizes 1002:150e rev c4 and leaves firmware display ownership alone. AnathemaHDA skips 1002:1640 before enabling DMA and logs 1022:15e3 subsystem information. AnathemaWiFi matches 14c3:7925, reports required firmware and declines ownership before Intel register access. Added the optional WiFi bundle to the KC builder. ACPI enumeration reports battery and panel method availability as registry properties. These are probes, not firmware uploads, acceleration, connectivity, speaker verification, battery reporting or brightness control. No physical tests. Compile checks used Clang 18 and the WSL ACPI compatibility header. All four linked in hw-stage using cctools ld64. A separate kernel build in hw-linked/xkc.bin included the optional WiFi bundle. QEMU boot tests still use the earlier kexts. Keep the Linux header shims when porting these Windows changes.

## Historical build notes

The following sections record earlier experiments. Use the current investigation above for restart instructions.

### First macOS SDK runtime retest

The build finished with unresolved-symbol warnings. The writer verified 38,394,658,816 bytes in `zenbook-macos-sdk.img` (file only, no physical USB). QEMU shut down after 57 seconds without a desktop. The Mac-built runtime alone did not fix boot.

In `qemu-macos-sdk/serial.log`, launchd reached libignition level 0x5. AppleImage4 reported error 78 while recording ignition failure keys. Later guest memory analysis resolved the original failure as described above.

## Goal

Continue the macOS 27.3 APFS image build for the ASUS Zenbook S 16 (UM5606WA). Boot the generated image in QEMU and capture diagnostics before considering any physical USB write.

## Hardware compatibility notes

- The user clarified their processor is Ryzen AI 9 365. ASUS lists the UM5606 family with both HX 370/Radeon 890M and AI 9 365/Radeon 880M configurations; use the user's confirmed 365/880M when assessing this laptop: [ASUS UM5606 specs](https://www.asus.com/us/laptops/for-home/zenbook/asus-zenbook-s-16-um5606/techspec/).
- A recent community report for another AI 9 365/Radeon 880M laptop says the macOS 26 desktop at 120 Hz, touchpad, battery, and Wi-Fi worked, while video decoding was still absent: [report](https://www.reddit.com/r/hackintosh/comments/1xgcfeh/rdna35_laptop_runs_metal/). This is not the same Zenbook, and it does not validate this image's graphics path. QEMU only checks the image/boot path.

### Stambha comparison, revision 9ba551a

Windows PCI inventory confirms these devices. Paths below are relative to Stambha's crates directory. This review did not change the running build.

- Radeon 880M 1002:150e revision c4 matches stela-driver-gpu/src/names/table.rs line 2199. Strix Point firmware selection appears in stela-loader/src/host_firmware/recipes/amdgpu/tests.rs. Neither proves acceleration. AnathemaFB.cpp currently leaves AMD to IONDRV. Confirm firmware framebuffer output on hardware first.
- MediaTek MT7925 14c3:7925 matches stela-loader/src/host_firmware/recipes.rs line 1557 and stela-drivers/src/probe.rs. The firmware pair is WIFI_MT7925_PATCH_MCU_1_1_hdr.bin and WIFI_RAM_CODE_MT7925_1_1.bin under mediatek/mt7925. AnathemaWiFi currently probes Intel only. A MediaTek driver would need separate implementation.
- Onboard HDA 1022:15e3 subsystem 1043:1df3 is distinct from GPU audio 1002:1640. Stambha stela-driver-audio/src/hda/pci.rs recognizes the former. For the next hardware build review Anathema upstream b83ab44 to exclude GPU audio before probing analog codecs. Check the actual codec and speaker amp separately.
- Stambha translates Apple-silicon macOS at runtime. No direct replacement identified for the x86 launchd or libignition path. Review component licenses before porting code.

## Original workspace state

- Checkout: `anathema`, branch `zenbook-apfs`, HEAD `70dc68d`, tracking `upstream/claude/core-cli-b21eff`.
- The worktree already contains substantial user changes: `kc.rs`, `anathema-xboot/src/main.rs`, `AnathemaAccel/RuntimeVT.h`, and staged new files under `tools/m27/kext/` (including the laptop and device kexts). Do not reset, switch branches, merge, or overwrite these changes without first reviewing them.
- Existing Windows build outputs are present: `target/release/anathema-core.exe`, `anathema-esp.exe`, `anathema-setup.exe`, and `target/x86_64-unknown-uefi/release/anathema-xboot.efi`.
- The Apple package is complete at `anathema-cache/InstallAssistant.pkg` (18,754,553,255 bytes). The other agent's successful `anathema-core fetch` emitted SHA-256 `c67f5c09ded48df895ff6e195505489d5bb5dc815f249fd7fe0fd2ee8bb5b452`; this checkout now has the matching 64-byte `InstallAssistant.sha256` file. The fetch implementation verifies the Apple catalog chunk hashes before recording that digest.
- No `esp.img`, APFS disk image, `xkernel`, or `xkc.bin` was found under the checkout during this inspection. This does not rule out files in other cache locations.
- Windows QEMU 11.1.0 is installed at `C:\Program Files\qemu\qemu-system-x86_64.exe`; firmware files are `C:\Program Files\qemu\share\edk2-x86_64-code.fd` and `C:\Program Files\qemu\share\edk2-i386-vars.fd`. The boots that have been verified were run from WSL QEMU, not this Windows binary.
- The workspace has `..\anathema-assets\BOOTX64.EFI`, but the APFS build's required compiled `AnathemaAccel.kext`, `AnathemaACPIPlatform.kext`, and (for normal AOT mode) `m27aot` plus `rt/aot_rt.c.o` were not found in the checkout.
- WSL now launches successfully when requested with elevated host access. Ubuntu 22.04 is WSL2. The build account was added to the existing `kvm` group; a minimal QEMU machine then ran under `-accel kvm -cpu host` and remained active until the 3-second probe timeout. Clang 18 and 22, lld 22, Rust, QEMU, and OVMF are installed.
- To preserve this Windows checkout and its existing line endings and modes, compilation is running from an isolated Linux snapshot at `/home/rebel/anathema-build`. The snapshot excludes `.git`; the Windows worktree was not reset or edited by the build.
- `cctools-port` and MacKernelSDK are under `/home/rebel`. The cctools linker was built for `x86_64-apple-darwin21`; local serial-dispatch workarounds were needed in that external tool source because its Linux libdispatch lacks the C++ APIs used by ld64.
- The pinned KDK was fetched and hash-verified, then extracted at `/home/rebel/anathema-kdk/26C5056a` (3,500 files, 1,058,590,575 bytes). Core's KDK cache points to that extraction and records the verified pin.
- `m27aot`, its four portable runtime objects, the fresh UEFI loader, and all nine requested kext bundles have been built into `/home/rebel/anathema-build-assets`. The ACPI kext still needs Linux-snapshot-only compatibility shims for MacKernelSDK's public headers. The Windows checkout now also contains the boot fixes described below; the pre-existing user changes listed above remain in place.
- The core build completed successfully to `/home/rebel/anathema-output/zenbook-apfs-26C5056a`; `extract`, `aot`, `root`, `apfs`, `kernel`, and `esp` are finished. APFS contains 219,844 files (29.7 GB data, 35 GiB container). The kernel collection selected 85 kexts (66 with code), filled 20 reserved vtable slots, and reported 9 unresolved symbols: five reserved IOPlatformExpert/IOInterruptController methods from the ACPI kext, three AppleMobileFileIntegrity imports, and `___cxa_atexit` from three Anathema kexts. These diagnostics are recorded here alongside the QEMU report; the runner report itself does not include the kernel-link messages. The corrected WSL kext linker and original binaries are documented above. The build account is `anathema` with test autologin; the supplied password is intentionally omitted from this document.

## Build history and hiccups

### WSL and build setup

- The first WSL launch returned `Wsl/E_ACCESSDENIED`. Launching WSL with elevated host access restored Ubuntu 22.04 (WSL2). The same access error recurred when resuming image verification; retrying the distro command with elevated host access worked again.
- The earlier agent paused after reaching its API usage quota. Work resumed after the user confirmed the Apple package download was complete; its recorded package hash and the final image size were rechecked.
- The build user initially could not access `/dev/kvm` (`root:kvm`, mode `660`). The account was added to the existing `kvm` group and a minimal QEMU guest ran with `-accel kvm -cpu host` until the probe timeout. A full-image attempt later reached the loader's exit-boot-services path but stopped before the kernel jump; see the validation result below.
- `rg` is not installed in this Ubuntu image, so source searches used `grep`/`find`. The first follow-up QEMU diagnostic command also failed because its Bash output-path variable expanded empty through the Windows-to-WSL quoting; it was rerun with literal absolute paths, without changing the disk image.
- To preserve existing Windows checkout changes, compilation used the isolated Linux snapshot `/home/rebel/anathema-build`, which excludes `.git`. No project source files in the Windows checkout were reset or changed; this handoff document is the only checkout file updated during this build.
- The Apple Install Assistant package was already fetched and chunk-verified. SHA-256: `c67f5c09ded48df895ff6e195505489d5bb5dc815f249fd7fe0fd2ee8bb5b452`.
- The pinned 26C5056a KDK was hash-verified and extracted to `/home/rebel/anathema-kdk/26C5056a`. Clang 18/22, Rust, QEMU, and OVMF were installed in WSL. The cctools-port linker required Linux-only serial-dispatch compatibility workarounds because Ubuntu's libdispatch lacks the C++ queue APIs used by ld64.

### Compilation and linker issues

- The ACPI kext did not compile against MacKernelSDK's public headers unchanged. In the Linux snapshot only, the build lowered the target minimum for an SDK `HostBridge` guard, removed incompatible public-header `override` annotations, forward-declared an enum, and declared `IOMallocData`/`IOFreeData` after confirming those symbols in the pinned kernel. No matching source edits were made in the Windows checkout.
- The first AOT run processed 1,063 of 1,068 binaries before its host command session stopped. No error was logged. Re-running the core build reused the completed `.x86` outputs; the last two large search-party binaries then finished. AOT completed with `1,068 recompiled, 0 left out`. The import-check emitted many weak-import records before root assembly began.
- The first kernel-collection link failed with `unhandled ext reloc (0, 0, 0) in net.summyt.anathema.accel`. Inspection showed all nine Linux-generated kext bundles had zero-filled external relocation tables, while Apple’s APFS kext had valid records. A fresh cctools relink reproduced the problem, ruling out a damaged single bundle.
- Root cause: cctools `OutputFile::writeAtoms` returned as soon as it encountered a no-disk-space section, leaving later `__LINKEDIT` relocation data unwritten. In the WSL cctools-port source, that path was changed to `continue` so it skips only that section. A temporary Accel relink then showed valid external and local relocations.
- `/home/rebel/anathema-build-tools/relink-kexts.sh` relinked all nine kexts with the corrected linker and checked each external relocation table before replacing the build assets. The original executables are backed up at `/home/rebel/anathema-output/zenbook-apfs-26C5056a/kext-reloc-backup`.
- The resumed `anathema-core build` skips completed extract, AOT, root, and APFS steps, then rebuilds kernel/EFI when the kext or loader fingerprint changes. It selects 85 kexts (66 with code), fills 19 reserved vtable slots, and reports nine unresolved symbols: five reserved IOPlatformExpert/IOInterruptController methods in the ACPI kext, three AppleMobileFileIntegrity imports in Apple kexts, and `___cxa_atexit` in three Anathema kexts. The build command returns `built`/`done`; keep these warnings visible during further boot debugging.

## Boot fixes made in this handoff

- `crates/anathema-xboot/src/main.rs`: compute the AMD topology patch vector while UEFI boot services are live. The previous path allocated `Vec`s after `ExitBootServices`, so the loader stopped before jumping into XNU. The rebuilt loader SHA-256 is `8d16e2b5e660c726d2e5fc919dd24cc2eab0859f8801b79772b3816afe1e30b4`.
- `tools/m27/kext/AnathemaACPIPlatform/anacpi.h` and `interrupts.cpp`: fix the next ACPI interrupt-controller dispatch failure. The first QEMU panic was a null-page fault in `IOCPUInterruptController::enableCPUInterrupt`. Adding the one-argument initializer override got past that fault, but a qualified C++ call still dispatched through the SDK's incorrect vtable slot (`0x920`, which is reserved in this XNU). The implementation now calls XNU 27.3's exported two-argument initializer symbol directly. The compiled method was disassembled to verify it branches to `__ZN24IOCPUInterruptController26initCPUInterruptControllerEii`, rather than through a vtable slot.
- `crates/anathema-test/src/qemu.rs`: read serial output with lossy UTF-8 conversion. Panic output contains non-UTF-8 bytes; the previous `read_to_string` silently replaced the entire serial log with an empty string and produced false milestone results.
- The updated loader and kernel collection were copied only into partition 1 (the ESP) of `zenbook.img`. The APFS partition was left intact; QEMU uses `snapshot=on`, and no physical USB device was written.

### Earlier artifacts and limits

- APFS volume: 219,844 files, 29.7 GB data, 35 GiB container, under `/home/rebel/anathema-output/zenbook-apfs-26C5056a`.
- `anathema-core write-stick` completed `/home/rebel/anathema-output/zenbook-apfs-26C5056a/zenbook.img` as a regular full-GPT image file. Its final readback verification reported 38,396,755,968 bytes; `stat` reports the same size. The earlier 38,184,943,616-byte progress total was the APFS image size, not the final GPT image size. No physical USB drive was targeted.
- The QEMU runner was rebuilt/launched with KVM and OVMF using `--cpu host`, which exposed the Ryzen AI 9 365 host model to the guest. After the two fixes above, `qemu-fix-3/report.md` records `xboot=true`, `kext_block=true`, `exiting_boot_services=true`, `jumped=true`, `userspace=true`, and `panic=false`. Serial confirms Anathema ACPI/PS2/framebuffer drivers start, the APFS volume `M27` mounts, and `/sbin/launchd` startup begins. The runner's `waiting_root=true` means it saw a temporary root-device wait message; the same log later confirms the mount.
- This is not yet a desktop boot. The guest shuts down normally about 57 seconds into the QEMU run, after launchd starts; no kernel panic is recorded. The last log shows `vm_shared_region_start_address() returned 0x1` and `libignition` key-write failures before shutdown, but their causal role is not established. `userspace=true` is only the runner's early userspace marker, not proof that loginwindow, Finder, or Dock appeared.
- A second run used 8 GiB of RAM (the test runner defaults to 2 GiB), KVM, `-cpu host`, and a framebuffer capture. It reached the same early shutdown; memory size alone did not resolve it. The frame at 25 seconds still shows verbose kernel boot, not a desktop. Artifacts are in `qemu-fix-2/`, `qemu-fix-3/`, and `qemu-fix-4/` under `/home/rebel/anathema-output/zenbook-apfs-26C5056a`.
- The other agent then ran a disposable console probe without `serial=3`, redirecting the display to GOP (`anfb=0`). Final frame `qemu-console-probe/frame-30-70s.png` shows the mounted root, launchd's ignition startup, and AppleImage4 ignition failure key-write errors. The precise fatal console message is still absent. The probe shut down and is no longer running.
- Upstream commit `3278b2a` documents that AOT executables linked against the Linux `--sdkfree` runtime fail in early launchd, like this image. It adds a macOS CI build and runtime integrity guard. The existing local runtime lacks `rt.manifest`. The guard has been ported into this checkout and the Linux build of `anathema-core` completed; the builder requires a verified SDK-built runtime unless explicitly given the upstream development override. Do not use the override for the desktop rebuild.
- The missing 13th dyld cache patch (`unwind273`, upstream `25118aa`) has been ported to `payload.rs`. The expected old bytes `9b 04 00 00 00` at offset `144165337` match both the extracted cache and the current assembled root. The root cache stamp now includes the patch recipe, ensuring root and APFS regenerate when it changes.
- The user approved creating a temporary CI branch in their fork; `zenbook-runtime-ci` was pushed at `b8fda69` from upstream `3278b2a` with only the workflow trigger adjusted. The [macOS job](https://github.com/sreevenk99/anathema/actions/runs/49109707016) completed successfully. Artifact `16673439711` (`m27aot-rt-b8fda69f8a5ebba42e1409fac4f8b167a7b738f3`) was downloaded, its API SHA-256 digest verified, and all five files verified against `rt.manifest`. The four `.o` files identify as Mach-O x86_64 objects. The Windows copy is `anathema-cache/macos-sdk-rt-b8fda69/`; WSL assets use `/home/rebel/anathema-build-assets/rt`. The former SDK-free objects were preserved in `rt-sdkfree-backup`. The user's main branch and existing local changes were preserved.
- Rebuild started with the verified `macos-sdk` runtime. The core log confirms commit `b8fda69f8a5ebba42e1409fac4f8b167a7b738f3`, reuses extraction, and enters AOT. The runtime fingerprint invalidates the old AOT outputs; the builder compiles all required executables before rebuilding root, APFS, and ESP. Monitor `/home/rebel/anathema-output/zenbook-apfs-26C5056a/build-macos-runtime.log`. The original GPT image is still the previous boot candidate and must not be mistaken for the rebuilt system.
- First rebuild attempt selected Ubuntu's default Clang 14 and failed on `__builtin_roundeven` in `aot.h`. It was stopped at about 54 of 1068 AOT targets; no APFS stage ran. The failed log is `build-macos-runtime-clang14-failed.log`. The replacement run explicitly sets `M27AOT_CC=/usr/bin/clang-22`, which was installed during the original setup; it uses the same verified Mac runtime objects.
- The replacement build is producing successful `.x86` files. A separate tracked WSL supervisor (`/home/rebel/anathema-build-tools/finish-macos-runtime.py`, source at `anathema-cache/finish-macos-runtime.py`) waits for this core process and its successful completion event, writes and readback-verifies a separate `zenbook-macos-sdk.img`, then starts an 8 GiB host-CPU KVM boot with snapshot mode, USB input, serial log, and QMP screendumps for up to 900 seconds. The supervisor stops if the build fails. Check `finish-macos-runtime.log`, `write-macos-runtime.log`, and `qemu-macos-sdk/` for the next results. The original `zenbook.img` is preserved.
- Last live check: 12/1068 AOT targets produced successful output with zero warnings in the retry log; core PID 331 and supervisor PID 833 were active. Do not start a second build concurrently. Upstream `2274378` documents the author's full zero-Tahoe desktop on a single CPU; the translator source diff against the CI commit is limited to the SMP race fix `ccb18a4` in `aot_abi.c` and Linux SDK-free header additions. The current boot is one CPU, so that separate SMP change was not included in this runtime build.
- The loader log says `amd cpuid spoofed to haswell`. Haswell is Intel; that wording is shorthand and can mislead. The cave writes XNU's cached family/model/stepping fields to `0x06/0x3c/0x03` (Haswell values). It does not change the physical CPU or replace the AMD vendor string, and the AMD-specific kernel patches still run. The HX 365's real hardware graphics, Wi-Fi, sleep, and power management remain untested by QEMU.
- QEMU validation only exercises the virtual boot path; it does not validate the Zenbook's physical Radeon 880M, Wi-Fi, sleep, or other hardware.
- The test account is configured for test autologin. The supplied password and pasted recovery-key values are intentionally omitted from this document.

## Console probe (2026-12-13, after the 8 GiB run)

QEMU was not running when this handoff was checked. The earlier disposable probe had already finished and left `/home/rebel/anathema-output/zenbook-apfs-26C5056a/qemu-console-probe/` (31 PPM frames from about 25s through 70s, plus `serial.log`). Boot args included `anfb=0` and did not include `serial=3`, so the GOP framebuffer kept the verbose console.

The framebuffer at 70 seconds shows the same ending as `qemu-fix-4/serial.log`. After `load_init_program` loads `/sbin/launchd` and `vm_shared_region_start_address() returned 0x1`, libignition prints only:

- `Darwin Ignition Sequence Version 1.0.0` (`libignition-64~30713`)
- ignition level `0x5`, force dylib root `0x0`, halt after stage `n/a`

There is no separate fatal string on the console and no `initproc exited` line. The root tree's only ignition file is `/usr/lib/ignition` (an x86_64 dynamic linker, `PROGRAM:ignition PROJECT:libignition-64`), next to `/sbin/launchd`. That binary does contain `libignition: %d: %12s: ignition failed: %d` and the preboot-mount failure formats, but none of those lines were drawn before the NVRAM writes. The next lines are `AppleImage4: failed to write ignition failure key` for boot, stage, code, volume, reason, and recovery-boot-mode, each with status `78`, then `failed to forcibly sync nvram: 78`, then a normal shutdown (`syncing disks... Killing all processes`, APFS unmount, `done`). Darwin errno 78 is `ENOSYS`. Those writes are the attempt to record an ignition failure into NVRAM; this kernel has no NVRAM driver, so the reason string itself is never stored. The key-write errors are a consequence of the failure, and they are not a new root cause.

## Earlier hypotheses for the SDK-free image

The AOT step logged `1068 recompiled, 0 left out`, using `/home/rebel/anathema-build-assets/rt/` (`aot_rt.c.o`, `aot_abi.c.o`, `aot_x86.s.o`, `aot_cxx.cpp.o`, `rt.stamp` = `23c1e373d487bd6e`). That directory has no `rt.manifest`. It is the Linux `--sdkfree` runtime built on this machine on 2026-12-12.

`zenbook-apfs` is one commit behind `upstream/claude/core-cli-b21eff`. That commit, `3278b2a`, is not in this checkout. Its `crates/anathema-core/src/rt.rs` states that the same runtime sources built on Linux with `m27aot --build-rt --sdkfree` produce different code (no stack probes for large frames, other libc++ and libc imports) and that a system recompiled with them never got past launchd's early boot (boot 8, 2026-12-12). The new `build` step refuses a runtime that is not a pinned macOS-SDK set. This image was built before that check existed, so another QEMU run of `zenbook.img` will reach the same shutdown.

`main` also has a thirteenth dyld-cache patch that this branch does not. Commit `25118aa` (`gen_cache.py`, not `payload.rs`) adds `unwind273` at main-cache offset 144165337, bytes `9b04000000` -> `1b48abbbfa`, pointing libdispatch's personality CIE at `___objc_personality_v0`. This branch's `payload.rs` `PATCHES` array and `gen_cache.py` both stop at 12 patches. That patch is for a later SIGSEGV when an ObjC/C++ exception unwinds through a dispatch frame. It does not explain the launchd reboot above. Do not rebuild the cache for it until launchd stays up.

## Earlier test sequence

1. The package fetch and chunk verification are complete; do not fetch it again unless the cache becomes inconsistent.
2. The staged APFS image and ESP are under `/home/rebel/anathema-output/zenbook-apfs-26C5056a`; the existing root/APFS build stages are cached. Changing the kext or loader fingerprints reruns the kernel and ESP stages.
3. The full-GPT image is 38,396,755,968 bytes. The only image writes in this handoff targeted its ESP partition; APFS was preserved and no physical device was written.
4. The original QEMU run reached the kernel and panicked in `IOCPUInterruptController::enableCPUInterrupt`. The rebuilt ACPI kext then panicked on an SDK-misplaced vtable slot. The current direct-symbol fix passes both; `qemu-fix-3` reaches the APFS root and launchd without a kernel panic. The command was:

   ```bash
   /home/rebel/anathema-build/target/release/anathema-test \
     --disk /home/rebel/anathema-output/zenbook-apfs-26C5056a/zenbook.img \
     --skip-kdk --skip-tests --accel kvm --cpu host --smp 1 --wait 180 \
     --out /home/rebel/anathema-output/zenbook-apfs-26C5056a/qemu-fix-3
   ```

   The QEMU runner's `userspace=true` marker is early; it is not a desktop milestone. Manual QEMU with 8 GiB, and the later framebuffer probe, showed the same normal shutdown before any desktop was confirmed. The stop matches the Linux `--sdkfree` runtime documented in upstream `3278b2a`: launchd/libignition starts and the guest powers down. The next build has to use the pinned macOS-SDK `rt/*.o` plus `rt.manifest` from the macOS CI job (`tools/m27/rt-manifest.sh`), then rerun AOT. The current `.x86` outputs must not be reused. Do not write the physical USB until a real desktop boot is verified.

## Scope constraints

- The build uses `--user anathema` and `--test-autologin`. The password was supplied in the conversation and passed through stdin; do not copy it into this document, shell history, or source control.
- QEMU now verifies kernel entry, ACPI startup, APFS root mount, and launchd startup without a panic, but the desktop is not verified and the guest shuts down during early userspace. The framebuffer probe did not reveal a hidden libignition reason string. Do not write the physical USB drive, and do not start another identical QEMU run of this image expecting a different result.

## Sensitive data

Recovery-key values from the pasted conversation are intentionally omitted. Do not copy them into project files, logs, or commits.


## Follow-up: Tahoe input and Golden Gate Recovery

- **Tahoe Recovery control (25G83):** Using the same Anathema loader, display, and virtual USB configuration as the baseline, a small disposable QCOW2 over the HFS+ disk disabled only the Bluetooth launch job and removed its advertised services. The guest passed the Apple progress screen and displayed Recovery's keyboard/mouse setup by the 80-second frame. Mouse movement and Return did not advance it; the 280-second frame was still input setup. QEMU stopped at the five-minute limit. This is evidence for the Bluetooth workaround, not an interactive Recovery menu or a Radeon 880M test.
- The current kernel collection does not list the four USB HID additions used in the [TUF fork](https://github.com/Giovix92/anathema/blob/main/tools/m27/tuf-recovery.md). All four are already in the local kernel development kits. The Tahoe control's next test would confirm virtual USB input, without changing the original disk.
- **Golden Gate 27.3 (26C5056a):** Follow-up inspection of Apple's BuildManifest found the Apple Silicon BaseSystem under the opaque member name 022-22857-043.dmg.aea. Downloaded only that member to cloud storage from the official Apple archive, not to the Zenbook. Verified 1,308,622,848 bytes, ZIP CRC32 c35af3c4, and SHA-256 14e772d409507e675b1732e19caa198ad5300f96ba8c75813cf47737cca3d23f. This corrects the earlier filename-based inventory: Apple Silicon Recovery exists in the IPSW; no Intel Recovery image was identified.
- **Golden Gate port status:** The assembled 27.3 Intel root already contains a translated x86_64 Language Chooser. It lacks the recoveryosd launch job and the System/Installation/CDIS tree, so it is not Recovery. The stock helper still builds Intel Tahoe Recovery. The [HAO experiment](https://github.com/lythka/hao/tree/main/internal/install/recovery/gg-recovery) reports a shell on 27.2.1 with OpenCore, not a working GUI or a 27.3 Anathema test. For a focused 27.3 port, inventory the extracted Recovery-only executables and dependencies first, then target a serial shell under the version-matched Anathema kernel before attempting the GUI. No Golden Gate Recovery boot is verified.
- **Golden Gate archive opened:** Apple's published archive metadata led to its public key service. Using the official key, opened the image off the Zenbook and verified its own SystemVersion.plist reports 27.3 (26C5056a). The Recovery daemon, Springboard, Language Chooser, and WindowServer inside this BaseSystem are thin arm64e. The Recovery launch job points to /usr/libexec/recoveryosd; direct dependencies include RecoveryOS, IASUtilities, IASUtilitiesCore, CoreRepairBase, and SkyLight. Start with a one-binary translation test for this daemon before attempting to assemble a bootable image.
- **Golden Gate daemon translation:** Verified the original recoveryosd from 26C5056a and translated it with Anathema m27aot and Clang 18. Independently confirmed the output is a thin x86_64 Mach-O (SHA-256 02cf818f67eece065213841b572683a518c4dfa22d6cbe40e348037c1b5fd184). This was compile-only and used the cached runtime, which generated a stale-runtime warning. Comparing all 15 direct library install names against the x86_64 cache image table and staged filesystem found 14 present and CoreRepairBase missing. A daemon-only overlay cannot show a working Recovery startup until that required dependency is supplied compatibly. No Golden Gate guest boot was attempted. Keep Apple input/output binaries and diagnostic disk images out of Git.
- **Daemon overlay preflight:** CoreRepairBase is a required LC_LOAD_DYLIB dependency, not a weak link. Neither the 27.3 Intel system cache nor the 25G83 Tahoe Recovery x86 cache lists it. The 26C5056a Recovery image has no standalone copy; its ARM64e shared-cache map lists the framework. Do not burn a boot run on the one-file swap. Next, see whether the Recovery cache can supply a standalone CoreRepairBase candidate for the x86 port, then check the new dependency closure. No overlay boot or UI was verified.
- **CoreRepairBase cross-architecture smoke test:** Reconstructed the 285,624-byte ARM64e dylib from the Golden Gate Recovery cache (SHA-256 c9c3ad79dc66d6b52804fc346eccc05d4604f4868ee5d37bbb10059881c5e652) and translated it to x86_64 (SHA-256 b55c3aa8e2a781d5e97587fbc32fa3489b9f78b7e7be40b724e2b2619a96d180). The output retains the required Objective-C class export, and the 34 listed dependency paths exist in the assembled 27.3 x86 system. That does not prove all symbols resolve: the cache-extracted source did not retain standalone chained imports/fixups, and m27aot reported zero. A five-minute QEMU compatibility run was started on the existing 27.3 system with a single diagnostic launch job and a read-only carrier for the two translated components (qemu-gg273-compat-5min). It is not a full Golden Gate Recovery boot; the physical drives were not attached.

## Plan: Golden Gate Recovery on the Zenbook

Goal: a responsive 26C5056a Golden Gate Recovery menu under Anathema on the AMD Zenbook. First prove each stage in QEMU. Limit each VM run to five minutes, use disposable overlays, and do not attach the physical Seagate or Windows SSD. Do not rebuild the full macOS image to rerun a diagnostic.

1. **Verify delivery before interpreting boot.** Require a guest-side marker that the carrier was mounted and both files are readable. A missing carrier marker is a test harness result, not a Recovery or graphics failure. Log the exact dyld diagnosis and the daemon exit status or fault if execution starts.
2. **Validate a standalone x86 CoreRepairBase before relaunching the daemon.** The Astra review found cache-layout segments with mismatched page offsets, unresolved Objective-C references, zeroed imported pointers, and fixups in only the generated data segment. A matching export and 34 present dependency paths do not prove the library can load. Reconstruct the required binds, rebases and Objective-C metadata from the version-matched cache or use a legitimate standalone source if available. Require page-congruent segments, intact fixup and symbol tables, then an isolated x86 loader smoke test showing the exact library loads and exposes the expected class.
3. **Test the version-matched Recovery daemon, then a serial shell.** A second compile round-tripped all 12 original entitlement entries into the recompiled daemon's metadata; the active test uses the earlier non-equivalent build. Keep the original runtime and security configuration stable for comparison. Once the library loader smoke test passes, use a disposable 26C5056a Recovery-only overlay with the translated startup chain. Require a marker from recoveryosd and an actual Recovery shell with the expected build before attempting the GUI.
4. **Verify the GUI and input separately.** First require a visible Language Chooser or Springboard, then confirm a virtual key reaches it and the Recovery menu opens. The Bluetooth-disabled Tahoe control already draws keyboard/mouse setup; its next isolated follow-up is the four cached USB HID driver entries and input matching. That can validate the VM harness but is not proof that Golden Gate or the physical Radeon works. Only after these gates, test native panel output without installing, then verify built-in speakers and microphone separately.

Review question: What is the smallest reproducible way to recover or rebuild CoreRepairBase's standalone relocation and Objective-C metadata from Apple's exact 26C5056a inputs without changing system security settings? What observation would rule out that route before another boot?

### Result: five-minute Golden Gate compatibility probe

- The guest mounted the read-only carrier and reached GG273_PROBE_START. The daemon did not reach its entry point: dyld reported Library not loaded for the absolute system CoreRepairBase path and tried only system/cryptex/cache locations, not the adjacent framework. The test shell reported GG273_PROBE_EXIT=134. This proves payload delivery, not CoreRepairBase loadability.
- QEMU stopped on schedule. The 300-second frame still showed boot text. The run used the existing 27.3 x86 system, not a dedicated Recovery volume. No Recovery menu, native Radeon support, or physical drive access was tested.
- A new diagnostic build was compiled and verified to reference @loader_path/CoreRepairBase.framework/Versions/A/CoreRepairBase, and its original entitlement metadata was supplied to the compiler. It was not boot-tested. Keep this isolated rather than installing the framework at a system path; if dyld then reaches the file, record the first actual Mach-O, binding, or Objective-C error. Astra review: GPT-6.3 Astra, very high reasoning.

### Result: Golden Gate loader-relative retest

- The 27.3 full-system compatibility VM reached GG273_PROBE_START and GG273_PROBE_RELATIVE_PATH. The rebuilt daemon's direct loader-relative dependency reached the staged CoreRepairBase file. dyld rejected it: section __TEXT/__objc_stubs declared 32-byte alignment, but its address was 0x1BCCBDD50. The same error also noted a restriction on @ path expansion. Do not change the guest security policy to work around it.
- The shell reported GG273_PROBE_EXIT=134 again, this time after dyld inspected the actual companion file. The daemon did not enter Recovery. The final frame was still boot text; the diagnostic VM was stopped normally within the five-minute cap once the loader error was decisive. No physical drive or original image was modified.
- The next technical gate is a correctly reconstructed standalone framework: align the actual sections and segments and preserve the necessary pointer fixups and Objective-C metadata. Do not just lower the alignment flag to get past one validator. Validate the resulting Mach-O offline, then test loading it with a normal supported library configuration before attempting a Recovery shell or GUI.

### Follow-up: logind session-start trace

- The offline qemu-login-debug-logind01 overlay added only M27AOT_TRACE to the existing com.apple.logind launch job. It retained the prior loginwindow tracing overlay; the backing disk and physical drives were not changed.
- logind (PID 92) dispatched startup work. The worker called login.framework's SOStartSessionWithOptions at translated offset +0x4183c. The original ARM caller branches on the returned status, but serial.log captured one call entry and no matching return. Ten or more loginwindow instances still followed the confirmed missing-session-owner exit path. No kernel panic was observed. The trace shows a pending or otherwise unobserved call, not which service it is waiting on.
- Next, a standard guest sample of logind while its session-start call is pending. Distinguish a synchronous lookup, IPC wait, lock, and failure to sample. Do not synthesize a session owner, change authentication settings, or use graphics changes as a substitute for session registration.

### Confirmed native session-start wait

- qemu-logind-stack-01 completed its bounded run. The built-in sample tool returned zero. All 249 samples of logind's startup worker showed login.framework's SOStartSessionWithOptions waiting for a synchronous XPC reply in xpc_connection_send_message_with_reply_sync. The main thread remained in its ordinary CoreFoundation run loop.
- The version-matched x86 cache resolves this call to SOStartSessionWithOptions:endpoint:reply: on a synchronous proxy. The connection helper references the exact com.apple.loginwindow Mach service. This links the pending request to loginwindow, whose traced instance exits at the missing-owner branch. Whether the request reaches the responder or waits in launchd is still unverified.
- The staged x86 logind and both matching AOT artifacts lack XML and DER entitlement slots; Apple's exact input has five entries including the session-owner, session-manager and session-agent declarations. A standalone reproduction using the normal translator preserved all five entries. It was not installed or run and is not proof of a runtime fix. Check the exact boot image, upstream build provenance, and service registration before attributing causality.
- Next discriminate which launchd domain owns com.apple.loginwindow, whether the intended instance ever checks in or receives the startup request, and whether there is evidence of a denial. Keep legitimate login policy and protection checks unchanged. No GUI or physical boot was verified.

### Upstream and build-tool follow-up

- Fetched upstream/main from bbdcec0 to 40c194f without merging the worktree. The change was documentation only. The updated progress notes distinguish single-vCPU full5 desktop from the failed multi-vCPU full4 tests and Mac-built versus SDK-free installer-runtime results. Our Zenbook build log already records macos-sdk runtime b8fda69; an SDK-free runtime is not an explanation for this run.
- Reproduced a metadata inspection defect: the old m27aot --dump-ents and --dump-ident send already-translated x86_64 inputs through the ARM parser. The import-check signer can receive no metadata when that read fails. Locally separated thin x86_64 signature inspection from ARM-only translation, and bounded the short signature-load-command read. All 24 existing tests passed. A read-only check recovered the same five entries and identifier on Apple's ARM source and the fresh x86 translation, confirmed the old staged x86 file lacks the entries, and verified x86 still fails the ARM-only CFG inspection.
- This is a verified tooling correction, not a verified authentication or desktop repair. No updated daemon was installed or booted; the independent XPC service-registration question remains open. The code changes and newer handoff edits are local.
- The staged logind identifier is logind, whereas both the ARM input and the freshly translated x86 file identify as com.apple.logind. This matches the fallback expected when metadata inspection fails, but runtime causation remains unverified. A synthetic thin-x86 regression now runs with the 24 existing Rust tests (25 total passed); no Apple artifact is a test fixture.

### Login endpoint and live process metadata

- The bounded qemu-login-service-endpoint-01 run captured ZPORT and ZPORTEND and reached the 300-second frame. launchctl print showed the system com.apple.loginwindow parent had zero runs and was not running. Its managed Mach endpoint had port 0x0, active 0, watching 1; a distinct UUID-qualified instance was listed. This snapshot does not prove the per-session instance never checked in.
- The same run used launchctl procinfo on the running logind (PID 92). The guest reported valid code signing and no entitlements, confirming the previously identified build-artifact mismatch at runtime. The session-owner lookup still failed; no responsive desktop was confirmed.
- Next distinguish the system parent endpoint from the UUID-qualified service and compare normal source-metadata preservation in a controlled build. Do not introduce a synthetic owner, weaken checks, or treat metadata preservation alone as a successful boot.
- Upstream comparison using the same input: built upstream/main 40c194f in a separate source snapshot and ran 24 tests successfully. Its unmodified metadata reader rejected the same thin x86_64 logind (not arm64); the local patched reader recovered all five source entries. This verifies the reader defect is still present upstream and is not just a stale local compiler. It does not prove boot behavior. The live UUID-specific endpoint test uses a separate offline disposable overlay.

### Live per-session login endpoint

- qemu-login-endpoint-live-01 sampled the UUID-qualified loginwindow instance 24 times. Launch attempts went from 8 to 11. The guest caught three live loginwindow PIDs, but their Mach service reported active = 0 in every sample, including while the job was running. The same endpoint port remained assigned and the prior exit code remained 0. The trace completed, the VM stopped within the cap, and the final frame showed boot text.
- This rules out a simple absence of the per-session process. It does not prove the service never checked in between samples. Together with the synchronous logind wait and nil session owner, it prioritizes the guest responder/check-in or build provenance over graphics changes.
- Next, verify how the normal build path can preserve the exact source identity and metadata of the translated daemons, then compare in a disposable VM under unchanged guest policy. Require an observed active endpoint, an actual reply to logind, and a responsive desktop as separate milestones.

### Desktop process metadata comparison

Read-only comparison of the exact 27.3 upstream source tree against the staged x86 tree, using the tested metadata reader:

| Process | Original identifier and entitlement count | Staged identifier and entitlement count |
| --- | --- | --- |
| logind | com.apple.logind, 5 (3 session-related) | logind, 0 |
| loginwindow | com.apple.loginwindow, 103 (5 session-related) | loginwindow, 0 |
| WindowServer | com.apple.WindowServer, 61 | com.apple.WindowServer, 61 |

The loss is not uniform across the translated desktop stack. The live guest already confirmed the zero count for logind; loginwindow's staged result has not been independently read from a live process. Next verify where the two affected outputs are re-signed and require identity/metadata preservation in the normal build before any controlled boot. Do not change guest policy. No new VM was started for this static check.

### Import-check metadata safeguard

- The build log reports that the import-check stage rewrote 713 of 1,068 translations. Its re-signing path previously treated a failed identifier or entitlement inspection as a missing value and proceeded. That behavior matches the observed fallback identifiers and empty metadata, though it does not prove the login wait is caused by those losses.
- Added a local safeguard: a failed inspection or unexpected entitlement output now stops the build; successful inspection of a genuinely empty record is still supported. The existing thin-x86 reader correction remains separate. Eight targeted import-check tests passed in WSL, including one new regression; the real-cache test was not run. No image was generated or booted and nothing was pushed.
- Next verify both daemons' ordinary translated outputs after import-check in isolated staging against the version-matched source identifiers and metadata. Only then use an unchanged-policy disposable guest to assess the login handshake.

### Two-process isolated build verification

Rebuilt only logind and loginwindow from the local version-matched 26C5056a sources using the cached Mac-built runtime. Ran the actual anathema-core import-check implementation on those two files in private staging, with the same Rosetta cache directory, source layer and AOT-path list as the normal build. Import-check changed both files (30 library references and 184 imports made weak in total), so this exercised the post-processing and re-signing step rather than just the reader. Afterward the logind and loginwindow identifiers and all 5 and 103 source entitlement entries respectively matched the original inputs exactly. No image, system or physical disk was written. This verifies the targeted build correction, not whether a guest will accept the outputs or whether the desktop will boot. The next test should use a disposable overlay and the normal staging path, without changing guest security settings.

### Upstream update and disposable metadata staging

- Fetched upstream main from 40c194f to ddc5a3d without merging. Seven commits narrow setup and target preflight to the 26C5056a KDK and add warm-reset reporting for the previous boot's selected display/trial settings. No new guest boot result was reported. Also inspected agent/beta-merge (driver and no-Tahoe integration), agent/core-integrate (core CLI and Mac-built runtime CI), agent/core-notahoe (one KDK), and agent/no-tahoe (beta guide). The branch's normal post-password spinner does not explain this earlier session-init failure.
- Started one bounded offline virtual staging run, qemu-login-metadata-install-01. The checked package contains only the two outputs already verified after normal import-check. Their bytes are carried read-only; only a new disposable overlay is writable. The staging script requires the existing guest codesign verification on both files and does not change guest policy. Diagnostic markers distinguish carrier start, signature rejection, writable-path rejection, and accepted staging. Staging does not count as a boot or desktop fix.
- The staging run reached ZMETA_STAGED after both outputs passed the guest codesign strict verification, were copied to normal paths only on the disposable overlay, and were read back byte-for-byte. The staging VM exited. The qemu-login-metadata-boot-01 child cold boot has no carrier and uses a read-only observation job instead of the installer; it does not write the staging disk or change guest policy. No desktop success is implied by staging.
- The cold boot did not reach the rebuilt login processes. Its serial log stopped after the loader copied the kernel and jumped; the framebuffer still showed the boot-services handoff, and the 300-second run did not reach ZBOOT. It did not test whether the metadata correction fixes login. Reestablish the kernel handoff on a controlled baseline before attributing this stall to either rebuilt file.

### Upstream merged into Zenbook

- Local zenbook-apfs-26c5056a now includes upstream/main ddc5a3d in merge abc62a5. Resolved 15 conflicts in a separate checkout before advancing the branch. The merge preserves both APFS writers, the Zenbook Radeon/HDA/MediaTek probes, the suspend-safe preallocated AMD topology patch list, and upstream warm-reset display reporting. Seven original local edited or untracked files were byte-identical immediately after the fast-forward.
- The integrated APFS, QEMU report, boot report, core import-check and KDK suites passed 57 targeted tests; one real-cache test was ignored. The merged UEFI loader built. On the actual local branch including the preserved uncommitted edits, import-check passed eight tests and the translator passed 25 tests. No GitHub push and no physical disk write.
- The previous metadata-preserving cold boot used the previous loader and stopped at the kernel handoff. It did not exercise the rebuilt login components. The merged loader is not yet boot-tested; use a fresh virtual baseline to separate handoff reliability from the later login test.
- Built the merged release loader (SHA-256 e68d9ec1fc833ebb3ba84c9a16cb1750f102025f57353e2f1fde0a6e7b1535) and verified it byte-for-byte after replacing only BOOTX64.EFI on a copied virtual ESP. The offline qemu-merged-loader-baseline-01 run uses the original virtual APFS/GPT contents as read-only backing, no staged metadata replacements and no physical drives. It isolates whether the merged loader reaches kernel/userspace on the existing baseline within five minutes.
- The merged-loader baseline reached launchd and Early boot complete; its late frame was still boot text, with no responsive desktop. The separate qemu-merged-loader-metadata-02 test was then prepared against the actual staged virtual ESP rather than assuming it matched the pre-stage baseline. Replacing only the merged loader changed ten 64 KiB regions; the complete test ESP readback matched the prepared ESP. The new child retains the validated login components and read-only diagnostics without a carrier or physical disk. This run must prove that the patched processes start, the endpoint activates, and the GUI responds before calling the desktop fixed.
- First observed successful session-owner handoff: on qemu-merged-loader-metadata-02, logind PID 106 returned from SOStartSessionWithOptions with 0x186a4, where baseline logind stayed blocked. loginwindow PID 140 received and retained a non-null session owner from sessionOwnerForNewSessionWithAuditSessionID, where baseline repeatedly got nil and exited. The early frame still showed boot text. These are guest session milestones only; GUI and user input remain unverified.

### First visible and responsive QEMU login screen

- In qemu-merged-loader-metadata-02, both rebuilt files ran with valid signing and nonempty source metadata according to guest procinfo; both jobs were running with no recorded exit. The native session request returned and Login Port Juggler retained a non-null owner. Loginwindow started SecurityAgent and posted loginUIUp.
- At the 180-second frame the guest displayed the macOS password screen for the synthetic test account. Virtual Tab changed focus visibly (the password-entry control gained or lost the blue focus ring across the before/after frames). This verifies a drawn login screen and input, not authentication, Finder, Dock, or the desktop. No password was read, sent, or entered. The run inherited the manual-login diagnostic overlay chain.
- Next check a normally authenticated boot. Prefer an isolated staging copy based on the original test image and its existing login configuration, rather than altering authentication settings on this diagnostic chain. If standard manual login is needed, have the user enter the existing test password directly in a visible VM; do not put it in chat, shell history, or Git. All subsequent VM launches remain offline and bounded, with physical drives excluded.
- Started qemu-merged-loader-original-config-stage-01 from the merged-loader baseline, whose APFS backing is the original test image rather than the manual-login experiment chain. The only diagnostic overlay change is the already-tested staging job for the two built and verified files; no preference or account setting was changed. Require ZMETA_STAGED and a stopped VM before testing a separate cold boot.

- The original-configuration staging run reached ZMETA_STAGED: both rebuilt services passed the guest's signature check and were staged on the virtual overlay. The follow-up qemu-login-desktop-check-01 cold boot uses a read-only diagnostic in place of the staging job, no carrier, and the original login preferences. Its five-minute outcome is pending. No physical drives are attached.

### Original-login cold boot: Finder opens; desktop not yet complete

- qemu-login-desktop-check-01 used the merged loader and both signing-metadata-preserving login services. Its original test login configuration reached the Finder menu bar by 180 seconds. No password was supplied during the run, and no account or login preference was changed.
- A virtual Command-N made Finder highlight File and eventually open a real window, visible at 240 seconds and still present at the 300-second cap. It remained on a loading state over a black background. Moving the virtual pointer toward the bottom did not reveal the Dock. This verifies session entry and input reaching Finder, but not a fully usable desktop, a working Dock, Metal, or bare-metal boot.
- Next probe: read the console UID and observe Finder, Dock, WindowServer and runningboardd in an offline child with the same settings. Separate Dock not launched from Dock alive but not rendering, and Finder waiting from Finder exiting. No additional authentication change, system rebuild, or physical disk use.
