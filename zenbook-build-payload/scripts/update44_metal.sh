#!/usr/bin/env bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
A=$S/int2/target/release/anathema-media
SRC=@BUILD_HOME@/zen-vk/metal/out/AnathemaMetal.bundle/Contents/Frameworks/libanametal.dylib
WANT=385591df608b630444020a96bcb1243271b34e12ad85324075416b1360af664b
DST="System/Library/Extensions/AnathemaMetal.bundle/Contents/Frameworks/libanametal.dylib"
BAK="System/Library/Extensions/AnathemaMetal.bundle/Contents/Frameworks/libanametal.dylib.before-perf"

GOT=$(sha256sum "$SRC" | awk '{print $1}')
[ "$GOT" = "$WANT" ] || { echo "source dylib sha256 mismatch: $GOT"; exit 1; }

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
T="$dev@p2"
echo "WSL target: $T"
v() { timeout 120 "$A" apfs-edit "$T" --volume M27 "$@"; }

if ! v stat "$BAK" >/dev/null 2>&1; then
    v get "$DST" --out /tmp/libanametal.before-perf
    echo "backup sha256: $(sha256sum /tmp/libanametal.before-perf | awk '{print $1}')"
    v put "$BAK" --from /tmp/libanametal.before-perf
fi

v put "$DST" --from "$SRC"

rm -f /tmp/libanametal.readback
v get "$DST" --out /tmp/libanametal.readback
BACK=$(sha256sum /tmp/libanametal.readback | awk '{print $1}')
[ "$BACK" = "$WANT" ] || { echo "VERIFY FAIL: $BACK"; exit 1; }
echo "VERIFY PASS libanametal.dylib $BACK"
