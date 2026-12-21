#!/usr/bin/env bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
I2C=@BUILD_HOME@/zen-gmc/i2chid-mt

echo "=== 0. Patch mtEnabled gate in AnathemaI2CHID.cpp ==="
[ -f "$I2C/AnathemaI2CHID.cpp.before-mtgate" ] || cp -a "$I2C/AnathemaI2CHID.cpp" "$I2C/AnathemaI2CHID.cpp.before-mtgate"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/i2chid-mt/AnathemaI2CHID.cpp"
s = open(p).read()

if "mtEnabled = false;" not in s:
    old_f = "    volatile uint8_t asked = 0;         // what feature report 1 was last asked about\n"
    new_f = old_f + "    volatile bool mtEnabled = false;    // set when host enables multitouch mode (feature report 2)\n"
    assert old_f in s, "field anchor not found"
    s = s.replace(old_f, new_f, 1)

old_sr = "        if (id == 1 && n >= 2) asked = b[1];            // what the next read of report 1 is the answer to\n"
new_sr = old_sr + "        if (id == 2 && type == kIOHIDReportTypeFeature && n >= 2 && b[1] != 0)\n            mtEnabled = true;                           // wait until host enables multitouch mode\n"
assert old_sr in s, "setReport anchor not found"
if "mtEnabled = true;" not in s:
    s = s.replace(old_sr, new_sr, 1)

old_em = "    void emit(const ZenTrackpad::Reports &r) {\n"
new_em = old_em + "        if (!mtEnabled) return;\n"
assert old_em in s, "emit anchor not found"
if "if (!mtEnabled) return;" not in s:
    s = s.replace(old_em, new_em, 1)

open(p, "w").write(s)
print("PATCHED AnathemaI2CHID.cpp (mtEnabled gate)")
PY

echo "=== 1. Rebuild AnathemaI2CHID.kext (WITH M27_AMP_FW_DIR!) ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  M27_AMP_FW_DIR=@BUILD_HOME@/m27-26C62-appfix-scratch/ampfw-v9 \
  bash "$REPO/tools/m27/kext/portable/build.sh" "$I2C"

ls -la "$I2C/AnathemaI2CHID.kext/Contents/MacOS/AnathemaI2CHID"
sha256sum "$I2C/AnathemaI2CHID.kext/Contents/MacOS/AnathemaI2CHID"

echo "=== 2. Repack compact xkc.bin ==="
rm -rf "$OUT/ext_mt_wifi_amfi/AnathemaI2CHID.kext"
cp -a "$I2C/AnathemaI2CHID.kext" "$OUT/ext_mt_wifi_amfi/"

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

KC_NAME=xkc-fast-mtgate-wifi5g-txrxba-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next49-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next48-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next49-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp49rw
mount -o loop "$DST" /tmp/esp49rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp49rw/anathema/xkc.bin
sync
umount /tmp/esp49rw
mount -o loop,ro "$DST" /tmp/esp49rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp49rw/anathema/xkc.bin)"
umount /tmp/esp49rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next49-staged.img
sha256sum @EVIDENCE@/stick-next49-staged.img
