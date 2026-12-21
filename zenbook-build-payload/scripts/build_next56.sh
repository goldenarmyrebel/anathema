#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
RAD_SRC=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon
RAD_OUT=@BUILD_HOME@/zen-gmc/stick

echo "=== 0. Patch AnathemaRadeon: full clean DP0 stream off -> OTG0 + DP0 MSA1/2 update -> DP0 stream on ==="
cp -a "$RAD_SRC/xkpi_guard.c.before-120hz" "$RAD_SRC/xkpi_guard.c"
cp -a "$RAD_SRC/AnathemaRadeon.cpp.before-120hz2" "$RAD_SRC/AnathemaRadeon.cpp"

python3 - <<'PY'
# 1. xkpi_guard.c: clean DP0 stream stop -> OTG0 + DP0 MSA1/2 reprogram -> DP0 stream start
p1 = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s1 = open(p1).read()
anchor_wr = "static uint32_t\nrd0(uint32_t reg)\n{\n\tuint32_t v;\n\n\treturn (rd(dcn_base + reg, &v) ? v : 0xdeadbeef);\n}"
repl_wr = anchor_wr + """

static int
wr(uint32_t dw, uint32_t v)
{
\tif (((resource_size_t)dw + 1) * 4 > mmio_len)
\t\treturn (0);
\twritel(v, (char __iomem *)mmio + 4 * (resource_size_t)dw);
\treturn (1);
}

/* Full clean eDP 60 Hz -> 120.000 Hz modeset for ATNA60CL10-0 (SDC41AF) at fixed 652.26 MHz pixel clock:
 *   1. Stop DP0 video stream and wait for DP_VID_STREAM_STATUS=0
 *   2. Lock OTG0 (OTG_MASTER_UPDATE_LOCK)
 *   3. Update OTG0 V_TOTAL (3648 -> 1824) and V_BLANK_START_END (0x07300e38 -> 0x00100718)
 *   4. Update DP0_DP_MSA_TIMING_PARAM1 (0x0ba40e40 -> 0x0ba40720) and PARAM2 (0x00440730 -> 0x00440010)
 *   5. Unlock OTG0 and re-enable DP0 video stream, wait for DP_VID_STREAM_STATUS=1
 *   6. Measure live otg0 frame count over 200 ms. */
void xkpi_guard_enable_120hz(void);
void
xkpi_guard_enable_120hz(void)
{
\tuint32_t htot, vtot, vblk, vsync, msa1, msa2, msa3, msa4, sctl, sctl_off, lock, f0, f1;
\tuint64_t t0, t1;
\tint tries;

\tif (!ready || !before[0].otg_enabled) {
\t\tprintf("AnathemaRadeon: 120hz: skipped (otg0 not ready/enabled)\\n");
\t\treturn;
\t}
\thtot = rd0(OTG(0, OTG_H_TOTAL));
\tvtot = rd0(OTG(0, OTG_V_TOTAL));
\tvblk = rd0(OTG(0, OTG_V_BLANK_START_END));
\tvsync = rd0(OTG(0, OTG_V_SYNC_A));
\tmsa1 = rd0(DP(0, DP_MSA_TIMING_PARAM1));
\tmsa2 = rd0(DP(0, DP_MSA_TIMING_PARAM2));
\tmsa3 = rd0(DP(0, DP_MSA_TIMING_PARAM3));
\tmsa4 = rd0(DP(0, DP_MSA_TIMING_PARAM4));
\tsctl = rd0(DP(0, DP_VID_STREAM_CNTL));
\tprintf("AnathemaRadeon: 120hz: before otg0 ht=%#x vt=%#x vb=%#x vs=%#x | dp0 stream=%#x msa=%#x/%#x/%#x/%#x\\n",
\t    htot, vtot, vblk, vsync, sctl, msa1, msa2, msa3, msa4);
\tif (htot != 0xba3u || vtot != 0xe3fu || vblk != 0x07300e38u || vsync != 0x00080000u) {
\t\tprintf("AnathemaRadeon: 120hz: skipped (unexpected otg0 geometry)\\n");
\t\treturn;
\t}
\tif (msa1 != 0x0ba40e40u || msa2 != 0x00440730u) {
\t\tprintf("AnathemaRadeon: 120hz: skipped (unexpected dp0 msa1/2)\\n");
\t\treturn;
\t}

\t/* 1. Disable DP0 video stream cleanly */
\tsctl_off = sctl & ~DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_ENABLE_MASK;
\twr(dcn_base + regDP0_DP_VID_STREAM_CNTL, sctl_off);
\tfor (tries = 0; tries < 5000; tries++) {
\t\tif (!(rd0(DP(0, DP_VID_STREAM_CNTL)) & DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_STATUS_MASK))
\t\t\tbreak;
\t\tudelay(10);
\t}
\tif (rd0(DP(0, DP_VID_STREAM_CNTL)) & DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_STATUS_MASK) {
\t\tprintf("AnathemaRadeon: 120hz: aborted (dp0 stream did not stop, sctl=%#x)\\n",
\t\t    rd0(DP(0, DP_VID_STREAM_CNTL)));
\t\twr(dcn_base + regDP0_DP_VID_STREAM_CNTL, sctl | DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_ENABLE_MASK);
\t\treturn;
\t}

\t/* 2. Lock OTG0 */
\twr(dcn_base + regOTG0_OTG_MASTER_UPDATE_LOCK, 1u);
\tlock = 0;
\tfor (tries = 0; tries < 2000; tries++) {
\t\tlock = rd0(regOTG0_OTG_MASTER_UPDATE_LOCK);
\t\tif (lock & OTG0_OTG_MASTER_UPDATE_LOCK__UPDATE_LOCK_STATUS_MASK)
\t\t\tbreak;
\t\tudelay(10);
\t}
\tif (!(lock & OTG0_OTG_MASTER_UPDATE_LOCK__UPDATE_LOCK_STATUS_MASK)) {
\t\twr(dcn_base + regOTG0_OTG_MASTER_UPDATE_LOCK, 0u);
\t\twr(dcn_base + regDP0_DP_VID_STREAM_CNTL, sctl | DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_ENABLE_MASK);
\t\tprintf("AnathemaRadeon: 120hz: aborted (master update lock timeout, val=%#x)\\n", lock);
\t\treturn;
\t}

\t/* 3. Update OTG0 + DP0 MSA timing to exact DisplayID 2.0 120.000 Hz */
\twr(dcn_base + regOTG0_OTG_V_TOTAL, 0x0000071fu);
\twr(dcn_base + regOTG0_OTG_V_BLANK_START_END, 0x00100718u);
\twr(dcn_base + regDP0_DP_MSA_TIMING_PARAM1, 0x0ba40720u);
\twr(dcn_base + regDP0_DP_MSA_TIMING_PARAM2, 0x00440010u);

\t/* 4. Unlock OTG0 and re-enable DP0 video stream */
\twr(dcn_base + regOTG0_OTG_MASTER_UPDATE_LOCK, 0u);
\tudelay(50);
\twr(dcn_base + regDP0_DP_VID_STREAM_CNTL, sctl | DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_ENABLE_MASK);
\tfor (tries = 0; tries < 5000; tries++) {
\t\tif (rd0(DP(0, DP_VID_STREAM_CNTL)) & DP0_DP_VID_STREAM_CNTL__DP_VID_STREAM_STATUS_MASK)
\t\t\tbreak;
\t\tudelay(10);
\t}

\t/* 5. Measure live OTG0 refresh rate */
\tf0 = rd0(OTG(0, OTG_STATUS_FRAME_COUNT)) & 0xffffffu;
\tt0 = ktime_get_ns();
\tfor (tries = 0; tries < 200; tries++)
\t\tudelay(1000);
\tf1 = rd0(OTG(0, OTG_STATUS_FRAME_COUNT)) & 0xffffffu;
\tt1 = ktime_get_ns();
\tprintf("AnathemaRadeon: 120hz: after otg0 vt=%#x vb=%#x | dp0 stream=%#x msa=%#x/%#x | %u frames in %llu us\\n",
\t    rd0(regOTG0_OTG_V_TOTAL), rd0(regOTG0_OTG_V_BLANK_START_END),
\t    rd0(DP(0, DP_VID_STREAM_CNTL)), rd0(DP(0, DP_MSA_TIMING_PARAM1)), rd0(DP(0, DP_MSA_TIMING_PARAM2)),
\t    (f1 - f0) & 0xffffffu, (unsigned long long)((t1 - t0) / 1000));
}"""
assert s1.count(anchor_wr) == 1, "rd0 anchor not found"
s1 = s1.replace(anchor_wr, repl_wr, 1)
open(p1, "w").write(s1)
print("PATCHED xkpi_guard.c")

