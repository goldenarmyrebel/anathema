"""Read-only layout preflight for thin little-endian 64-bit Recovery Mach-O files."""
import argparse
from pathlib import Path
from struct import unpack_from


def check(path):
    data = path.read_bytes()
    if data[:4] != bytes.fromhex("cffaedfe"):
        raise ValueError("expected a thin 64-bit Mach-O")
    count, size = unpack_from("<II", data, 16)
    pos, end = 32, 32 + size
    if end > len(data):
        raise ValueError("truncated load commands")
    errors = []
    segments = []
    chained = None
    for _ in range(count):
        if pos + 8 > end:
            raise ValueError("truncated load command")
        cmd, length = unpack_from("<II", data, pos)
        if length < 8 or pos + length > end:
            raise ValueError("invalid load command length")
        if cmd == 0x19:
            if length < 72:
                raise ValueError("truncated segment")
            name, va, _, off, stored, _, _, n, _ = unpack_from("<16sQQQQIIII", data, pos+8)
            name = name.rstrip(b'\0').decode()
            segments.append(name)
            if 72 + 80*n > length:
                raise ValueError("truncated sections")
            if stored and (va-off) % 4096:
                errors.append(f"{name} page mismatch {va:#x} vs file {off:#x}")
            for i in range(n):
                section, _, addr, _, _, power = unpack_from("<16s16sQQII", data, pos+72+80*i)
                if power > 63 or addr % (1 << power):
                    errors.append(f"{name}/{section.split(bytes(1))[0].decode()} {addr:#x} violates 2^{power}")
        elif cmd == 0x80000034:  # LC_DYLD_CHAINED_FIXUPS
            if length < 16:
                raise ValueError("truncated chained fixups command")
            chained = unpack_from("<II", data, pos+8)
        pos += length
    if pos != end:
        raise ValueError("load command size mismatch")
    print(path.name, len(errors), "layout issues")
    if chained and chained[1]:
        base, size = chained
        if size < 28 or base + size > len(data):
            raise ValueError("invalid chained fixups payload")
        starts, _, _, imports = unpack_from("<IIII", data, base+4)
        if starts < 28 or starts + 4 > size:
            raise ValueError("invalid chain starts")
        nseg, = unpack_from("<I", data, base+starts)
        if nseg > len(segments) or starts + 4 + nseg*4 > size:
            raise ValueError("invalid chain segment table")
        offsets = unpack_from(f"<{nseg}I", data, base+starts+4)
        covered = [name for name, off in zip(segments, offsets) if off]
        print("  chained imports", imports, "segments with chain starts", covered)
    else:
        print("  no chained fixups payload")
    for issue in errors:
        print(" ", issue)
    return bool(errors)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    raise SystemExit(int(any([check(p) for p in parser.parse_args().files])))
