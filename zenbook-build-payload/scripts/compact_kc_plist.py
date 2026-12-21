#!/usr/bin/env python3
import hashlib, plistlib, struct
from pathlib import Path

src = Path("@BUILD_HOME@/zen-gmc/kc-fast/xkc-fast-mt-wifi-dmg.bin")
dst = Path("@BUILD_HOME@/zen-gmc/kc-fast/xkc-fast-mt-wifi-dmg-compact.bin")
b = bytearray(src.read_bytes())

plist_off = struct.unpack_from("<Q", b, 24)[0]
plist_len = struct.unpack_from("<Q", b, 32)[0]
s = 64 + plist_off
raw = bytes(b[s:s + plist_len])
assert raw.endswith(b"\x00"), "expected trailing NUL"
xml_orig = raw[:-1]
plistlib.loads(xml_orig)

# Strip leading tabs only (zero semantic change, saves ~68 KB)
xml_compact = b"\n".join(line.lstrip(b"\t") for line in xml_orig.split(b"\n"))
plistlib.loads(xml_compact)
new_plist = xml_compact + b"\x00"
assert len(new_plist) < len(raw)

# Replace in-place, zero-pad the remainder, keep file size & STUB_VA identical
b[s:s + len(new_plist)] = new_plist
b[s + len(new_plist):s + len(raw)] = b"\x00" * (len(raw) - len(new_plist))
struct.pack_into("<Q", b, 32, len(new_plist))

dst.write_bytes(b)
print(f"plist_off={plist_off:#x} old_len={plist_len:#x} ({plist_len}) -> new_len={len(new_plist):#x} ({len(new_plist)})")
print(f"saved {plist_len - len(new_plist)} bytes (total file len unchanged: {len(b)})")
print("SHA-256:", hashlib.sha256(b).hexdigest())
