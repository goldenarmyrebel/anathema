#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
REPLAY=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/wpa/ccmp_replay.h
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Upgrade ccmp_replay.h to 64-packet sliding anti-replay window (for A-MPDU / RX Block Ack) ==="
[ -f "$REPLAY.before-win64" ] || cp -a "$REPLAY" "$REPLAY.before-win64"
cp -a "$REPLAY.before-win64" "$REPLAY"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/wpa/ccmp_replay.h"
s = open(p).read()

old_struct = """struct anx_ccmp_replay {
\tuint64_t last[ANX_CCMP_NCTR];
};"""
new_struct = """struct anx_ccmp_replay {
\tuint64_t last[ANX_CCMP_NCTR];
\tuint64_t floor[ANX_CCMP_NCTR];  /* strict minimum allowed PN (0 for PTK, RSC for GTK) */
\tuint64_t mask[ANX_CCMP_NCTR];   /* bit d = 1 if (last - d) has been seen, d in 0..63 */
};"""
assert s.count(old_struct) == 1, "struct anchor not found"
s = s.replace(old_struct, new_struct, 1)

old_reset = """static inline void anx_ccmp_replay_reset(struct anx_ccmp_replay *r, uint64_t start)
{
\tfor (int i = 0; i < ANX_CCMP_NCTR; i++)
\t\tr->last[i] = start;
}"""
new_reset = """static inline void anx_ccmp_replay_reset(struct anx_ccmp_replay *r, uint64_t start)
{
\tfor (int i = 0; i < ANX_CCMP_NCTR; i++) {
\t\tr->last[i] = start;
\t\tr->floor[i] = start;
\t\tr->mask[i] = 0;
\t}
}"""
assert s.count(old_reset) == 1, "reset anchor not found"
s = s.replace(old_reset, new_reset, 1)

old_check = """static inline int anx_ccmp_replay_check(struct anx_ccmp_replay *r, int counter, uint64_t pn)
{
\tif (counter < 0 || counter >= ANX_CCMP_NCTR || pn <= r->last[counter])
\t\treturn 0;
\tr->last[counter] = pn;
\treturn 1;
}"""
new_check = """static inline int anx_ccmp_replay_check(struct anx_ccmp_replay *r, int counter, uint64_t pn)
{
\tif (counter < 0 || counter >= ANX_CCMP_NCTR || pn <= r->floor[counter])
\t\treturn 0;
\tuint64_t last = r->last[counter];
\tif (pn > last) {
\t\tuint64_t diff = pn - last;
\t\tr->mask[counter] = (diff >= 64) ? 1ULL : ((r->mask[counter] << diff) | 1ULL);
\t\tr->last[counter] = pn;
\t\treturn 1;
\t}
\tuint64_t diff = last - pn;
\tif (diff >= 64 || (r->mask[counter] & (1ULL << diff)))
\t\treturn 0;
\tr->mask[counter] |= (1ULL << diff);
\treturn 1;
}"""
assert s.count(old_check) == 1, "check anchor not found"
s = s.replace(old_check, new_check, 1)
open(p, "w").write(s)
print("PATCHED ccmp_replay.h (64-pkt sliding window)")
PY

echo "=== 1. Add per-reason rxdrop diagnostic counters to Mt76Backend.cpp ==="
[ -f "$CPP.before-dropdiag" ] || cp -a "$CPP" "$CPP.before-dropdiag"
cp -a "$CPP.before-dropdiag" "$CPP"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

anchor_hdr = "\tAddbaReq addbaQ[8] = {};"
repl_hdr = """\tAddbaReq addbaQ[8] = {};
\tuint32_t dropAmsdu = 0, dropFrag = 0, dropDupSeq = 0, dropNoPn = 0, dropReplay = 0, dropUnenc = 0;"""
assert s.count(anchor_hdr) == 1, "addbaQ anchor not found"
s = s.replace(anchor_hdr, repl_hdr, 1)

def rep_once(old, new, name):
    global s
    assert s.count(old) == 1, f"{name} not found"
    s = s.replace(old, new, 1)

