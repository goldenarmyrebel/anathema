#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
CPP=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp

echo "=== 0. Fix Wi-Fi stability: clear addbaQ, tighten 5 GHz steer (-65 dBm), skip redundant rejoin ==="
[ -f "$CPP.before-stab" ] || cp -a "$CPP" "$CPP.before-stab"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

# 1. Tighten 5 GHz steer threshold: -78 -> -65 dBm (avoid steering to weak 5 GHz APs)
old_thr = "b.r.channel > 14 && b.r.rssi >= -78 && b.r.security == best->r.security"
new_thr = "b.r.channel > 14 && b.r.rssi >= -65 && b.r.security == best->r.security"
assert old_thr in s, "5G steer threshold not found"
s = s.replace(old_thr, new_thr, 1)

# 2. Skip redundant tear-down/rejoin if already linked to the same BSSID & SSID with same security
old_join = """\tif (linkState != kLinkDown)
\t\tdoDisconnect(3 /* leaving */, true);
\tif (p.security != kWiFiSecOpen && p.security != kWiFiSecWPA2PSK)
\t\treturn kWiFiErrUnsupported;
\tconst Bss *b = findBss(p);"""
new_join = """\tif (p.security != kWiFiSecOpen && p.security != kWiFiSecWPA2PSK)
\t\treturn kWiFiErrUnsupported;
\tconst Bss *b = findBss(p);
\tif (b && linkState == kLinkUp && !memcmp(cur.r.bssid, b->r.bssid, 6) &&
\t    cur.r.ssidLen == b->r.ssidLen && !memcmp(cur.r.ssid, b->r.ssid, b->r.ssidLen) &&
\t    cur.r.security == p.security) {
\t\tLOG("already linked to %02x:%02x:%02x:%02x:%02x:%02x ch %u, keeping link up",
\t\t    b->r.bssid[0], b->r.bssid[1], b->r.bssid[2], b->r.bssid[3], b->r.bssid[4], b->r.bssid[5], b->r.channel);
\t\treturn 0;
\t}
\tif (linkState != kLinkDown)
\t\tdoDisconnect(3 /* leaving */, true);"""
assert old_join in s, "doJoin anchor not found"
s = s.replace(old_join, new_join, 1)

# 3. Clear stale addbaQ entries whenever we start a disconnect
old_disc = "void Mt76Backend::doDisconnect(uint16_t reason, bool send)\n{"
new_disc = "void Mt76Backend::doDisconnect(uint16_t reason, bool send)\n{\n\tIOLockLock(evLock);\n\taddbaHead = addbaTail = 0;\n\tevents &= ~EV_ADDBA;\n\tIOLockUnlock(evLock);"
if old_disc in s and "addbaHead = addbaTail = 0;" not in s:
    s = s.replace(old_disc, new_disc, 1)
    print("Cleared addbaQ in doDisconnect")

open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp (stability fixes)")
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

KC_NAME=xkc-fast-acfix-mtgate-wifi5gstab-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next53-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next52-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next53-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp53rw
mount -o loop "$DST" /tmp/esp53rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp53rw/anathema/xkc.bin
sync
umount /tmp/esp53rw
mount -o loop,ro "$DST" /tmp/esp53rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp53rw/anathema/xkc.bin)"
umount /tmp/esp53rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next53-staged.img
sha256sum @EVIDENCE@/stick-next53-staged.img
