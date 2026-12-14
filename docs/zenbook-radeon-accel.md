# Radeon 880M acceleration: Zenbook bring-up plan

Target: ASUS UM5606WA, Radeon 880M (1002:150e rev c4, subsystem 1043:1df3, RDNA 3.5/gfx1150). Pinned Anathema 27.3 build: 26C5056a. The following are separate gates, not one driver load.

## What exists now

- At Zenbook base be2701c, both AnathemaAccel IOKit personalities match 1234:1111 only (QEMU stdvga). The active AnathemaGA implementation publishes a software accelerator interface, copies scanout rows on the CPU, and synthesizes 60 Hz vblank. A registered IOAccelerator service is not GPU execution. Do not add the ASUS PCI ID to this personality to call the GPU supported.
- The Radeon-specific AnathemaFB branch identifies the card and deliberately declines takeover, leaving the firmware framebuffer in place. A visible desktop, wallpaper, or high refresh rate is not proof of accelerated rendering.
- The locally extracted 26C5056a KDK contains x86_64 IOAcceleratorFamily2 (492) and IOGPUFamily (163.1.4), but no AMD GPU driver in the audited AMD controller/Radeon bundle list. The extracted AppleParavirtGPUIOGPUFamily has only ARM slices. These framework interfaces are useful integration points, not a transport for Radeon jobs.
- The separate [Intel Mac SDK CI](https://github.com/sreevenk99/anathema/actions/runs/49219072195) compiled the Metal acceptance probe; no shader ran on the Zenbook. The offline AMD compiler fixture establishes gfx1150 code generation only.

## Recommended order and evidence

1. **Native framebuffer baseline.** Recover repeatable native boot and a usable internal panel without taking over its firmware scanout. Capture PCI identity, resolution, pitch and existing display ownership. Preserve a known-good route back. Do not change timing, power states or firmware configuration as part of the compute test.
2. **Prove a real command queue before integrating Metal.** Bring up compatible AMD firmware and a minimal isolated queue with validated GPU memory, completion fencing, timeouts and a reset/cleanup path. Submit only a driver-owned job to a dedicated test buffer, with no access to arbitrary caller memory. Test a command-processor write first, then a shader with known output. Require successful completion and CPU readback; error or timeout must not count as success. The [Linux GFX11 test](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/amd/amdgpu/gfx_v11_0.c) is precedent for the write-plus-fence check, not code copied into this branch.
3. **Add a macOS graphics client.** Prototype the 27.3 user/kernel contract and cache synchronization for one bounded offscreen workload. Keep the public acceptance test independent: it requires the exact PCI/subsystem match, a completion callback, 256 correct output words and valid GPU timestamps. Driver-side fence/counter evidence should agree to rule out a CPU rendering stand-in. Only then evaluate shared IOSurfaces, presentation and a stable WindowServer.
4. **Validate display and video separately.** DCN owns the actual panel; VCN handles video; graphics/compute is a different engine. Check repeatable compositor output before tuning refresh, brightness, sleep/wake or external outputs. Preserve rollback to firmware scanout. Never conflate a frame-rate report with a verified Metal dispatch.

## Reuse boundaries

[Mesa RADV](https://docs.mesa3d.org/drivers/radv.html) is the preferred source to evaluate for the Vulkan userspace path and shader pipeline, but its existing winsys expects a Linux amdgpu/DRM interface. A Darwin transport/backend is needed; installing RADV alone cannot talk to the hardware. The [AMDGPU architecture](https://docs.kernel.org/gpu/amdgpu/driver-core.html) documents the split between GPU memory, power/firmware, interrupt handling, graphics and display. Verify licenses per file and use public interfaces or original code. Do not distribute AMD firmware or Apple components from the project.

The [Strix Point preview architecture](https://github.com/Shrewdzl/strix-point-radeon-macos/blob/main/docs/ARCHITECTURE.md) supports this decomposition: distinct GPU core, framebuffer, accelerator bridge and Metal-to-Vulkan userspace, not a PCI-ID patch. Its authors report operation only on their reference 880M notebook with Tahoe/OpenCore. Keep its noncommercial components and machine-specific packaging out of the fork. Treat macOS 27.3 private driver interfaces as a compatibility risk; no evidence yet that the Tahoe plugin works unchanged here. Do not bypass signing or security checks to test a prototype.

## Next decision

Leave the current QEMU software display path intact. Do not start by porting the full preview or integrating WindowServer. The first native experiment should be the bounded scratch-buffer queue test after normal boot is restored and reliable. Until then, continue source/build checks; virtual VGA cannot validate the physical Radeon.
