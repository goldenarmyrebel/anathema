#!/usr/bin/env bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
SRC=$S/stick-next44-staged.img
PRELOGO=$S/stick-next30-staged.img
DST=$S/stick-next45-staged.img

mkdir -p /tmp/esp30ro /tmp/esp45rw
# Extract pre-logo BOOTX64.EFI
mount -o loop,ro "$PRELOGO" /tmp/esp30ro
cp -f /tmp/esp30ro/EFI/BOOT/BOOTX64.EFI /tmp/BOOTX64-nologo.EFI
umount /tmp/esp30ro
sha256sum /tmp/BOOTX64-nologo.EFI

cp -f "$SRC" "$DST"
mount -o loop "$DST" /tmp/esp45rw
# 1. Revert radeon=vcn -> radeon=sdma
sed -i 's/\bradeon=vcn\b/radeon=sdma/g' /tmp/esp45rw/anathema/xargs.txt
# 2. Restore pre-logo BOOTX64.EFI and remove xlogo.raw
cp -f /tmp/BOOTX64-nologo.EFI /tmp/esp45rw/EFI/BOOT/BOOTX64.EFI
rm -f /tmp/esp45rw/anathema/xlogo.raw
sync
umount /tmp/esp45rw

# Verify read-back cleanly
mount -o loop,ro "$DST" /tmp/esp45rw
echo "=== VERIFY ==="
echo "XARGS: $(cat /tmp/esp45rw/anathema/xargs.txt)"
echo "BOOTX64: $(sha256sum /tmp/esp45rw/EFI/BOOT/BOOTX64.EFI)"
[ ! -e /tmp/esp45rw/anathema/xlogo.raw ] && echo "XLOGO: removed" || { echo "ERROR: xlogo still present"; exit 1; }
[ ! -e /tmp/esp45rw/anathema/xgop ] && echo "XGOP: removed (native 2880x1800)" || { echo "ERROR: xgop still present"; exit 1; }
umount /tmp/esp45rw

chown @BUILD_USER@:@BUILD_USER@ "$DST"
rm -f /tmp/BOOTX64-nologo.EFI
sha256sum "$DST"
stat -c '%s' "$DST"
