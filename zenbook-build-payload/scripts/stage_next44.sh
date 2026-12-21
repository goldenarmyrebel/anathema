#!/usr/bin/env bash
set -euo pipefail
S=@BUILD_HOME@/m27-26C62-appfix-scratch
SRC=$S/stick-next43-staged.img
DST=$S/stick-next44-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp44rw
mount -o loop "$DST" /tmp/esp44rw
rm -f /tmp/esp44rw/anathema/xgop
sync
umount /tmp/esp44rw
# Verify read-back cleanly
mount -o loop,ro "$DST" /tmp/esp44rw
echo "XARGS: $(cat /tmp/esp44rw/anathema/xargs.txt)"
if [ -e /tmp/esp44rw/anathema/xgop ]; then
    echo "ERROR: xgop still exists!"
    umount /tmp/esp44rw
    exit 1
else
    echo "XGOP:  removed (native 2880x1800)"
fi
umount /tmp/esp44rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
sha256sum "$DST"
stat -c '%s' "$DST"
