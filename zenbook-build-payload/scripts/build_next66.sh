#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
RADEON=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon

echo "=== 0. Fix aux0_xfer() in xkpi_guard.c to match exact dce_aux.c + dcn_3_5_0_sh_mask.h ==="
python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s = open(p).read()
start = s.index("static int\naux0_xfer(")
end = s.index("/* Safe DRR/VRR")
new_fn = """static int
aux0_xfer(uint8_t cmd, uint32_t addr, uint8_t *val, int is_write)
{
\tuint32_t arb, st = 0, ic, ctl, dw, rep;
\tint i;

\tarb = rd0(regDP_AUX0_AUX_ARB_CONTROL);
\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb | DP_AUX0_AUX_ARB_CONTROL__AUX_SW_USE_AUX_REG_REQ_MASK);
\t/* Acknowledge any stale done bit and wait until AUX_SW_DONE == 0 */
\tic = rd0(regDP_AUX0_AUX_INTERRUPT_CONTROL);
\twr0(regDP_AUX0_AUX_INTERRUPT_CONTROL, ic | DP_AUX0_AUX_INTERRUPT_CONTROL__AUX_SW_DONE_ACK_MASK);
\tfor (i = 0; i < 200; i++) {
\t\tif (!(rd0(regDP_AUX0_AUX_SW_STATUS) & DP_AUX0_AUX_SW_STATUS__AUX_SW_DONE_MASK))
\t\t\tbreak;
\t\tudelay(10);
\t}
\t/* Set AUX_SW_WR_BYTES (4 for read, 5 for write) */
\tctl = (is_write ? 5u : 4u) << DP_AUX0_AUX_SW_CONTROL__AUX_SW_WR_BYTES__SHIFT;
\twr0(regDP_AUX0_AUX_SW_CONTROL, ctl);
\t/* Write header bytes matching dce_aux.c:243-275: RW=0, INDEX=0, AUTOINCREMENT_DISABLE=1 first then 0 */
\tdw = DP_AUX0_AUX_SW_DATA__AUX_SW_AUTOINCREMENT_DISABLE_MASK |
\t    ((((uint32_t)cmd << 4) | ((addr >> 16) & 0xfu)) << DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT);
\twr0(regDP_AUX0_AUX_SW_DATA, dw);
\twr0(regDP_AUX0_AUX_SW_DATA, ((addr >> 8) & 0xffu) << DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT);
\twr0(regDP_AUX0_AUX_SW_DATA, (addr & 0xffu) << DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT);
\twr0(regDP_AUX0_AUX_SW_DATA, 0); /* len - 1 = 0 (1 byte) */
\tif (is_write)
\t\twr0(regDP_AUX0_AUX_SW_DATA, ((uint32_t)*val) << DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT);
\t/* Start transaction */
\twr0(regDP_AUX0_AUX_SW_CONTROL, ctl | DP_AUX0_AUX_SW_CONTROL__AUX_SW_GO_MASK);
\tfor (i = 0; i < 2000; i++) {
\t\tst = rd0(regDP_AUX0_AUX_SW_STATUS);
\t\tif (st & DP_AUX0_AUX_SW_STATUS__AUX_SW_DONE_MASK)
\t\t\tbreak;
\t\tudelay(10);
\t}
\tif (!(st & DP_AUX0_AUX_SW_STATUS__AUX_SW_DONE_MASK)) {
\t\tprintf("AnathemaRadeon: drr120: aux0 timeout cmd=%#x addr=%#x st=%#x\\n", cmd, addr, st);
\t\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb);
\t\treturn -1;
\t}
\tif (!is_write) {
\t\t/* dce_aux.c:307-332: INDEX=0, AUTOINCREMENT_DISABLE=1, RW=1 */
\t\twr0(regDP_AUX0_AUX_SW_DATA,
\t\t    DP_AUX0_AUX_SW_DATA__AUX_SW_AUTOINCREMENT_DISABLE_MASK |
\t\t    DP_AUX0_AUX_SW_DATA__AUX_SW_DATA_RW_MASK);
\t\trep = (rd0(regDP_AUX0_AUX_SW_DATA) & DP_AUX0_AUX_SW_DATA__AUX_SW_DATA_MASK) >>
\t\t    (DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT + 4);
\t\tif (rep != 0) {
\t\t\tprintf("AnathemaRadeon: drr120: aux0 reply=%#x st=%#x addr=%#x\\n", rep, st, addr);
\t\t\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb);
\t\t\treturn -1;
\t\t}
\t\t*val = (uint8_t)((rd0(regDP_AUX0_AUX_SW_DATA) & DP_AUX0_AUX_SW_DATA__AUX_SW_DATA_MASK) >>
\t\t    DP_AUX0_AUX_SW_DATA__AUX_SW_DATA__SHIFT);
\t}
\twr0(regDP_AUX0_AUX_INTERRUPT_CONTROL, ic | DP_AUX0_AUX_INTERRUPT_CONTROL__AUX_SW_DONE_ACK_MASK);
\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb);
\treturn 0;
}

"""
s = s[:start] + new_fn + s[end:]
open(p, "w").write(s)
print("UPDATED aux0_xfer() to exact dce_aux.c sequence")
PY

echo "=== 1. Rebuild AnathemaRadeon.kext (12 Strix Point FW blobs) ==="
RAD_OUT=@BUILD_HOME@/zen-gmc/stick-drr2
rm -rf "$RAD_OUT"
mkdir -p "$RAD_OUT"
PATH=/usr/lib/llvm-22/bin:$PATH \
  DRMKMOD=@BUILD_HOME@/zen-gmc/drm-kmod \
  FBSD_SYS=@BUILD_HOME@/zen-gmc/fbsd/sys \
  XNU=@BUILD_HOME@/zen-gmc/xnu \
  IOKIT_HEADERS=@BUILD_HOME@/zen-gmc/iopci \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  FIRMWARE=@BUILD_HOME@/m27-26C62-appfix-scratch/amd-fw \
  RADEON_CHIPS=strix \
  REQUIRE_FIRMWARE=1 \
  python3 "$RADEON/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-drr2.log 2>&1
tail -n 20 @BUILD_HOME@/zen-gmc/stick-drr2.log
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

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu4-drr120v2-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next66-staged.img (an120hz=drr + radeon=vcn!) ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next65-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next66-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp66rw
mount -o loop "$DST" /tmp/esp66rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp66rw/anathema/xkc.bin
python3 - <<'PY'
from pathlib import Path
p = Path("/tmp/esp66rw/anathema/xargs.txt")
s = p.read_text().strip()
s = s.replace("radeon=sdma", "radeon=vcn")
if "an120hz=drr" not in s:
    s += " an120hz=drr"
p.write_text(s + "\n")
print("XARGS:", p.read_text().strip())
PY
sync
umount /tmp/esp66rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next66-staged.img
sha256sum @EVIDENCE@/stick-next66-staged.img