# 2. AnathemaRadeon.cpp: an120hz=1 does clean modeset (DPCD 0x107 left as-is); an120hz=2 also sets DPCD 0x107 |= 0x80
p2 = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/AnathemaRadeon.cpp"
s2 = open(p2).read()

decl_anchor = 'extern unsigned int xkpi_dcn_base;'
decl_repl = 'extern unsigned int xkpi_dcn_base;\nvoid xkpi_guard_enable_120hz(void);'
assert s2.count(decl_anchor) == 1, "xkpi_dcn_base decl not found"
s2 = s2.replace(decl_anchor, decl_repl, 1)

call_anchor = '\tif (rbl_probe(&io, &panel, IOLog) == 0 && what == RBL_SET)\n\t\tIOLog("AnathemaRadeon: bl: position %u: %d\\n", position, rbl_set(&io, &panel, position));'
call_repl = call_anchor + """
\t{
\t\tuint32_t hz120 = 0;
\t\tif (panel.inst >= 0 && PE_parse_boot_argn("an120hz", &hz120, sizeof hz120) && (hz120 == 1 || hz120 == 2)) {
\t\t\tif (hz120 == 2) {
\t\t\t\tuint8_t d007 = 0, d107 = 0, w107 = 0, v107 = 0;
\t\t\t\tint r0 = aux_dpcd_read(&io, panel.inst, 0x007, &d007, 1);
\t\t\t\tint r1 = aux_dpcd_read(&io, panel.inst, 0x107, &d107, 1);
\t\t\t\tif (r0 == 1 && r1 == 1 && (d007 & 0x40)) {
\t\t\t\t\tw107 = (uint8_t)(d107 | 0x80);
\t\t\t\t\tint rw = aux_dpcd_write(&io, panel.inst, 0x107, &w107, 1);
\t\t\t\t\tint rv = aux_dpcd_read(&io, panel.inst, 0x107, &v107, 1);
\t\t\t\t\tIOLog("AnathemaRadeon: 120hz: DPCD 007=%02x 107 %02x -> %02x (wr=%d rd=%d rb=%02x)\\n",
\t\t\t\t\t    d007, d107, w107, rw, rv, v107);
\t\t\t\t}
\t\t\t}
\t\t\txkpi_guard_enable_120hz();
\t\t}
\t}"""
assert s2.count(call_anchor) == 1, "rbl_probe call anchor not found"
s2 = s2.replace(call_anchor, call_repl, 1)
open(p2, "w").write(s2)
print("PATCHED AnathemaRadeon.cpp")
PY

