# Getting macOS 27.3 working on the Zenbook S 16

Proposed test sequence, 2026-12-13. Based on the [handoff through be2236e](zenbook-apfs-handoff.md) and saved test logs. The target is build `26C5056a` on the UM5606WA with Ryzen AI 9 365 and Radeon 880M.

**First goal** is a usable 27.3 desktop in QEMU. Require an authenticated session, visible Finder and Dock, a window that responds to input and a repeat cold boot. Then test the internal panel and input on the Zenbook. Keep the Recovery port separate so a missing Recovery framework cannot block the desktop investigation.

## Starting point

- The Seagate write and readback succeeded. No successful physical boot has been demonstrated. The USB has the earlier kernel collection and `anfb=5`. Keep it as a reference. Leave both physical disks out of the VM.
- The full system reached early boot completion. In three samples, WindowServer and logind had PIDs, but neither loginwindow job had one. A manual start of the system job exited with status zero. This leaves the session launch and display output as separate questions.
- The staged tree contains loginwindow and test autologin files. Its Installer Progress job is disabled. It lacks the Recovery daemon and System/Installation. The USB writer's generic installer message does not establish which GUI should open. See [root preparation](../crates/anathema-rootapply/src/lib.rs) and [USB writer](../crates/anathema-core/src/stick.rs).
- Longer waits, changing framebuffer flags and suppressing the PerfPowerServices warning did not produce a desktop. Avoid repeating those runs without a new measurement.

## First experiment – identify the missing transition

Use the existing WSL output directory `zenbook-apfs-26C5056a`. Create a fresh disposable overlay above `net-test.vmdk`. Preserve `net-esp.raw`, `net-apfs.img` and `net-gpt.raw` together. Use a new run directory for every test. Keep q35, KVM, host CPU, one vCPU, 8 GiB, OVMF, standard VGA, USB keyboard and mouse, and the original `anfb=5`. Limit each diagnostic run to five minutes.

1. **Verify the intended session offline.** Inspect the actual guest launch jobs for the installer, loginwindow, WindowServer and logind. Record the executable paths, launch conditions, session type and whether each executable is present and runnable on x86. Check the test user's record and home ownership without logging credentials. If a dedicated installer is configured, test its launch explicitly and report that result separately from desktop login.
2. **Observe one boot before changing behavior.** Adapt the existing `qemu-login-trace-20261213` experiment. At 60, 120 and 240 seconds capture the active console user, session identifier, system and per-session job states, last exits, and the first relevant launch or loading error. Record WindowServer restarts, display mode, display-pipe enable and frame submission events alongside screenshots. A missing diagnostic marker means the trace needs repair.
3. **Follow the first failed transition.** Pick one row below for the next overlay. Keep the rest of the configuration unchanged.

| Observation | Next experiment | Evidence to advance |
| --- | --- | --- |
| No user session is created | Check account lookup, home ownership and login policy. Compare a single boot with test autologin disabled to see whether the manual login UI appears. | A responsive login screen or an authenticated console user |
| A session exists but its loginwindow job is idle or exits | Trace the actual session job's launch condition, executable and first failure. If a translated component fails, check that specific binary's imports and calling convention against the matching 27.3 cache. | The user session stays active and starts its GUI clients |
| The user session is alive but the screen remains on boot text | Compare a guest-side screenshot, if available, with the simultaneous QEMU frame. Log display power, surface creation, transaction submission and completion. | The first point where a drawn frame disappears is known |
| The desktop draws but ignores input | Trace the virtual USB keyboard and mouse through HID attachment and event delivery. Test a window focus change, typing and a click. | Visible, repeatable responses to keyboard and mouse |

If a guest screenshot shows a desktop while QEMU shows boot text, focus on the display pipe and framebuffer copy. If both lack windows, establish that a GUI client actually submitted a frame before changing the framebuffer. An unavailable screenshot alone settles neither question.

## Validate on the Zenbook

1. Reproduce the successful VM run from a fresh overlay. Record the source revision, runtime manifest, loader and kernel collection hashes, boot arguments, and the one change responsible. Preserve serial evidence and screenshots without credentials.
2. Compare those hashes with the Seagate staging files before expecting the USB to reproduce the result. The later hardware probes are separate. Plan any media update as a distinct operation after reviewing the differences.
3. Use an external boot test with no installation to the internal SSD. Start with firmware display output, external USB keyboard and mouse. Require a readable internal panel, stable desktop, working input and a second cold boot.
4. Test built-in keyboard and touchpad next. Verify speaker playback and a microphone recording independently. Then check camera, battery reporting, brightness and networking. Track Radeon acceleration, MT7925 connectivity and sleep separately. Device detection alone does not establish support.

## Separate Recovery experiments

- **Golden Gate 27.3.** The latest probe found the staged CoreRepairBase file, then dyld rejected the 32-byte alignment of `__TEXT/__objc_stubs` at `0x1BCCBDD50` and reported a path restriction. The shell returned 134 before recoveryosd started. Validate section and segment layout, imported pointers, rebases, bindings and Objective-C metadata offline against the matching cache. Require an isolated load and expected class lookup under normal policy before another VM run. If the required metadata cannot be recovered, stop that reconstruction and seek a compatible source. Lowering the alignment declaration alone proves nothing about the other references.
- **Recovery acceptance.** After the library loads, require a daemon entry marker, a shell reporting the expected build, then a visible chooser and a menu that responds to input. Use a disposable Recovery environment. The earlier full-system probes only tested component compatibility.
- **Tahoe control.** The Bluetooth-disabled 25G83 run displayed keyboard and mouse setup but did not accept input. Test the four cached USB HID entries identified in the handoff in that isolated control only. Keep Tahoe components out of the 27.3 build.

## Evidence to retain

For each run record the one change, boot configuration, timestamps, first failing event, final frame, input result and next decision. Compare with `qemu-login-trace-20261213/serial.log`, `qemu-gg273-compat-5min/serial.log` and `qemu-gg273-relative-5min/serial.log`. The Windows USB readback record is `anathema-cache/seagate-write.log`. Keep private logs, Apple binaries and images out of Git.
