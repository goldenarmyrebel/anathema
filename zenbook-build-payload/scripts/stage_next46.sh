#!/usr/bin/env bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
SRC=$S/stick-next45-staged.img
LOGO=$S/stick-next44-staged.img
DST=$S/stick-next46-staged.img

mkdir -p /tmp/esp44ro /tmp/esp46rw
mount -o loop,ro "$LOGO" /tmp/esp44ro
cp -f /tmp/esp44ro/EFI/BOOT/BOOTX64.EFI /tmp/BOOTX64-logo.EFI
cp -f /tmp/esp44ro/anathema/xlogo.raw /tmp/xlogo.raw
umount /tmp/esp44ro

cp -f "$SRC" "$DST"
mount -o loop "$DST" /tmp/esp46rw
cp -f /tmp/BOOTX64-logo.EFI /tmp/esp46rw/EFI/BOOT/BOOTX64.EFI
cp -f /tmp/xlogo.raw /tmp/esp46rw/anathema/xlogo.raw
sync
umount /tmp/esp46rw

# Verify read-back cleanly
mount -o loop,ro "$DST" /tmp/esp46rw
echo "=== VERIFY ==="
echo "XARGS: $(cat /tmp/esp46rw/anathema/xargs.txt)"
echo "BOOTX64: $(sha256sum /tmp/esp46rw/EFI/BOOT/BOOTX64.EFI)"
echo "XLOGO:   $(sha256sum /tmp/esp46rw/anathema/xlogo.raw)"
[ ! -e /tmp/esp46rw/anathema/xgop ] && echo "XGOP: removed (native 2880x1800)" || { echo "ERROR: xgop still present"; exit 1; }
umount /tmp/esp46rw

chown @BUILD_USER@:@BUILD_USER@ "$DST"
rm -f /tmp/BOOTX64-logo.EFI /tmp/xlogo.raw
cp -f "$DST" @EVIDENCE@/stick-next46-staged.img
sha256sum @EVIDENCE@/stick-next46-staged.img
stat -c '%s' "$DST"
