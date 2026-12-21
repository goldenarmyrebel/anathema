#!/bin/bash
set -euo pipefail
REPO=~/m27-26C62-appfix-scratch/int2
STICK=~/m27-26C62-appfix-scratch/work/stick
KDK273=~/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=~/zen-gmc/kc-fast

# Check AnathemaAMFI.kext exists
ls -la "$STICK/AnathemaAMFI_src/AnathemaAMFI.kext/Contents/MacOS/AnathemaAMFI"

# Copy into ext_mt_wifi_amfi (keep ext_mt_wifi untouched)
rm -rf "$OUT/ext_mt_wifi_amfi" && cp -a "$OUT/ext_mt_wifi/." "$OUT/ext_mt_wifi_amfi/"
cp -a "$STICK/AnathemaAMFI_src/AnathemaAMFI.kext" "$OUT/ext_mt_wifi_amfi/"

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

# Build with temporary plist reserve check bypassed only in our copy? No, check first!
python3 - <<'PY'
from pathlib import Path
s = Path.home() / "m27-26C62-appfix-scratch/int2/tools/kcbuild.py"
t = Path("/tmp/kcbuild_compact.py")
code = s.read_text(encoding="utf-8")
old = '             xml({"_PrelinkInfoDictionary": infos}) + "\\n</plist>\\n\\0").encode()'
new = '             "\\n".join(l.lstrip("\\t") for l in xml({"_PrelinkInfoDictionary": infos}).split("\\n")) + "\\n</plist>\\n\\0").encode()'
assert code.count(old) == 1, f"anchor count={code.count(old)}"
t.write_text(code.replace(old, new, 1), encoding="utf-8")
print("Wrote /tmp/kcbuild_compact.py (native tab-stripped XML)")
PY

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
    --out "$OUT/xkc-fast-mt-wifi-dmg-amfi.raw" \
    $ROOTS $EXTRA $OPT $NET $DMG_IDS > "$OUT/xkc-fast-mt-wifi-dmg-amfi.log" 2>&1

python3 -c "
p='$OUT/xkc-fast-mt-wifi-dmg-amfi.raw'; o='$OUT/xkc-fast-mt-wifi-dmg-amfi.bin'
d=bytearray(open(p,'rb').read())
old=b'\x48\xb8\x6c\x63\x65\x64\xaa\xaa\xaa\xaa'
new=b'\x48\xb8\x6c\x63\x65\x64\x00\x00\x00\x00'
assert d.count(old)==2
open(o,'wb').write(d.replace(old,new))
"
cat "$OUT/xkc-fast-mt-wifi-dmg-amfi.log"
if grep -A50 '^UNRESOLVED' "$OUT/xkc-fast-mt-wifi-dmg-amfi.log" | grep -q "net\.summyt\."; then
    echo "ERROR: unresolved net.summyt symbol!" >&2
    exit 1
fi
grep -iE 'amfi|diskimage|hdix' "$OUT/xkc-fast-mt-wifi-dmg-amfi.raw.map"
sha256sum "$OUT/xkc-fast-mt-wifi-dmg-amfi.bin"
