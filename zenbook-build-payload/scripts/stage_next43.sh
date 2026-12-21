#!/usr/bin/env bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
SRC=$S/stick-next42-staged.img
DST=$S/stick-next43-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp43rw
mount -o loop "$DST" /tmp/esp43rw
BEFORE=$(cat /tmp/esp43rw/anathema/xargs.txt)
echo "BEFORE: $BEFORE"
if ! grep -q 'anxwifi_country=' /tmp/esp43rw/anathema/xargs.txt; then
    printf '%s anxwifi_country=US\n' "$(cat /tmp/esp43rw/anathema/xargs.txt | tr -d '\r\n')" > /tmp/esp43rw/anathema/xargs.txt
fi
AFTER=$(cat /tmp/esp43rw/anathema/xargs.txt)
echo "AFTER:  $AFTER"
sync
umount /tmp/esp43rw
# Verify read-back cleanly
mount -o loop,ro "$DST" /tmp/esp43rw
echo "VERIFY: $(cat /tmp/esp43rw/anathema/xargs.txt)"
echo "XGOP:   $(cat /tmp/esp43rw/anathema/xgop)"
umount /tmp/esp43rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
sha256sum "$DST"
stat -c '%s' "$DST"
