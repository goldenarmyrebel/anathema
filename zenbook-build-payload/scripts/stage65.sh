#!/bin/bash
set -euo pipefail
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next64-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next65-staged.img
OUT=@EVIDENCE@/stick-next65-staged.img

cp -f "$SRC" "$DST"
mkdir -p /tmp/esp65rw
mount -o loop "$DST" /tmp/esp65rw
python3 - <<'PY'
from pathlib import Path
p = Path("/tmp/esp65rw/anathema/xargs.txt")
s = p.read_text().strip()
if "an120hz=" not in s:
    s = s + " an120hz=drr"
p.write_text(s + "\n")
print("XARGS:", p.read_text().strip())
PY
sync
umount /tmp/esp65rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" "$OUT"
sha256sum "$OUT"
