# Diskless VirtIO and Radeon host experiments

These tests run outside macOS. They do not install a kext or establish
native Radeon, guest acceleration, or Metal support.

- VirtIO: compile AnathemaAccel/test_virtio_guest.cpp as a standalone C++17
  program, then pass its executable to virtio_gpu_qtest.py with --guest
  and point --qemu to a QEMU binary with the VirGL backend. The harness
  uses a diskless VM and checks red/green 4x4 pixel readback and teardown.
- Radeon: compile AnathemaRadeonProbe/test_radeon_idle_ring.cpp as C++17
  and run it. It writes and checks an ordinary host memory fixture.
  The fixture never maps a GPU queue, rings a doorbell or executes work.

Protocol references: [OASIS VirtIO 1.2](https://docs.oasis-open.org/virtio/virtio/v1.2/virtio-v1.2.html),
[QEMU VirtIO GPU](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html)
and [AMD ROCr API](https://rocm.docs.amd.com/projects/ROCR-Runtime/en/develop/api-reference/api.html).
This split contains source-only test code authored in the Zenbook work;
the macOS adapters, reference checkout, shaders, firmware and built
artifacts are not part of this change.
