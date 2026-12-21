#!/bin/bash
set -euo pipefail
umount -l /tmp/esp61rw 2>/dev/null || true
umount -l /tmp/esp61rw2 2>/dev/null || true
losetup -d /dev/loop0 2>/dev/null || true
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next60-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next61-staged.img
XKC=@BUILD_HOME@/zen-gmc/kc-fast/xkc-fast-acfix-mtgate-wifiamsdu2-msalog-dmg-amfi-mt2.bin
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp61rw2
mount -o loop "$DST" /tmp/esp61rw2
cp -f "$XKC" /tmp/esp61rw2/anathema/xkc.bin
sync
umount /tmp/esp61rw2
mount -o loop,ro "$DST" /tmp/esp61rw2
echo "XKC_IN_ESP: $(sha256sum /tmp/esp61rw2/anathema/xkc.bin)"
umount /tmp/esp61rw2
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next61-staged.img
sha256sum @EVIDENCE@/stick-next61-staged.img