echo "=== 1. Rebuild AnathemaRadeon.kext (with Strix Point firmware) ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  DRMKMOD=@BUILD_HOME@/zen-gmc/drm-kmod \
  FBSD_SYS=@BUILD_HOME@/zen-gmc/fbsd/sys \
  XNU=@BUILD_HOME@/zen-gmc/xnu \
  IOKIT_HEADERS=@BUILD_HOME@/zen-gmc/iopci \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  FIRMWARE=@BUILD_HOME@/m27-26C62-appfix-scratch/amd-fw \
  RADEON_CHIPS=strix \
  REQUIRE_FIRMWARE=1 \
  python3 "$RAD_SRC/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-120hz3.log 2>&1
cat @BUILD_HOME@/zen-gmc/stick-120hz3.log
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

KC_NAME=xkc-fast-acfix-mtgate-wifi5gstab-120hz3-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next56-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next55-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next56-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp56rw
mount -o loop "$DST" /tmp/esp56rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp56rw/anathema/xkc.bin
sync
umount /tmp/esp56rw
mount -o loop,ro "$DST" /tmp/esp56rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp56rw/anathema/xkc.bin)"
echo "XARGS_IN_ESP: $(cat /tmp/esp56rw/anathema/xargs.txt)"
umount /tmp/esp56rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next56-staged.img
sha256sum @EVIDENCE@/stick-next56-staged.img
