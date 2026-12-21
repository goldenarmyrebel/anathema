#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
RADEON=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon

echo "=== 0. Patch xkpi_guard.c with safe boot-arg-gated an120hz=drr (optc1_set_drr) ==="
cp -n "$RADEON/xkpi_guard.c" "$RADEON/xkpi_guard.c.before-drr"

python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s = open(p).read()
if "try_drr_120hz" in s:
    print("ALREADY PATCHED xkpi_guard.c (an120hz=drr)")
else:
    anchor = """\tprintf("AnathemaRadeon: display %s: dp0 msa1 %#x msa2 %#x msa3 %#x msa4 %#x vbid_misc %#x vid_timing %#x\\n", when,
\t    rd0(DP(0, DP_MSA_TIMING_PARAM1)), rd0(DP(0, DP_MSA_TIMING_PARAM2)),
\t    rd0(DP(0, DP_MSA_TIMING_PARAM3)), rd0(DP(0, DP_MSA_TIMING_PARAM4)),
\t    rd0(DP(0, DP_MSA_VBID_MISC)), rd0(DP(0, DP_VID_TIMING)));
}"""
    addition = anchor + """

static void
wr0(uint32_t reg, uint32_t val)
{
\tif (((resource_size_t)(dcn_base + reg) + 1) * 4 <= mmio_len)
\t\twritel(val, (char __iomem *)mmio + 4 * (resource_size_t)(dcn_base + reg));
}

static int
aux0_xfer(uint8_t cmd, uint32_t addr, uint8_t *val, int is_write)
{
\tuint32_t arb, st;
\tint i;

\tarb = rd0(regDP_AUX0_AUX_ARB_CONTROL);
\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb | DP_AUX0_AUX_ARB_CONTROL__AUX_SW_USE_AUX_REG_REQ_MASK);
\twr0(regDP_AUX0_AUX_SW_CONTROL, 0);
\t/* write header: [cmd|addr_hi][addr_mid][addr_lo][len-1] (+ data byte if write) */
\twr0(regDP_AUX0_AUX_SW_DATA, ((uint32_t)cmd << 4) | ((addr >> 16) & 0xf) | (1u << 31)); /* INDEX=0, AUTOINCREMENT=1 */
\twr0(regDP_AUX0_AUX_SW_DATA, ((addr >> 8) & 0xff) << 8);
\twr0(regDP_AUX0_AUX_SW_DATA, (addr & 0xff) << 8);
\twr0(regDP_AUX0_AUX_SW_DATA, 0); /* length - 1 = 0 (1 byte) */
\tif (is_write)
\t\twr0(regDP_AUX0_AUX_SW_DATA, ((uint32_t)*val) << 8);
\t/* TRANSACTION_BYTE_COUNT = 4 (read) or 5 (write) in bits 20:16, GO=1 in bit 0 */
\twr0(regDP_AUX0_AUX_SW_CONTROL, ((is_write ? 5u : 4u) << 16) | DP_AUX0_AUX_SW_CONTROL__AUX_SW_GO_MASK);
\tfor (i = 0; i < 2000; i++) {
\t\tst = rd0(regDP_AUX0_AUX_SW_STATUS);
\t\tif (st & DP_AUX0_AUX_SW_STATUS__AUX_SW_DONE_MASK)
\t\t\tbreak;
\t\tudelay(10);
\t}
\tif (!(st & DP_AUX0_AUX_SW_STATUS__AUX_SW_DONE_MASK)) {
\t\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb);
\t\treturn -1;
\t}
\tif (!is_write) {
\t\twr0(regDP_AUX0_AUX_SW_DATA, (1u << 31)); /* reset index=0, read mode */
\t\t(void)rd0(regDP_AUX0_AUX_SW_DATA);       /* reply byte (0 = ACK) */
\t\t*val = (uint8_t)((rd0(regDP_AUX0_AUX_SW_DATA) >> 8) & 0xff);
\t}
\twr0(regDP_AUX0_AUX_ARB_CONTROL, arb);
\treturn 0;
}

/* Safe DRR/VRR (optc1_set_drr) gated strictly behind boot arg an120hz=drr.
 * Does NOT stop DP0 stream and does NOT touch OTG_V_BLANK_START_END or MSA. */
static void
try_drr_120hz(void)
{
\tchar mode[16] = {};
\tuint32_t vtotal;
\tuint8_t dp007 = 0, dp107 = 0, dp107_rb = 0;

\tif (xb_boot_arg("an120hz", mode, sizeof(mode)) <= 0 || strcmp(mode, "drr") != 0)
\t\treturn;
\tvtotal = rd0(OTG(0, OTG_V_TOTAL));
\tif (vtotal != 0xe3f) {
\t\tprintf("AnathemaRadeon: drr120: unexpected OTG0_V_TOTAL %#x (want 0xe3f), skipping\\n", vtotal);
\t\treturn;
\t}
\tif (aux0_xfer(0x9, 0x00007, &dp007, 0) != 0 || !(dp007 & 0x40)) {
\t\tprintf("AnathemaRadeon: drr120: DPCD 0x007=%#x lacks MSA_TIMING_PAR_IGNORED, skipping\\n", dp007);
\t\treturn;
\t}
\tif (aux0_xfer(0x9, 0x00107, &dp107, 0) == 0) {
\t\tuint8_t want = dp107 | 0x80;
\t\taux0_xfer(0x8, 0x00107, &want, 1);
\t\taux0_xfer(0x9, 0x00107, &dp107_rb, 0);
\t\tprintf("AnathemaRadeon: drr120: DPCD 0x107 %#x -> %#x (readback %#x)\\n", dp107, want, dp107_rb);
\t}
\t/* optc1_set_drr: V_TOTAL_MIN = 0x71f (120 Hz), V_TOTAL_MAX = 0xe3f (60 Hz),
\t * OTG_V_TOTAL_CONTROL: MIN_SEL=1, MAX_SEL=1, FORCE_LOCK_ON_EVENT=0, SET_V_TOTAL_MIN_MASK=(1<<1) */
\twr0(OTG(0, OTG_V_TOTAL_MIN), 0x71f);
\twr0(OTG(0, OTG_V_TOTAL_MAX), 0xe3f);
\twr0(OTG(0, OTG_V_TOTAL_CONTROL), 0x00020003u);
\tprintf("AnathemaRadeon: drr120: APPLIED min=%#x max=%#x ctrl=%#x (vtotal=%#x untouched)\\n",
\t    rd0(OTG(0, OTG_V_TOTAL_MIN)), rd0(OTG(0, OTG_V_TOTAL_MAX)),
\t    rd0(OTG(0, OTG_V_TOTAL_CONTROL)), rd0(OTG(0, OTG_V_TOTAL)));
}"""
    assert s.count(anchor) == 1, "log_display anchor not found"
    s = s.replace(anchor, addition, 1)

    call_anchor = '\tlog_display("before", before);'
    assert s.count(call_anchor) == 1, "log_display call anchor not found"
    s = s.replace(call_anchor, call_anchor + "\n\ttry_drr_120hz();", 1)
    open(p, "w").write(s)
    print("PATCHED xkpi_guard.c (try_drr_120hz gated by an120hz=drr)")
