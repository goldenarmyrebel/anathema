#!/bin/bash
set -euo pipefail
SRC=@EVIDENCE@/stick-next66-staged.img
WANT=fb267d0e1d0abe7459f82bf23afc85c3cd2d4e0798ef933b5e4d49c1bfa2584c
LEN=209715200

GOT=$(sha256sum "$SRC" | awk '{print $1}')
[ "$GOT" = "$WANT" ] || { echo "staged hash mismatch: $GOT"; exit 1; }

dev=""
for i in $(seq 20); do
    for d in /sys/block/sd*; do
        [ -f "$d/size" ] || continue
        if [ $(( $(cat "$d/size") * 512 )) = 500107862016 ]; then
            dev="/dev/${d##*/}"
            break 2
        fi
    done
    sleep 1
done
[ -n "$dev" ] || { echo "SSD not visible in WSL"; exit 1; }
part="${dev}1"
psize=$(( $(cat "/sys/block/${dev##*/}/${part##*/}/size") * 512 ))
echo "target $part size=$psize"
[ "$psize" = "$LEN" ] || { echo "partition size mismatch: $psize != $LEN"; exit 1; }

echo "writing $LEN bytes via dd bs=4M conv=fsync..."
timeout 90 dd if="$SRC" of="$part" bs=4M conv=fsync status=progress
sync
echo "verifying sha256..."
BACK=$(head -c "$LEN" "$part" | sha256sum | awk '{print $1}')
echo "readback=$BACK"
[ "$BACK" = "$WANT" ] || { echo "VERIFY FAIL"; exit 1; }
echo "VERIFY PASS esp $WANT"
