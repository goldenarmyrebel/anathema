#!/bin/bash
set -euo pipefail
OUT=@BUILD_HOME@/zen-gmc/kc-fast
KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu4-drr120v3-dmg-amfi-mt2
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next66-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next67-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp67rw
mount -o loop "$DST" /tmp/esp67rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp67rw/anathema/xkc.bin
sync
umount /tmp/esp67rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next67-staged.img
sha256sum @EVIDENCE@/stick-next67-staged.img