PY

echo "=== 1. Rebuild AnathemaRadeon.kext (12 Strix Point FW blobs + safe an120hz=drr gate) ==="
RAD_OUT=@BUILD_HOME@/zen-gmc/stick-drr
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
  python3 "$RADEON/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-drr.log 2>&1
tail -n 20 @BUILD_HOME@/zen-gmc/stick-drr.log
ls -lh "$RAD_OUT/AnathemaRadeon.kext/Contents/MacOS/AnathemaRadeon"
sha256sum "$RAD_OUT/AnathemaRadeon.kext/Contents/MacOS/AnathemaRadeon"

echo "=== 2. Repack compact xkc.bin (keeps full-speed Wi-Fi stick-next63 AnxWiFi80211!) ==="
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

KC_NAME=xkc-fast-acfix-mtgate-wifiamsdu4-drr120gate-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next64-staged.img (safe 60Hz default; opt-in an120hz=drr) ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next63-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next64-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp64rw
mount -o loop "$DST" /tmp/esp64rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp64rw/anathema/xkc.bin
sync
umount /tmp/esp64rw
mount -o loop,ro "$DST" /tmp/esp64rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp64rw/anathema/xkc.bin)"
echo "XARGS_IN_ESP: $(cat /tmp/esp64rw/anathema/xargs.txt)"
umount /tmp/esp64rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next64-staged.img
sha256sum @EVIDENCE@/stick-next64-staged.img
