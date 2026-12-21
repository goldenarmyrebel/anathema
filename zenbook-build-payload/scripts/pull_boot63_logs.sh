#!/bin/bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
A=$S/int2/target/release/anathema-media
OUT=@EVIDENCE@/ssd-boot63/volume/logs
mkdir -p "$OUT"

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
echo "WSL read-only target: $T"
v() { timeout 60 "$A" apfs-edit "$T" --volume M27 "$@"; }
for f in anathema-kernel.log anathema-metal.log anathema-wifi.log; do
    if v stat "Library/Logs/$f" >/dev/null 2>&1; then
        echo "  pulling $f"
        v get "Library/Logs/$f" --out "$OUT/$f" >/dev/null 2>&1 || true
    fi
done
for u in vcn-probe.log; do
    if v stat "Users/anathema/$u" >/dev/null 2>&1; then
        echo "  pulling $u"
        v get "Users/anathema/$u" --out "$OUT/$u" >/dev/null 2>&1 || true
    fi
done
echo "PULL M27 LOGS DONE"