rep_once(
    "\t\tif (r.amsdu) {\n\t\t\tstats.rxDropped++;                  /* A-MSDU parts: none asked for (no HT), see handleData */\n\t\t\treturn;\n\t\t}",
    "\t\tif (r.amsdu) {\n\t\t\tstats.rxDropped++; dropAmsdu++;\n\t\t\tif ((dropAmsdu & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\t\treturn;\n\t\t}",
    "amsdu",
)
rep_once(
    "\tif ((fc & 0x0400) || (le16(f + 22) & 0x000f) || (qos && (f[24] & 0x80))) {\n\t\tstats.rxDropped++;\n\t\treturn;\n\t}",
    "\tif ((fc & 0x0400) || (le16(f + 22) & 0x000f) || (qos && (f[24] & 0x80))) {\n\t\tstats.rxDropped++; dropFrag++;\n\t\tif ((dropFrag & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\treturn;\n\t}",
    "frag",
)
rep_once(
    "\t\tif ((fc & 0x0800) && lastSeq[tid] == seq) {\n\t\t\tstats.rxDropped++;\n\t\t\treturn;\n\t\t}",
    "\t\tif ((fc & 0x0800) && lastSeq[tid] == seq) {\n\t\t\tstats.rxDropped++; dropDupSeq++;\n\t\t\tif ((dropDupSeq & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\t\treturn;\n\t\t}",
    "dupseq",
)
rep_once(
    "\t\tif (!havePn) {\n\t\t\tstats.rxDropped++;                      /* without its number a replay could not be told */\n\t\t\treturn;\n\t\t}",
    "\t\tif (!havePn) {\n\t\t\tstats.rxDropped++; dropNoPn++;\n\t\t\tif ((dropNoPn & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\t\treturn;\n\t\t}",
    "nopn",
)
rep_once(
    "\t\tif (!fresh) {\n\t\t\tstats.rxDropped++;\n\t\t\treturn;\n\t\t}",
    "\t\tif (!fresh) {\n\t\t\tstats.rxDropped++; dropReplay++;\n\t\t\tif ((dropReplay & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\t\treturn;\n\t\t}",
    "replay",
)
rep_once(
    "\t} else if (keysSet && !eapol) {\n\t\tstats.rxDropped++;                          /* the port is protected */\n\t\treturn;\n\t}",
    "\t} else if (keysSet && !eapol) {\n\t\tstats.rxDropped++; dropUnenc++;\n\t\tif ((dropUnenc & 0xff) == 1) LOG(\"rxdrop: amsdu=%u frag=%u dupseq=%u nopn=%u replay=%u unenc=%u\", dropAmsdu, dropFrag, dropDupSeq, dropNoPn, dropReplay, dropUnenc);\n\t\treturn;\n\t}",
    "unenc",
)
open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp (per-reason rxdrop counters)")
PY

echo "=== 2. Host-test ccmp_replay.h 64-pkt sliding window ==="
cat > /tmp/test_replay64.c <<'C'
#include <assert.h>
#include <stdio.h>
#include "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/wpa/ccmp_replay.h"
int main(void) {
    struct anx_ccmp_replay r;
    anx_ccmp_replay_reset(&r, 0);
    assert(!anx_ccmp_replay_check(&r, 0, 0));   /* PN 0 rejected */
    assert(anx_ccmp_replay_check(&r, 0, 10));   /* jump to 10 */
    assert(anx_ccmp_replay_check(&r, 0, 5));    /* out-of-order inside window accepted */
    assert(!anx_ccmp_replay_check(&r, 0, 5));   /* duplicate rejected */
    assert(!anx_ccmp_replay_check(&r, 0, 10));  /* duplicate last rejected */
    assert(anx_ccmp_replay_check(&r, 0, 100));  /* jump forward >64 */
    assert(!anx_ccmp_replay_check(&r, 0, 36));  /* diff==64 rejected */
    assert(anx_ccmp_replay_check(&r, 0, 37));   /* diff==63 accepted */
    assert(!anx_ccmp_replay_check(&r, 0, 37));  /* duplicate rejected */
    anx_ccmp_replay_reset(&r, 50);
    assert(!anx_ccmp_replay_check(&r, 0, 50));  /* floor respected */
    assert(!anx_ccmp_replay_check(&r, 0, 49));  /* below floor rejected */
    assert(anx_ccmp_replay_check(&r, 0, 55));
    assert(anx_ccmp_replay_check(&r, 0, 51));
    assert(!anx_ccmp_replay_check(&r, 0, 51));
    puts("ccmp_replay64: ok");
    return 0;
}
C
cc -O2 -Wall -Wextra /tmp/test_replay64.c -o /tmp/test_replay64 && /tmp/test_replay64

echo "=== 3. Rebuild AnxWiFi80211.kext ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  ANX_INTEL_SRC=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi \
  IWL_FW_DIR=@BUILD_HOME@/m27-26C62-appfix-scratch/work/fw \
  MT76_FW_DIR=@BUILD_HOME@/m27-26C62-appfix-scratch/work/fw/mt76 \
  bash "$REPO/tools/m27/kext/portable/build.sh" @BUILD_HOME@/zen-gmc/wifi-ht/AnxWiFi80211
sha256sum @BUILD_HOME@/zen-gmc/wifi-ht/AnxWiFi80211/AnxWiFi80211.kext/Contents/MacOS/AnxWiFi80211

echo "=== 4. Repack compact xkc.bin ==="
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

KC_NAME=xkc-fast-acfix-mtgate-wifireplay64-msalog-dmg-amfi-mt2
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

echo "=== 5. Stage stick-next59-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next58-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next59-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp59rw
mount -o loop "$DST" /tmp/esp59rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp59rw/anathema/xkc.bin
sync
umount /tmp/esp59rw
mount -o loop,ro "$DST" /tmp/esp59rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp59rw/anathema/xkc.bin)"
umount /tmp/esp59rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next59-staged.img
sha256sum @EVIDENCE@/stick-next59-staged.img
