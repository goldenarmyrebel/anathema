# Zenbook S 16 APFS build handoff

Last checked: 2026-12-13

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
