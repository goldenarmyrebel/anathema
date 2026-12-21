#!/bin/bash
set -euo pipefail
VCN=@EVIDENCE@/vcn_dec_probe-macos
VCN_WANT=dfd037783ab6b7289a80ff1c9bee29b7dcc40a5b08602d2bdeaceee65987e2d7
A=@BUILD_HOME@/m27-26C62-appfix-scratch/int2/target/release/anathema-media

VGOT=$(sha256sum "$VCN" | awk '{print $1}')
[ "$VGOT" = "$VCN_WANT" ] || { echo "vcn probe hash mismatch: $VGOT"; exit 1; }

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
echo "copying vcn_dec_probe-macos to M27 Users/anathema/vcn_dec_probe on $T..."
timeout 60 "$A" apfs-edit "$T" --volume M27 put Users/anathema/vcn_dec_probe --from "$VCN" --mode 0755
echo "VCN PROBE INSTALLED on M27"
