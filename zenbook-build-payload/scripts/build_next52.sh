#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Patch 5 GHz band steer into findBss() ==="
[ -f "$CPP.before-5gsteer" ] || cp -a "$CPP" "$CPP.before-5gsteer"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()
old = """\t\tif (!best || score > bscore)
\t\t\tbest = &b;
\t}
\treturn best;"""
new = """\t\tif (!best || score > bscore)
\t\t\tbest = &b;
\t}
\tif (best && best->r.channel <= 14 && memcmp(p.bssid, zero, 6)) {
\t\tconst Bss *best5 = nullptr;
\t\tfor (const auto &b : bss) {
\t\t\tif (!b.valid || b.r.ssidLen != p.ssidLen || memcmp(b.r.ssid, p.ssid, p.ssidLen))
\t\t\t\tcontinue;
\t\t\tif (nowMs() - b.seenAt > kBssMaxAgeMs || b.moving)
\t\t\t\tcontinue;
\t\t\tif (b.r.channel > 14 && b.r.rssi >= -78 && b.r.security == best->r.security &&
\t\t\t    (!best5 || b.r.rssi > best5->r.rssi))
\t\t\t\tbest5 = &b;
\t\t}
\t\tif (best5) {
\t\t\tLOG("5 GHz steer: %02x:%02x:%02x:%02x:%02x:%02x ch %u (%d dBm) -> %02x:%02x:%02x:%02x:%02x:%02x ch %u (%d dBm)",
\t\t\t    best->r.bssid[0], best->r.bssid[1], best->r.bssid[2], best->r.bssid[3], best->r.bssid[4], best->r.bssid[5],
\t\t\t    best->r.channel, best->r.rssi,
\t\t\t    best5->r.bssid[0], best5->r.bssid[1], best5->r.bssid[2], best5->r.bssid[3], best5->r.bssid[4], best5->r.bssid[5],
\t\t\t    best5->r.channel, best5->r.rssi);
\t\t\tbest = best5;
\t\t}
\t}
\treturn best;"""
assert old in s, "findBss anchor not found"
if "5 GHz steer:" not in s:
    s = s.replace(old, new, 1)
    open(p, "w").write(s)
    print("PATCHED findBss() with 5 GHz steer")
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

KC_NAME=xkc-fast-acfix-mtgate-wifi5gsteer-txrxba2-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next52-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next51-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next52-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp52rw
mount -o loop "$DST" /tmp/esp52rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp52rw/anathema/xkc.bin
sync
umount /tmp/esp52rw
mount -o loop,ro "$DST" /tmp/esp52rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp52rw/anathema/xkc.bin)"
umount /tmp/esp52rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next52-staged.img
sha256sum @EVIDENCE@/stick-next52-staged.img
