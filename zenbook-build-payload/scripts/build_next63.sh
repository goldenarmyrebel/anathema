#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Fix deliver() dropping sibling A-MSDU subframes as unenc (Mt76Backend.cpp:2494) ==="
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

old_deliv = """\tif (decrypted && !amsduSib) {
\t\tif (!havePn) {
\t\t\tstats.rxDropped++; dropNoPn++;
\t\t\tif ((dropNoPn & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\treturn;
\t\t}
\t\tstruct anx_ccmp_replay *rc = multicast ? &rxGtk[keyId & 3] : &rxPtk;
\t\tIOSimpleLockLock(pnLock);
\t\tint fresh = anx_ccmp_replay_check(rc, qos ? tid : ANX_CCMP_CTR_NONQOS, pn);
\t\tIOSimpleLockUnlock(pnLock);
\t\tif (!fresh) {
\t\t\tstats.rxDropped++; dropReplay++;
\t\t\tif ((dropReplay & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\treturn;
\t\t}
\t} else if (keysSet && !eapol) {"""

new_deliv = """\tif (decrypted) {
\t\tif (!amsduSib) {
\t\t\tif (!havePn) {
\t\t\t\tstats.rxDropped++; dropNoPn++;
\t\t\t\tif ((dropNoPn & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\t\treturn;
\t\t\t}
\t\t\tstruct anx_ccmp_replay *rc = multicast ? &rxGtk[keyId & 3] : &rxPtk;
\t\t\tIOSimpleLockLock(pnLock);
\t\t\tint fresh = anx_ccmp_replay_check(rc, qos ? tid : ANX_CCMP_CTR_NONQOS, pn);
\t\t\tIOSimpleLockUnlock(pnLock);
\t\t\tif (!fresh) {
\t\t\t\tstats.rxDropped++; dropReplay++;
\t\t\t\tif ((dropReplay & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\t\treturn;
\t\t\t}
\t\t}
\t} else if (keysSet && !eapol) {"""

if s.count(old_deliv) == 1:
    s = s.replace(old_deliv, new_deliv, 1)
    print("PATCHED deliver() sibling A-MSDU unenc bug")
elif "if (decrypted) {\n\t\tif (!amsduSib) {" in s:
    print("ALREADY PATCHED deliver()")
else:
    raise AssertionError("deliver() anchor not found")

old_cnt = """\t\t\tuint32_t beforeDrop = dropReplay + dropNoPn;
\t\t\tdeliver(ethOut, ethLen, ethOut[0] & 1, tid, qos, r.decrypted, r.key_id, pnv, r.pn != nullptr, sib);
\t\t\tif (sib || dropReplay + dropNoPn == beforeDrop) {"""
new_cnt = """\t\t\tuint32_t beforeDrop = dropReplay + dropNoPn + dropUnenc;
\t\t\tdeliver(ethOut, ethLen, ethOut[0] & 1, tid, qos, r.decrypted, r.key_id, pnv, r.pn != nullptr, sib);
\t\t\tif (dropReplay + dropNoPn + dropUnenc == beforeDrop) {"""
if s.count(old_cnt) == 1:
    s = s.replace(old_cnt, new_cnt, 1)
    print("PATCHED rxAmsduOk counter")
elif "dropReplay + dropNoPn + dropUnenc == beforeDrop" in s:
    print("ALREADY PATCHED rxAmsduOk counter")
else:
    raise AssertionError("rxAmsduOk anchor not found")

open(p, "w").write(s)
PY

echo "=== 1. Rebuild AnxWiFi80211.kext ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  ANX_INTEL_SRC=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi \
  IWL_FW_DIR=@BUILD_HOME@/m27-26C62-appfix-scratch/work/fw \
  MT76_FW_DIR=@BUILD_HOME@/m27-26C62-appfix-scratch/work/fw/mt76 \
  bash "$REPO/tools/m27/kext/portable/build.sh" @BUILD_HOME@/zen-gmc/wifi-ht/AnxWiFi80211
sha256sum @BUILD_HOME@/zen-gmc/wifi-ht/AnxWiFi80211/AnxWiFi80211.kext/Contents/MacOS/AnxWiFi80211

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

rm -rf "$OUT/ext_mt_wifi_amfi/AnxWiFi80211.kext"
cp -a @BUILD_HOME@/zen-gmc/wifi-ht/AnxWiFi80211/AnxWiFi80211.kext "$OUT/ext_mt_wifi_amfi/"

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

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu4-msalog-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next63-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next62-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next63-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp63rw
mount -o loop "$DST" /tmp/esp63rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp63rw/anathema/xkc.bin
sync
umount /tmp/esp63rw
mount -o loop,ro "$DST" /tmp/esp63rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp63rw/anathema/xkc.bin)"
umount /tmp/esp63rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next63-staged.img
sha256sum @EVIDENCE@/stick-next63-staged.img
