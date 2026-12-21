#!/usr/bin/env bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
PM=@BUILD_HOME@/zen-gmc/platform-pm

echo "=== 0. Patch AnathemaBattery AC/_BST + faster poll + transition log ==="
[ -f "$PM/AnathemaPlatform.cpp.before-acfix" ] || cp -a "$PM/AnathemaPlatform.cpp" "$PM/AnathemaPlatform.cpp.before-acfix"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/platform-pm/AnathemaPlatform.cpp"
s = open(p).read()

old_call = """        BatteryState s;
        size_t c = numbers(device, "_BST", n, 4);
        if (!battery_state(n, c, &info, (int)online, &s)) return;
        if (!knowAC) online = !s.discharging;"""
new_call = """        BatteryState s;
        size_t c = numbers(device, "_BST", n, 4);
        if (!knowAC && c >= 1) online = ((n[0] & 1) == 0);
        if (!battery_state(n, c, &info, (int)online, &s)) return;
        if (!knowAC) online = !s.discharging;"""
assert old_call in s, "battery_state call not found"
s = s.replace(old_call, new_call, 1)

old_log = """        if (!logged) {
            logged = true;
            IOLog("AnathemaBattery: %u%%, %u/%u mAh, %s\\n", s.percent, s.current_mah, info.full_mah,
                  online ? "on ac" : "on battery");
        }"""
new_log = """        static uint64_t lastBst = 0xffffffffffffffffull;
        static int lastOnline = -1;
        if (!logged || n[0] != lastBst || (int)online != lastOnline) {
            logged = true;
            lastBst = n[0];
            lastOnline = (int)online;
            IOLog("AnathemaBattery: %u%%, %u/%u mAh, %s (bst=0x%llx chg=%d dis=%d rate=%llu)\\n",
                  s.percent, s.current_mah, info.full_mah,
                  online ? "on ac" : "on battery",
                  (unsigned long long)n[0], (int)s.charging, (int)s.discharging,
                  (unsigned long long)(c >= 2 ? n[1] : 0));
        }"""
assert old_log in s, "logged block not found"
s = s.replace(old_log, new_log, 1)

# Faster poll: 3000 ms instead of 10000 ms so AC plug/unplug shows up promptly
s = s.replace("return run(1000, 10000, 60000);", "return run(1000, 3000, 60000);", 1)
open(p, "w").write(s)
print("PATCHED AnathemaPlatform.cpp")
PY

echo "=== 1. Rebuild AnathemaPlatform.kext ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  bash "$REPO/tools/m27/kext/portable/build.sh" "$PM"

ls -la "$PM/AnathemaPlatform.kext/Contents/MacOS/AnathemaPlatform"
sha256sum "$PM/AnathemaPlatform.kext/Contents/MacOS/AnathemaPlatform"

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

rm -rf "$OUT/ext_mt_wifi_amfi/AnathemaPlatform.kext"
cp -a "$PM/AnathemaPlatform.kext" "$OUT/ext_mt_wifi_amfi/"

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

KC_NAME=xkc-fast-acfix-mtgate-wifi5g-txrxba2-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next51-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next50-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next51-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp51rw
mount -o loop "$DST" /tmp/esp51rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp51rw/anathema/xkc.bin
sync
umount /tmp/esp51rw
mount -o loop,ro "$DST" /tmp/esp51rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp51rw/anathema/xkc.bin)"
umount /tmp/esp51rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next51-staged.img
sha256sum @EVIDENCE@/stick-next51-staged.img
