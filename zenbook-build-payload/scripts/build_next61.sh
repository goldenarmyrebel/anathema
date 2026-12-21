#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Patch Mt76Backend.cpp: decode BOTH Case A (802.11 hdr + A-MSDU subframe) and Case B (raw A-MSDU subframe) when r.amsdu == 1 ==="
cp -a "$CPP.before-amsdu" "$CPP"
python3 - <<'PY'
import re
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

def rep_once(old, new, name):
    global s
    assert s.count(old) == 1, f"{name} not found"
    s = s.replace(old, new, 1)

rep_once(
    "\tuint32_t dropAmsdu = 0, dropFrag = 0, dropDupSeq = 0, dropNoPn = 0, dropReplay = 0, dropUnenc = 0;",
    "\tuint32_t dropAmsdu = 0, dropFrag = 0, dropDupSeq = 0, dropNoPn = 0, dropReplay = 0, dropUnenc = 0;\n\tuint32_t rxAmsduOk = 0, rxAmsduDump = 0;\n\tuint64_t lastAmsduPn = 0;",
    "counters",
)

# Remove old r.amsdu early drop so our decoder handles it right after rate calc
rep_once(
    """\t\tif (r.amsdu) {
\t\t\tstats.rxDropped++; dropAmsdu++;
\t\t\tif ((dropAmsdu & 0xff) == 1) LOG("rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\treturn;
\t\t}""",
    "\t\t/* r.amsdu subframes are decoded below (MT7925 splits them with DAMSDU_EN and RX_HDR_TRANS_EN=0) */",
    "remove early amsdu drop",
)

