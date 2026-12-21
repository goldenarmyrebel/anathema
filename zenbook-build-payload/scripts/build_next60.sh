#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Patch Mt76Backend.cpp: deliver MT7925 hardware-split A-MSDU Ethernet frames (r.amsdu && r.hdr_trans) ==="
[ -f "$CPP.before-amsdu" ] || cp -a "$CPP" "$CPP.before-amsdu"
cp -a "$CPP.before-amsdu" "$CPP"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

def rep_once(old, new, name):
    global s
    assert s.count(old) == 1, f"{name} not found"
    s = s.replace(old, new, 1)

# 1. Track last accepted A-MSDU PN and allow hardware-split A-MSDU subframes with hdr_trans == 1
rep_once(
    "\tuint32_t dropAmsdu = 0, dropFrag = 0, dropDupSeq = 0, dropNoPn = 0, dropReplay = 0, dropUnenc = 0;",
    "\tuint32_t dropAmsdu = 0, dropFrag = 0, dropDupSeq = 0, dropNoPn = 0, dropReplay = 0, dropUnenc = 0;\n\tuint32_t rxAmsduOk = 0;\n\tuint64_t lastAmsduPn = 0;",
    "counters",
)

# 2. Only drop r.amsdu when chip did NOT already header-translate it into a plain Ethernet subframe
rep_once(
    """\t\tif (r.amsdu) {
\t\t\tstats.rxDropped++; dropAmsdu++;
\t\t\tif ((dropAmsdu & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\treturn;
\t\t}""",
    """\t\tif (r.amsdu && !r.hdr_trans) {
\t\t\tstats.rxDropped++; dropAmsdu++;
\t\t\tif ((dropAmsdu & 0xff) == 1) LOG("rxdrop: amsdu=%u(ok=%u) frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, rxAmsduOk, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\treturn;
\t\t}""",
    "handleFrame amsdu gate",
)

# 3. Handle r.amsdu && r.hdr_trans directly in handleFrame(): skip redundant replay drop on sibling subframes sharing the same PN
rep_once(
    "\t\trxFrame(p + r.off, len - r.off, r.channel, r.have_rssi ? r.rssi : 0, r.pn, r.fc, r.decrypted, r.key_id,\n\t\t    r.hdr_trans, r.wcid);",
    """\t\tif (r.amsdu && r.hdr_trans) {
\t\t\tconst uint8_t *ef = p + r.off;
\t\t\tuint32_t en = len - r.off;
\t\t\tif (r.channel <= 180 && en >= 14 && r.wcid == kApWcid && linkState != kLinkDown) {
\t\t\t\tif (r.have_rssi && r.rssi)
\t\t\t\t\tcur.r.rssi = stats.rssi = r.rssi;
\t\t\t\tuint64_t pnv = r.pn ? anx_ccmp_pn_le(r.pn) : 0;
\t\t\t\tbool qos = (r.fc & 0x00f0) == 0x0080 && (r.fc & 0x000c) == 0x0008;
\t\t\t\tbool sib = (r.pn && pnv == lastAmsduPn) || (!r.pn && r.decrypted && lastAmsduPn != 0);
\t\t\t\tuint32_t beforeDrop = dropReplay + dropNoPn;
\t\t\t\tif (sib) {
\t\t\t\t\t/* Sibling subframe of an already replay-verified split A-MSDU */
\t\t\t\t\tdeliver(ef, en, ef[0] & 1, 0, qos, false, r.key_id, pnv, false);
\t\t\t\t\trxAmsduOk++;
\t\t\t\t} else {
\t\t\t\t\tdeliver(ef, en, ef[0] & 1, 0, qos, r.decrypted, r.key_id, pnv, r.pn != nullptr);
\t\t\t\t\tif (dropReplay + dropNoPn == beforeDrop) {
\t\t\t\t\t\tif (r.pn) lastAmsduPn = pnv;
\t\t\t\t\t\trxAmsduOk++;
\t\t\t\t\t}
\t\t\t\t}
\t\t\t\tif ((rxAmsduOk & 0x3ff) == 1)
\t\t\t\t\tLOG("amsdu ok=%u drop=%u (replay=%u nopn=%u dupseq=%u)", rxAmsduOk, dropAmsdu, dropReplay, dropNoPn, dropDupSeq);
\t\t\t}
\t\t\treturn;
\t\t}
\t\trxFrame(p + r.off, len - r.off, r.channel, r.have_rssi ? r.rssi : 0, r.pn, r.fc, r.decrypted, r.key_id,
\t\t    r.hdr_trans, r.wcid);""",
    "handleFrame amsdu deliver",
)

# Wait: in the sib branch above, deliver(..., decrypted=false) would trip `else if (keysSet && !eapol)`!
# Fix: pass a clean bypass? Even simpler: check in handleFrame BEFORE calling deliver(), or check `if (keysSet && !eapol)`!
# Let's check exact deliver() line and add a default `bool amsduSib = false` parameter.
old_sig_decl = "void deliver(const uint8_t *eth, uint32_t len, bool multicast, uint8_t tid, bool qos, bool decrypted,\n\t    int keyId, uint64_t pn, bool havePn);"
new_sig_decl = "void deliver(const uint8_t *eth, uint32_t len, bool multicast, uint8_t tid, bool qos, bool decrypted,\n\t    int keyId, uint64_t pn, bool havePn, bool amsduSib = false);"
if old_sig_decl in s:
    s = s.replace(old_sig_decl, new_sig_decl, 1)
else:
    # check single-line
    import re
    s, n = re.subn(r'void deliver\(([^)]*bool havePn)\);', r'void deliver(\1, bool amsduSib = false);', s, count=1)
    assert n == 1, "deliver decl not found"

rep_once(
    "void Mt76Backend::deliver(const uint8_t *eth, uint32_t len, bool multicast, uint8_t tid, bool qos, bool decrypted,\n    int keyId, uint64_t pn, bool havePn)",
    "void Mt76Backend::deliver(const uint8_t *eth, uint32_t len, bool multicast, uint8_t tid, bool qos, bool decrypted,\n    int keyId, uint64_t pn, bool havePn, bool amsduSib)",
    "deliver def",
)
rep_once(
    "\tif (decrypted) {",
    "\tif (decrypted && !amsduSib) {",
    "deliver replay skip for verified sib",
)
rep_once(
    "\t\t\t\t\tdeliver(ef, en, ef[0] & 1, 0, qos, false, r.key_id, pnv, false);",
    "\t\t\t\t\tdeliver(ef, en, ef[0] & 1, 0, qos, r.decrypted, r.key_id, pnv, r.pn != nullptr, true);",
    "sib call",
)

open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp (MT7925 hardware-split A-MSDU delivery)")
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

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu-msalog-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next60-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next59-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next60-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp60rw
mount -o loop "$DST" /tmp/esp60rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp60rw/anathema/xkc.bin
sync
umount /tmp/esp60rw
mount -o loop,ro "$DST" /tmp/esp60rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp60rw/anathema/xkc.bin)"
umount /tmp/esp60rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next60-staged.img
sha256sum @EVIDENCE@/stick-next60-staged.img
