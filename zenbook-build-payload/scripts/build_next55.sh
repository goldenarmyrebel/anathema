#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
FB_SRC=@BUILD_HOME@/zen-gmc/fb-src
RAD_SRC=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon
RAD_OUT=@BUILD_HOME@/zen-gmc/stick

echo "=== 0. Patch AnathemaRadeon: set DPCD 0x107 |= 0x80 (MSA_TIMING_PAR_IGNORE_EN) BEFORE switching OTG0 to 120 Hz ==="
[ -f "$RAD_SRC/AnathemaRadeon.cpp.before-120hz2" ] || cp -a "$RAD_SRC/AnathemaRadeon.cpp" "$RAD_SRC/AnathemaRadeon.cpp.before-120hz2"
cp -a "$RAD_SRC/xkpi_guard.c.before-120hz" "$RAD_SRC/xkpi_guard.c"
cp -a "$RAD_SRC/AnathemaRadeon.cpp.before-120hz2" "$RAD_SRC/AnathemaRadeon.cpp"

python3 - <<'PY'
# 1. xkpi_guard.c: expose xkpi_guard_enable_120hz() instead of calling it early before DPCD 0x107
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

/* Called by AnathemaRadeon.cpp ONLY after DPCD 0x107 bit 7 (MSA_TIMING_PAR_IGNORE_EN) is set and verified.
 * Switches ATNA60CL10-0 (SDC41AF) from 60 Hz (vt=3648, vb=1848) to 120.000 Hz (vt=1824, vb=24) at fixed 652.26 MHz. */
void xkpi_guard_enable_120hz(void);
void
xkpi_guard_enable_120hz(void)
{
\tuint32_t htot, vtot, vblk, vsync, lock, f0, f1;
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
\tif (htot != 0xba3u || vtot != 0xe3fu || vblk != 0x07300e38u || vsync != 0x00080000u) {
\t\tprintf("AnathemaRadeon: 120hz: skipped (unexpected otg0 ht=%#x vt=%#x vb=%#x vs=%#x)\\n",
\t\t    htot, vtot, vblk, vsync);
\t\treturn;
\t}
\tprintf("AnathemaRadeon: 120hz: locking otg0 (before vt=%#x vb=%#x)\\n", vtot, vblk);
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
\t\tprintf("AnathemaRadeon: 120hz: aborted (master update lock timeout, val=%#x)\\n", lock);
\t\treturn;
\t}
\twr(dcn_base + regOTG0_OTG_V_TOTAL, 0x0000071fu);
\twr(dcn_base + regOTG0_OTG_V_BLANK_START_END, 0x00100718u);
\twr(dcn_base + regOTG0_OTG_MASTER_UPDATE_LOCK, 0u);
\tf0 = rd0(OTG(0, OTG_STATUS_FRAME_COUNT)) & 0xffffffu;
\tt0 = ktime_get_ns();
\tfor (tries = 0; tries < 200; tries++)
\t\tudelay(1000);
\tf1 = rd0(OTG(0, OTG_STATUS_FRAME_COUNT)) & 0xffffffu;
\tt1 = ktime_get_ns();
\tprintf("AnathemaRadeon: 120hz: applied (after vt=%#x vb=%#x), measured %u frames in %llu us\\n",
\t    rd0(regOTG0_OTG_V_TOTAL), rd0(regOTG0_OTG_V_BLANK_START_END),
\t    (f1 - f0) & 0xffffffu, (unsigned long long)((t1 - t0) / 1000));
}"""
assert s1.count(anchor_wr) == 1, "rd0 anchor not found"
s1 = s1.replace(anchor_wr, repl_wr, 1)
open(p1, "w").write(s1)
print("PATCHED xkpi_guard.c")

# 2. AnathemaRadeon.cpp: declare xkpi_guard_enable_120hz and call AFTER DPCD 0x107 |= 0x80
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
\t\tif (panel.inst >= 0 && PE_parse_boot_argn("an120hz", &hz120, sizeof hz120) && hz120 == 1) {
\t\t\tuint8_t d007 = 0, d107 = 0, w107 = 0, v107 = 0;
\t\t\tint r0 = aux_dpcd_read(&io, panel.inst, 0x007, &d007, 1);
\t\t\tint r1 = aux_dpcd_read(&io, panel.inst, 0x107, &d107, 1);
\t\t\tif (r0 == 1 && r1 == 1 && (d007 & 0x40)) {
\t\t\t\tw107 = (uint8_t)(d107 | 0x80);
\t\t\t\tint rw = aux_dpcd_write(&io, panel.inst, 0x107, &w107, 1);
\t\t\t\tint rv = aux_dpcd_read(&io, panel.inst, 0x107, &v107, 1);
\t\t\t\tIOLog("AnathemaRadeon: 120hz: DPCD 007=%02x 107 %02x -> %02x (wr=%d rd=%d rb=%02x)\\n",
\t\t\t\t    d007, d107, w107, rw, rv, v107);
\t\t\t\tif (rw == 1 && rv == 1 && (v107 & 0x80)) {
\t\t\t\t\txkpi_guard_enable_120hz();
\t\t\t\t} else {
\t\t\t\t\tIOLog("AnathemaRadeon: 120hz: skipped (DPCD 107 bit 7 did not stick)\\n");
\t\t\t\t}
\t\t\t} else {
\t\t\t\tIOLog("AnathemaRadeon: 120hz: skipped (DPCD 007=%02x r0=%d 107=%02x r1=%d)\\n",
\t\t\t\t    d007, r0, d107, r1);
\t\t\t}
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
  python3 "$RAD_SRC/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-120hz2.log 2>&1
cat @BUILD_HOME@/zen-gmc/stick-120hz2.log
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

KC_NAME=xkc-fast-acfix-mtgate-wifi5gstab-120hz2-dmg-amfi-mt2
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

echo "=== 3. Stage stick-next55-staged.img ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next54-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next55-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp55rw
mount -o loop "$DST" /tmp/esp55rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp55rw/anathema/xkc.bin
sync
umount /tmp/esp55rw
mount -o loop,ro "$DST" /tmp/esp55rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp55rw/anathema/xkc.bin)"
echo "XARGS_IN_ESP: $(cat /tmp/esp55rw/anathema/xargs.txt)"
umount /tmp/esp55rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next55-staged.img
sha256sum @EVIDENCE@/stick-next55-staged.img
