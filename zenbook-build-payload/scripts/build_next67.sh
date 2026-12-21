#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
RADEON=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon

echo "=== 0. Set OTG_V_TOTAL_MAX = 0x71f in try_drr_120hz() (locks DRR window to [0x71f, 0x71f] = 120 Hz) ==="
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s = open(p).read()
old = "\twr0(OTG(0, OTG_V_TOTAL_MAX), 0xe3f);"
new = "\twr0(OTG(0, OTG_V_TOTAL_MAX), 0x71f);"
if old in s:
    s = s.replace(old, new, 1)
    open(p, "w").write(s)
    print("PATCHED xkpi_guard.c: OTG_V_TOTAL_MAX 0xe3f -> 0x71f")
elif new in s:
    print("ALREADY PATCHED xkpi_guard.c: OTG_V_TOTAL_MAX = 0x71f")
else:
    raise AssertionError("OTG_V_TOTAL_MAX anchor not found")
PY

echo "=== 1. Rebuild AnathemaRadeon.kext (12 Strix Point FW blobs) ==="
RAD_OUT=@BUILD_HOME@/zen-gmc/stick-drr3
rm -rf "$RAD_OUT"
mkdir -p "$RAD_OUT"
PATH=/usr/lib/llvm-22/bin:$PATH \
  DRMKMOD=@BUILD_HOME@/zen-gmc/drm-kmod \
  FBSD_SYS=@BUILD_HOME@/zen-gmc/fbsd/sys \
  XNU=@BUILD_HOME@/zen-gmc/xnu \
  IOKIT_HEADERS=@BUILD_HOME@/zen-gmc/iopci \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  FIRMWARE=@BUILD_HOME@/m27-26C62-appfix-scratch/amd-fw \
  RADEON_CHIPS=strix \
  REQUIRE_FIRMWARE=1 \
  python3 "$RADEON/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-drr3.log 2>&1
tail -n 20 @BUILD_HOME@/zen-gmc/stick-drr3.log
sha256sum "$RAD_OUT/AnathemaRadeon.kext/Contents/MacOS/AnathemaRadeon"

echo "=== 2. Repack compact xkc.bin ==="
python3 - <<'PY'
from pathlib import Path
s = Path("@BUILD_HOME@/m27-26C62-appfix-scratch/int2/tools/kcbuild.py")
code = s.read_text(encoding="utf-8")
old = '             xml({"_PrelinkInfoDictionary": infos}) + "\\n</plist>\\n\\0").encode()'
new = '             "\\n".join(l.lstrip("\\t") for l in xml({"_PrelinkInfoDictionary": infos}).split("\\n")) + "\\n</plist>\\n\\0").encode()'
assert code.count(old) == 1
Path("/tmp/kcbuild_compact.py").write_text(code.replace(old, new, 1), encoding="utf-8")
PY

rm -rf "$OUT/ext_mt_wifi_amfi/AnathemaRadeon.kext"
cp -a "$RAD_OUT/AnathemaRadeon.kext" "$OUT/ext_mt_wifi_amfi/"

DMG_IDS="com.apple.driver.AppleDiskImages2 com.apple.driver.DiskImages"
OVR=()
for k in "$STICK/ext_ovr"/*.kext; do
    id=$(python3 -c "import plistlib,sys; print(plistlib.load(open(sys.argv[1],'rb'))['CFBundleIdentifier'])" "$k/Contents/Info.plist")
    OVR+=(--override "$id=$k")
done
ROOTS=$(grep -v '^#' "$REPO/tools/kc-roots.txt")
EXTRA="com.apple.iokit.IOSurface com.apple.iokit.IOAcceleratorFamily2 com.apple.AppleGPUWrangler com.apple.AppleGraphicsDeviceControl net.summyt.anathema.accel"
OPT=$(python3 -c "
import glob, plistlib, os
ids = []
for k in sorted(glob.glob('$OUT/ext_mt_wifi_amfi/*.kext')):
    ip = os.path.join(k, 'Contents', 'Info.plist')
    if os.path.isfile(ip):
        bid = plistlib.load(open(ip, 'rb')).get('CFBundleIdentifier')
        if bid and bid != 'net.summyt.anathema.accel':
            ids.append(bid)
print(' '.join(ids))
")
NET="com.apple.iokit.IONetworkingFamily com.apple.driver.usb.cdc.ecm com.apple.driver.AppleVirtIO com.apple.iokit.IOAudioFamily com.apple.iokit.IO80211Family com.apple.driver.AppleEthernetRL com.apple.driver.AppleInputDeviceSupport com.apple.driver.AppleMultitouchDriver com.apple.driver.AppleSkywalkAVB com.apple.driver.AppleTopCaseHIDEventDriver com.apple.driver.IOSlaveProcessor com.apple.driver.usb.ethernet.asix com.apple.iokit.IOBluetoothFamily com.apple.iokit.IOTimeSyncFamily"

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu4-drr120v3-dmg-amfi-mt2
python3 /tmp/kcbuild_compact.py \
    --kernel "$STICK/xkernel" \
    --ext "$OUT/ext_mt_wifi_amfi" --ext "$KDK273/System/Library/Extensions" \
    "${OVR[@]}" \
    --strip com.apple.security.AppleImage4:AppleSecurityExtension \
    --strip com.apple.kext.CoreTrust:AppleSecurityExtension \
    --drop-lib com.apple.driver.AppleEFINVRAM \
    --drop-lib com.apple.driver.AppleBusPowerController \
    --drop-personality com.apple.iokit.IOUSBHostFamily:AppleUSBHostResourcesTypeC \
    --drop-personality com.apple.iokit.IOUSBHostFamily:AppleUSBHostResourcesTypeCBPC \
    --drop-personality com.apple.driver.AppleBusPowerController:AppleBusPowerController \
    --codeless com.apple.driver.AppleMobileFileIntegrity \
    --undefer com.apple.driver.usb.IOUSBHostHIDDevice \
    --undefer com.apple.driver.usb.IOUSBHostHIDDeviceSafeBoot \
    --undefer com.apple.iokit.IOHIDEventDriver \
    --undefer com.apple.iokit.IOHIDEventDriverSafeBoot \
    --undefer com.apple.driver.usb.cdc \
    --undefer com.apple.driver.usb.cdc.ecm \
    --base 0xffffff8002000000 \
    --out "$OUT/$KC_NAME.raw" \
    $ROOTS $EXTRA $OPT $NET $DMG_IDS > "$OUT/$KC_NAME.log" 2>&1

python3 -c "
p='$OUT/$KC_NAME.raw'; o='$OUT/$KC_NAME.bin'
d=bytearray(open(p,'rb').read())
old=b'\x48\xb8\x6c\x63\x65\x64\xaa\xaa\xaa\xaa'
new=b'\x48\xb8\x6c\x63\x65\x64\x00\x00\x00\x00'
assert d.count(old)==2
open(o,'wb').write(d.replace(old,new))
"
cat "$OUT/$KC_NAME.log"
if grep -A50 '^UNRESOLVED' "$OUT/$KC_NAME.log" | grep -q "net\.summyt\."; then
    echo "ERROR: unresolved net.summyt symbol!" >&2
    exit 1
fi
sha256sum "$OUT/$KC_NAME.bin"

echo "=== 3. Stage stick-next67-staged.img (DRR locked 0x71f..0x71f + radeon=vcn + full-speed Wi-Fi) ==="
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
