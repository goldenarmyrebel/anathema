#!/usr/bin/env python3
"""Read-only MT7925 firmware preflight. Does not access PCI or upload firmware."""
import argparse
import hashlib
import json
import struct
from pathlib import Path

# MediaTek firmware update as published in linux-firmware 15110556531b.
# Files are not bundled. Pin the pair together rather than mixing revisions.
FIRMWARE = (
    ("WIFI_MT7925_PATCH_MCU_1_1_hdr.bin", 188192,
     "c880a125a2928087fe3ac8a57798aff22a26ea2c57cf55f8c8cea4f1410354e5"),
    ("WIFI_RAM_CODE_MT7925_1_1.bin", 1391224,
     "968a760775503fdc695b8e62b8a82251feb3fa791b9feda38486b6c6a6c24a07"),
)


def patch_regions(blob):
    if len(blob) < 96:
        raise ValueError("truncated patch header")
    count, = struct.unpack_from(">I", blob, 44)
    floor = 96 + 64 * count
    if count == 0 or floor > len(blob):
        raise ValueError("invalid patch table bounds")
    regions = []
    for idx in range(count):
        kind, start, span, target, length, flags = struct.unpack_from(">6I", blob, 96 + 64 * idx)
        if kind & 0xffff != 2 or start < floor or span == 0 or span > len(blob) - start:
            raise ValueError(f"invalid patch region {idx}")
        if not length or length > span or not target or target + length > 1 << 32:
            raise ValueError(f"invalid patch transfer {idx}")
        if any(start < end and other < start + span for other, end in
               ((entry["offset"], entry["offset"] + entry["span"]) for entry in regions)):
            raise ValueError(f"overlapping patch region {idx}")
        regions.append(dict(offset=start, length=length, span=span, target=target, flags=flags))
    return regions


def ram_regions(blob):
    if len(blob) < 36:
        raise ValueError("truncated RAM trailer")
    trailer = len(blob) - 36
    count = blob[trailer + 2]
    if not count or blob[trailer] != 0x18 or blob[trailer + 3] != 2:
        raise ValueError("unrecognized MT7925 RAM trailer")
    floor = trailer - count * 40
    if floor < 0:
        raise ValueError("truncated RAM table")
    cursor = 0
    regions = []
    for idx in range(count):
        target, length, flags = struct.unpack_from("<IIB", blob, floor + 40 * idx + 16)
        skip = bool(flags & 0x40)
        if not length or length > floor - cursor:
            raise ValueError(f"out-of-bounds RAM region {idx}")
        if not skip and (not target or target + length > 1 << 32):
            raise ValueError(f"invalid RAM target {idx}")
        regions.append(dict(offset=cursor, length=length, target=target, flags=flags, transfer=not skip))
        cursor += length
    if cursor != floor:
        # The pinned release puts vendor build metadata, not a transfer region,
        # between the RAM payload and the region descriptors.
        gap = blob[cursor:floor]
        fence = b"#" * 16
        if (len(gap) < 36 or len(gap) > 4096 or not gap.startswith(fence)
                or not gap.endswith(fence) or int.from_bytes(gap[16:20], "little") != len(gap) - 36):
            raise ValueError("invalid RAM build metadata")
    if not any(r["transfer"] for r in regions):
        raise ValueError("no transferable RAM regions")
    return regions


def preflight(directory):
    plan = {}
    for (name, expected_size, expected_hash), parser in zip(FIRMWARE, (patch_regions, ram_regions)):
        path = directory / name
        with path.open("rb") as file:
            blob = file.read(expected_size + 1)
        if len(blob) != expected_size or hashlib.sha256(blob).hexdigest() != expected_hash:
            raise ValueError(f"{name}: size or SHA-256 does not match the pinned release")
        plan[name] = parser(blob)
    return plan


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("firmware_directory", type=Path)
    args = cli.parse_args()
    try:
        plan = preflight(args.firmware_directory)
    except (OSError, ValueError) as e:
        cli.exit(1, f"MT7925 preflight: {e}\n")
    print(json.dumps(plan, indent=2))


if __name__ == "__main__":
    main()
