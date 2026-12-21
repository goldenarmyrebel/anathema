#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
RAD_SRC=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon
RAD_OUT=@BUILD_HOME@/zen-gmc/stick

echo "=== 0. Add PURE READ-ONLY DP0 MSA1..4 + OTG0_V_TOTAL_CONTROL logging to xkpi_guard.c ==="
cp -a "$RAD_SRC/xkpi_guard.c.before-120hz" "$RAD_SRC/xkpi_guard.c"
cp -a "$RAD_SRC/AnathemaRadeon.cpp.before-120hz2" "$RAD_SRC/AnathemaRadeon.cpp"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s = open(p).read()
anchor = """\tfor (i = 0; i < 4; i++)
\t\tprintf("AnathemaRadeon: display %s: dp%d stream %#x link %#x config %#x M %#x N %#x format %#x\\n", when, i,
\t\t    rd0(DP(i, DP_VID_STREAM_CNTL)), rd0(DP(i, DP_LINK_CNTL)), rd0(DP(i, DP_CONFIG)), rd0(DP(i, DP_VID_M)),
\t\t    rd0(DP(i, DP_VID_N)), rd0(DP(i, DP_PIXEL_FORMAT)));"""
repl = anchor + """
\tprintf("AnathemaRadeon: display %s: dp0 msa1 %#x msa2 %#x msa3 %#x msa4 %#x vbid_misc %#x vid_timing %#x\\n", when,
\t    rd0(DP(0, DP_MSA_TIMING_PARAM1)), rd0(DP(0, DP_MSA_TIMING_PARAM2)),
\t    rd0(DP(0, DP_MSA_TIMING_PARAM3)), rd0(DP(0, DP_MSA_TIMING_PARAM4)),
\t    rd0(DP(0, DP_MSA_VBID_MISC)), rd0(DP(0, DP_VID_TIMING)));"""
assert s.count(anchor) == 1, "log_display dp loop anchor not found"
s = s.replace(anchor, repl, 1)
open(p, "w").write(s)
print("PATCHED xkpi_guard.c (read-only DP0 MSA1..4 logging)")
PY

echo "=== 1. Rebuild AnathemaRadeon.kext (60Hz clean + read-only MSA logging, 12 firmware files) ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  DRMKMOD=@BUILD_HOME@/zen-gmc/drm-kmod \
  FBSD_SYS=@BUILD_HOME@/zen-gmc/fbsd/sys \
  XNU=@BUILD_HOME@/zen-gmc/xnu \
  IOKIT_HEADERS=@BUILD_HOME@/zen-gmc/iopci \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  FIRMWARE=@BUILD_HOME@/m27-26C62-appfix-scratch/amd-fw \
  RADEON_CHIPS=strix \
  REQUIRE_FIRMWARE=1 \
  python3 "$RAD_SRC/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-msalog.log 2>&1
cat @BUILD_HOME@/zen-gmc/stick-msalog.log
sha256sum "$RAD_OUT/AnathemaRadeon.kext/Contents/MacOS/AnathemaRadeon"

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

rm -rf "$OUT/ext_mt_wifi_amfi/AnathemaRadeon.kext"
cp -a "$RAD_OUT/AnathemaRadeon.kext" "$OUT/ext_mt_wifi_amfi/"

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

KC_NAME=xkc-fast-acfix-mtgate-wifiweaksteer-msalog-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next58-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next57-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next58-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp58rw
mount -o loop "$DST" /tmp/esp58rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp58rw/anathema/xkc.bin
sync
umount /tmp/esp58rw
mount -o loop,ro "$DST" /tmp/esp58rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp58rw/anathema/xkc.bin)"
echo "XARGS_IN_ESP: $(cat /tmp/esp58rw/anathema/xargs.txt)"
umount /tmp/esp58rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next58-staged.img
sha256sum @EVIDENCE@/stick-next58-staged.img
