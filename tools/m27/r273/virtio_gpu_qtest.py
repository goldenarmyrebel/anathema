"""Diskless QEMU PC qtest. Halted CPU, OS, PCI passthrough or physical disk."""
import struct
import subprocess
import argparse
import os
import tempfile
from pathlib import Path
import time


def probe(gl, binary, bios, guest=None):
    device = "virtio-gpu-gl-pci" if gl else "virtio-gpu-pci"
    args = [binary, "-bios", str(bios), "-accel", "tcg", "-nodefaults", "-machine", "pc",
            "-display", "egl-headless,gl=on" if gl else "none",
            "-device", device + ",addr=4", "-qtest", "stdio", "-qtest-log", os.devnull]
    with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as vm:
        def cmd(s):
            print(s, file=vm.stdin, flush=True)
            reply = vm.stdout.readline().split()
            if not reply or reply[0] != "OK":
                raise RuntimeError((s, reply))
            return int(reply[1], 16) if len(reply) > 1 else None

        def pci(off, value=None):
            cmd(f"outl 0xcf8 {0x80002000 + off}")
            return cmd("inl 0xcfc" if value is None else f"outl 0xcfc {value}")

        def put(a, data):
            cmd(f"write {a} {len(data)} 0x{data.hex()}")

        def reg(off, value=None, width="l"):
            addr = 0xe0000000 + off
            if value is None:
                return cmd(f"read{width} {addr}")
            cmd(f"write{width} {addr} {value}")

        try:
            if pci(0) != 0x10501af4 or pci(0x20) != 12:
                raise RuntimeError("unexpected PCI layout")
            pci(0x20, 0xe0000000)
            pci(4, 6)
            if guest:
                with subprocess.Popen([guest], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                      text=True) as driver:
                    try:
                        for line in driver.stdout:
                            vm.stdin.write(line)
                            vm.stdin.flush()
                            reply = vm.stdout.readline()
                            if not reply:
                                raise RuntimeError("QEMU stopped")
                            driver.stdin.write(reply)
                            driver.stdin.flush()
                        if driver.wait(timeout=3):
                            raise RuntimeError(f"guest queue failed at {driver.returncode}")
                        if cmd("readw 0x1000a2") != 13 or cmd("readl 0x100400") != 0xff00ff00:
                            raise RuntimeError("missing queue or final pixel evidence")
                        print("Guest queue verified red and green pixels and teardown")
                    finally:
                        if driver.poll() is None:
                            driver.kill()
                return
            reg(20, 0, "b")
            reg(20, 3, "b")
            reg(0, 0)
            features = reg(4)
            print(device, hex(features), flush=True)
            for page, bits in enumerate([int(gl), 1]):
                reg(0, page)
                if reg(4) & bits != bits:
                    raise RuntimeError("missing feature")
                reg(8, page)
                reg(12, bits)
            reg(20, 11, "b")
            if reg(20, width="b") != 11:
                raise RuntimeError("features rejected")
            reg(22, 0, "w")
            reg(24, 8, "w")
            for i, addr in enumerate([0x100000, 0x101000, 0x102000]):
                reg(32 + 8*i, addr)
                reg(36 + 8*i, 0)
            reg(28, 1, "w")
            reg(20, 15, "b")
            def submit(index, opcode, payload, expected, length, ctx=0):
                # Keep fences within 32 bits for the tested Windows GL backend.
                fence = index
                request = struct.pack("<IIQII", opcode, 1, fence, ctx, 0) + payload
                put(0x103000, request)
                put(0x100000, struct.pack("<QIHHQIHH", 0x103000, len(request), 1, 1,
                                          0x104000, length, 2, 0))
                cmd(f"writew {0x101004 + ((index - 1) % 8) * 2} 0")
                cmd(f"writew 0x101002 {index}")
                reg(0x3000, 0, "w")
                deadline = time.monotonic() + 3
                while cmd("readw 0x102002") != index:
                    if time.monotonic() > deadline:
                        raise TimeoutError(hex(opcode))
                    time.sleep(.01)
                used = 0x102004 + ((index - 1) % 8) * 8
                size = cmd(f"readl {used+4}")
                code = cmd("readl 0x104000")
                print(hex(opcode), hex(code), size, flush=True)
                if (cmd(f"readl {used}") or size != length or code != expected or
                        cmd("readl 0x104004") != 1 or cmd("readq 0x104008") != fence):
                    raise RuntimeError("invalid completion")
            submit(1, 0x100, b"", 0x1101, 408)
            if gl:
                submit(2, 0x200, struct.pack("<II64s", 3, 0, b"zen"), 0x1100, 24, 1)
                # 4x4 BGRA8 render target with one guest backing page.
                resource = struct.pack("<II", 1, 0)
                submit(3, 0x204, struct.pack("<12I", 1, 2, 1, 2, 4, 4, 1, 1, 0, 0, 0, 0), 0x1100, 24)
                submit(4, 0x106, struct.pack("<IIQII", 1, 1, 0x105000, 4096, 0), 0x1100, 24)
                submit(5, 0x202, resource, 0x1100, 24, 1)
                # VirGL CREATE_OBJECT(surface), SET_FRAMEBUFFER_STATE, CLEAR(color0).
                stream = struct.pack("<10I", 0x50801, 1, 1, 1, 0, 0, 0x30005, 1, 0, 1)
                stream += struct.pack("<II4fdI", 0x80007, 4, 1., 0., 0., 1., 0., 0)
                put(0x105000, bytes([0xa5])*64)
                submit(6, 0x207, struct.pack("<II", len(stream), 0) + stream, 0x1100, 24, 1)
                box = struct.pack("<6IQ4I", 0, 0, 0, 4, 4, 1, 0, 1, 0, 16, 0)
                submit(7, 0x206, box, 0x1100, 24, 1)
                for i in range(16):
                    pixel = cmd(f"readl {0x105000 + i*4}")
                    if pixel != 0xffff0000:
                        raise RuntimeError(f"pixel {i}: {pixel:#x}")
                print("Verified all 16 red pixels")
                green = struct.pack("<II4fdI", 0x80007, 4, 0., 1., 0., 1., 0., 0)
                submit(8, 0x207, struct.pack("<II", len(green), 0) + green, 0x1100, 24, 1)
                submit(9, 0x206, box, 0x1100, 24, 1)
                for i in range(16):
                    pixel = cmd(f"readl {0x105000 + i*4}")
                    if pixel != 0xff00ff00:
                        raise RuntimeError(f"green pixel {i}: {pixel:#x}")
                print("Verified all 16 green pixels after ring wrap")
                submit(10, 0x203, resource, 0x1100, 24, 1)
                submit(11, 0x201, b"", 0x1100, 24, 1)
                submit(12, 0x107, resource, 0x1100, 24)
                submit(13, 0x102, resource, 0x1100, 24)
        finally:
            vm.kill()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gl", action="store_true")
    parser.add_argument("--guest", help="compiled test_virtio_guest executable")
    parser.add_argument("--qemu", default="qemu-system-x86_64")
    options = parser.parse_args()
    with tempfile.TemporaryDirectory() as directory:
        # Let virtual fence timers advance without running firmware or an OS.
        bios = Path(directory) / "halt.bin"
        bios.write_bytes(bytes(65520) + bytes.fromhex("fa f4 eb fd") + bytes(12))
        probe(options.gl or bool(options.guest), options.qemu, bios, options.guest)