amsdu_code = """\t\tif (r.amsdu) {
\t\t\tconst uint8_t *ef = p + r.off;
\t\t\tuint32_t en = len - r.off;
\t\t\tif (rxAmsduDump < 3) {
\t\t\t\trxAmsduDump++;
\t\t\t\tconst uint8_t *b = ef;
\t\t\t\tuint32_t bl = en < 40 ? en : 40;
\t\t\t\tLOG("amsdu sample #%u: ht=%u dec=%u wcid=%u ch=%u pn=%u fc=%04x off=%u len=%u d4=%08x",
\t\t\t\t    rxAmsduDump, (unsigned)r.hdr_trans, (unsigned)r.decrypted, (unsigned)r.wcid,
\t\t\t\t    (unsigned)r.channel, r.pn ? 1u : 0u, (unsigned)r.fc, r.off, en, le32(p + 16));
\t\t\t\tif (bl >= 16)
\t\t\t\t\tLOG("amsdu head[0..15]: %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x",
\t\t\t\t\t    b[0],b[1],b[2],b[3],b[4],b[5],b[6],b[7],b[8],b[9],b[10],b[11],b[12],b[13],b[14],b[15]);
\t\t\t\tif (bl >= 40)
\t\t\t\t\tLOG("amsdu head[16..39]: %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x",
\t\t\t\t\t    b[16],b[17],b[18],b[19],b[20],b[21],b[22],b[23],b[24],b[25],b[26],b[27],
\t\t\t\t\t    b[28],b[29],b[30],b[31],b[32],b[33],b[34],b[35],b[36],b[37],b[38],b[39]);
\t\t\t}
\t\t\tif (r.channel > 180 || en < 14 || r.wcid != kApWcid || linkState == kLinkDown)
\t\t\t\treturn;
\t\t\tif (r.have_rssi && r.rssi)
\t\t\t\tcur.r.rssi = stats.rssi = r.rssi;
\t\t\tuint64_t pnv = r.pn ? anx_ccmp_pn_le(r.pn) : 0;
\t\t\tbool qos = (r.fc & 0x00f0) == 0x0080 && (r.fc & 0x000c) == 0x0008;
\t\t\tuint8_t tid = 0;
\t\t\tconst uint8_t *ethOut = nullptr;
\t\t\tuint32_t ethLen = 0;
\t\t\tbool valid = false;

\t\t\tif (r.hdr_trans) {
\t\t\t\tethOut = ef;
\t\t\t\tethLen = en;
\t\t\t\tvalid = true;
\t\t\t} else {
\t\t\t\t/* Try Case B: raw split A-MSDU subframe [DA(6)][SA(6)][len(2)][AA AA 03 00 00 00][etype(2)][payload] */
\t\t\t\t/* Try Case A: 802.11 hdr + split A-MSDU subframe */
\t\t\t\tuint32_t subOff = 0;
\t\t\t\tbool foundSub = false;
\t\t\t\tif (en >= 22 && ef[14] == 0xaa && ef[15] == 0xaa && ef[16] == 0x03) {
\t\t\t\t\tsubOff = 0;
\t\t\t\t\tfoundSub = true;
\t\t\t\t} else if (en >= 24 && (ef[0] & 0x0c) == 0x08) {
\t\t\t\t\tuint16_t fc = le16(ef);
\t\t\t\t\tbool q = (ef[0] & 0x80) != 0;
\t\t\t\t\tuint32_t hl = q ? ((fc & 0x8000) ? 30 : 26) : 24;
\t\t\t\t\tif (q && en > 24) { qos = true; tid = ef[24] & 0x0f; }
\t\t\t\t\tif ((fc & 0x0300) == 0x0200 && !memcmp(ef + 10, cur.r.bssid, 6) &&
\t\t\t\t\t    en >= hl + 22 && ef[hl + 14] == 0xaa && ef[hl + 15] == 0xaa && ef[hl + 16] == 0x03) {
\t\t\t\t\t\tsubOff = hl;
\t\t\t\t\t\tfoundSub = true;
\t\t\t\t\t}
\t\t\t\t}
\t\t\t\tif (foundSub) {
\t\t\t\t\tconst uint8_t *sf = ef + subOff;
\t\t\t\t\tuint32_t rem = en - subOff;
\t\t\t\t\tuint32_t msduLen = ((uint32_t)sf[12] << 8) | sf[13];
\t\t\t\t\tif (msduLen >= 8 && msduLen <= rem - 14) {
\t\t\t\t\t\tuint32_t payload = msduLen - 8;
\t\t\t\t\t\tif (14 + payload <= sizeof rxEth) {
\t\t\t\t\t\t\tmemcpy(rxEth, sf, 12);
\t\t\t\t\t\t\tmemcpy(rxEth + 12, sf + 20, 2);
\t\t\t\t\t\t\tmemcpy(rxEth + 14, sf + 22, payload);
\t\t\t\t\t\t\tethOut = rxEth;
\t\t\t\t\t\t\tethLen = 14 + payload;
\t\t\t\t\t\t\tvalid = true;
\t\t\t\t\t\t}
\t\t\t\t\t}
\t\t\t\t}
\t\t\t}
\t\t\tif (!valid) {
\t\t\t\tstats.rxDropped++; dropAmsdu++;
\t\t\t\tif ((dropAmsdu & 0xff) == 1)
\t\t\t\t\tLOG("rxdrop: amsdu=%u(ok=%u) frag=%u dupseq=%u nopn=%u replay=%u unenc=%u",
\t\t\t\t\t    dropAmsdu, rxAmsduOk, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);
\t\t\t\treturn;
\t\t\t}
\t\t\tbool sib = (r.pn && pnv == lastAmsduPn) || (!r.pn && r.decrypted && lastAmsduPn != 0);
\t\t\tuint32_t beforeDrop = dropReplay + dropNoPn;
\t\t\tdeliver(ethOut, ethLen, ethOut[0] & 1, tid, qos, r.decrypted, r.key_id, pnv, r.pn != nullptr, sib);
\t\t\tif (sib || dropReplay + dropNoPn == beforeDrop) {
\t\t\t\tif (!sib && r.pn) lastAmsduPn = pnv;
\t\t\t\trxAmsduOk++;
\t\t\t\tif ((rxAmsduOk & 0x3ff) == 1)
\t\t\t\t\tLOG("amsdu ok=%u drop=%u (replay=%u nopn=%u dupseq=%u)", rxAmsduOk, dropAmsdu, dropReplay, dropNoPn, dropDupSeq);
\t\t\t}
\t\t\treturn;
\t\t}
\t\trxFrame(p + r.off, len - r.off, r.channel, r.have_rssi ? r.rssi : 0, r.pn, r.fc, r.decrypted, r.key_id,
\t\t    r.hdr_trans, r.wcid);"""

rep_once(
    "\t\trxFrame(p + r.off, len - r.off, r.channel, r.have_rssi ? r.rssi : 0, r.pn, r.fc, r.decrypted, r.key_id,\n\t\t    r.hdr_trans, r.wcid);",
    amsdu_code,
    "handleFrame amsdu decoder",
)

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
    "deliver replay bypass",
)
open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp (Case A + B split A-MSDU decoder + sample hex dump)")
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

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu2-msalog-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next61-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next60-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next61-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp61rw
mount -o loop "$DST" /tmp/esp61rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp61rw/anathema/xkc.bin
sync
umount /tmp/esp61rw
mount -o loop,ro "$DST" /tmp/esp61rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp61rw/anathema/xkc.bin)"
umount /tmp/esp61rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next61-staged.img
sha256sum @EVIDENCE@/stick-next61-staged.img
