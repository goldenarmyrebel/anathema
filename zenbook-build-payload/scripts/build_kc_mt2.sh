#!/bin/bash
set -euo pipefail
REPO=~/m27-26C62-appfix-scratch/int2
STICK=~/m27-26C62-appfix-scratch/work/stick
KDK273=~/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=~/zen-gmc/kc-fast

# Rebuild /tmp/kcbuild_compact.py (in case /tmp was reset)
python3 - <<'PY'
from pathlib import Path
s = Path.home() / "m27-26C62-appfix-scratch/int2/tools/kcbuild.py"
code = s.read_text(encoding="utf-8")
old = '             xml({"_PrelinkInfoDictionary": infos}) + "\\n</plist>\\n\\0").encode()'
new = '             "\\n".join(l.lstrip("\\t") for l in xml({"_PrelinkInfoDictionary": infos}).split("\\n")) + "\\n</plist>\\n\\0").encode()'
assert code.count(old) == 1
Path("/tmp/kcbuild_compact.py").write_text(code.replace(old, new, 1), encoding="utf-8")
PY

# Create tiny codeless personality kext with ONLY the 05ac:0340 Trackpad Intel MT2 Event Driver personality
KDIR="$OUT/ext_mt_wifi_amfi/AnathemaMT2Personality.kext"
rm -rf "$KDIR" && mkdir -p "$KDIR/Contents"
python3 - <<'PY'
import plistlib
from pathlib import Path

src = Path("@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files/System/Library/Extensions/AppleTopCase.kext/Contents/PlugIns/AppleTopCaseDriverV2.kext/Contents/Info.plist")
pl = plistlib.loads(src.read_bytes())
key = "Trackpad Intel MT2 Event Driver - TopCase - 835_832"
d = dict(pl["IOKitPersonalities"][key])
# Drop large optional lookup tables? Check size first!
out = {
    "CFBundleDevelopmentRegion": "English",
    "CFBundleIdentifier": "net.summyt.anathema.mt2personality",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleName": "AnathemaMT2Personality",
    "CFBundlePackageType": "KEXT",
    "CFBundleShortVersionString": "1.0",
    "CFBundleVersion": "1.0",
    "IOKitPersonalities": {key: d},
    "OSBundleLibraries": {
        "com.apple.driver.AppleMultitouchDriver": "237.1",
        "com.apple.iokit.IOHIDFamily": "1.4",
    },
    "OSBundleRequired": "Root",
}
dst = Path("@BUILD_HOME@/zen-gmc/kc-fast/ext_mt_wifi_amfi/AnathemaMT2Personality.kext/Contents/Info.plist")
raw = plistlib.dumps(out, fmt=plistlib.FMT_XML)
dst.write_bytes(raw)
print(f"Wrote AnathemaMT2Personality.kext Info.plist ({len(raw)} bytes)")
print("  IOClass:", d.get("IOClass"), "CFBundleIdentifier:", d.get("CFBundleIdentifier"))
print("  VID:", d.get("VendorID"), "PIDArr:", d.get("ProductIDArray"), "Usage:", d.get("DeviceUsagePairs"))
PY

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
    --out "$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.raw" \
    $ROOTS $EXTRA $OPT $NET $DMG_IDS > "$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.log" 2>&1

python3 -c "
p='$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.raw'; o='$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.bin'
d=bytearray(open(p,'rb').read())
old=b'\x48\xb8\x6c\x63\x65\x64\xaa\xaa\xaa\xaa'
new=b'\x48\xb8\x6c\x63\x65\x64\x00\x00\x00\x00'
assert d.count(old)==2
open(o,'wb').write(d.replace(old,new))
"
cat "$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.log"
if grep -A50 '^UNRESOLVED' "$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.log" | grep -q "net\.summyt\."; then
    echo "ERROR: unresolved net.summyt symbol!" >&2
    exit 1
fi
sha256sum "$OUT/xkc-fast-mt-wifi-dmg-amfi-mt2.bin"
