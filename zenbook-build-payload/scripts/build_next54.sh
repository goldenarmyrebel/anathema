#!/bin/bash
set -euo pipefail
REPO=@BUILD_HOME@/m27-26C62-appfix-scratch/int2
STICK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/stick
KDK273=@BUILD_HOME@/m27-26C62-once-2d2ce7c/work/kdk/k_26C60/kdk_files
OUT=@BUILD_HOME@/zen-gmc/kc-fast
FB_SRC=@BUILD_HOME@/zen-gmc/fb-src
RAD_SRC=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon
RAD_OUT=@BUILD_HOME@/zen-gmc/stick

echo "=== 0. Patch hw_gop.cpp and xkpi_guard.c for opt-in an120hz=1 (exact ATNA60CL10-0 DisplayID 2.0) ==="
[ -f "$FB_SRC/hw_gop.cpp.before-120hz" ] || cp -a "$FB_SRC/hw_gop.cpp" "$FB_SRC/hw_gop.cpp.before-120hz"
[ -f "$RAD_SRC/xkpi_guard.c.before-120hz" ] || cp -a "$RAD_SRC/xkpi_guard.c" "$RAD_SRC/xkpi_guard.c.before-120hz"
cp -a "$FB_SRC/hw_gop.cpp.before-120hz" "$FB_SRC/hw_gop.cpp"
cp -a "$RAD_SRC/xkpi_guard.c.before-120hz" "$RAD_SRC/xkpi_guard.c"

python3 - <<'PY'
# 1. Patch hw_gop.cpp
p1 = "@BUILD_HOME@/zen-gmc/fb-src/hw_gop.cpp"
s1 = open(p1).read()
old1 = "\tm.hBlank = (uint16_t)(w / 5); m.vBlank = (uint16_t)(ht / 25 + 3);\n\tm.pclkKHz = (uint32_t)((uint64_t)(w + m.hBlank) * (ht + m.vBlank) * 60 / 1000);"
new1 = """\tuint32_t hz120 = 0;
\tPE_parse_boot_argn("an120hz", &hz120, sizeof hz120);
\tif (hz120 == 1 && w == 2880 && ht == 1800) {
\t\t// ATNA60CL10-0 (SDC41AF) DisplayID 2.0 Type VII 120.000 Hz timing:
\t\t// pclk 652264 kHz, h_total 2980 (hb 100, hso 32, hsw 8), v_total 1824 (vb 24, vso 8, vsw 8)
\t\tm.hBlank = 100; m.hSyncOff = 32; m.hSyncW = 8;
\t\tm.vBlank = 24;  m.vSyncOff = 8;  m.vSyncW = 8;
\t\tm.pclkKHz = 652264;
\t\tFB_LOG("gop: an120hz=1: advertising 2880x1800 @ 120.000 Hz (ATNA60CL10-0 DisplayID 2.0)");
\t} else {
\t\tm.hBlank = (uint16_t)(w / 5); m.vBlank = (uint16_t)(ht / 25 + 3);
\t\tm.pclkKHz = (uint32_t)((uint64_t)(w + m.hBlank) * (ht + m.vBlank) * 60 / 1000);
\t}"""
assert s1.count(old1) == 1, "hw_gop.cpp timing block not found"
s1 = s1.replace(old1, new1, 1)

old1b = "\t\tm.hSyncOff = (uint16_t)(w / 40); m.hSyncW = (uint16_t)(w / 20);\n\t\tm.vSyncOff = 3; m.vSyncW = 5;\n\t\tif (edidMake(m, v[0], v[1], h->edid)) h->edidLen = 128;\n\t\telse m.hSyncOff = m.hSyncW = m.vSyncOff = m.vSyncW = 0;"
new1b = """\t\tif (!m.hSyncW) {
\t\t\tm.hSyncOff = (uint16_t)(w / 40); m.hSyncW = (uint16_t)(w / 20);
\t\t\tm.vSyncOff = 3; m.vSyncW = 5;
\t\t}
\t\tif (edidMake(m, v[0], v[1], h->edid)) h->edidLen = 128;
\t\telse if (!(hz120 == 1 && w == 2880 && ht == 1800)) m.hSyncOff = m.hSyncW = m.vSyncOff = m.vSyncW = 0;"""
assert s1.count(old1b) == 1, "hw_gop.cpp anfbmm block not found"
s1 = s1.replace(old1b, new1b, 1)
open(p1, "w").write(s1)
print("PATCHED hw_gop.cpp")

# 2. Patch xkpi_guard.c
p2 = "@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon/xkpi_guard.c"
s2 = open(p2).read()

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

/* Opt-in an120hz=1: switch ATNA60CL10-0 (SDC41AF) from 60 Hz (vt=3648, vb=1848) to 120.000 Hz (vt=1824, vb=24)
 * using the exact DisplayID 2.0 Type VII timing from the panel EDID. Keeps the exact same 652.26 MHz pixel clock,
 * h_total=2980, and eDP link (no link retrain or DMCUB call). Only fires if OTG0 matches the expected GOP state. */
static void
try_enable_120hz(const struct xkpi_pipe *p)
{
\tchar arg[8] = {0};
\tuint32_t htot, vtot, vblk, vsync, lock;
\tint tries;

\tif (xb_boot_arg("an120hz", arg, sizeof(arg)) <= 0 || arg[0] != '1')
\t\treturn;
\tif (!p[0].otg_enabled) {
\t\tprintf("AnathemaRadeon: 120hz: skipped (otg0 not enabled)\\n");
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
\tprintf("AnathemaRadeon: 120hz: applied (after vt=%#x vb=%#x)\\n",
\t    rd0(regOTG0_OTG_V_TOTAL), rd0(regOTG0_OTG_V_BLANK_START_END));
}"""
assert s2.count(anchor_wr) == 1, "rd0 anchor not found"
s2 = s2.replace(anchor_wr, repl_wr, 1)

anchor_call = '\tlog_display("before", before);'
repl_call = '\tlog_display("before", before);\n\ttry_enable_120hz(before);'
assert s2.count(anchor_call) == 1, "log_display(before) anchor not found"
s2 = s2.replace(anchor_call, repl_call, 1)

open(p2, "w").write(s2)
print("PATCHED xkpi_guard.c")
PY

echo "=== 1. Rebuild AnathemaFB.kext ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=@BUILD_HOME@/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  bash "$REPO/tools/m27/kext/portable/build.sh" "$FB_SRC"
sha256sum "$FB_SRC/AnathemaFB.kext/Contents/MacOS/AnathemaFB"

echo "=== 2. Rebuild AnathemaRadeon.kext ==="
PATH=/usr/lib/llvm-22/bin:$PATH \
  DRMKMOD=@BUILD_HOME@/zen-gmc/drm-kmod \
  FBSD_SYS=@BUILD_HOME@/zen-gmc/fbsd/sys \
  XNU=@BUILD_HOME@/zen-gmc/xnu \
  IOKIT_HEADERS=@BUILD_HOME@/zen-gmc/iopci \
  KEXTLD=@BUILD_HOME@/zen-mt-build/target/release/anathema-kextld \
  FIRMWARE=@BUILD_HOME@/m27-26C62-appfix-scratch/amd-fw \
  RADEON_CHIPS=strix \
  REQUIRE_FIRMWARE=1 \
  python3 "$RAD_SRC/build.py" "$RAD_OUT" > @BUILD_HOME@/zen-gmc/stick-120hz.log 2>&1
cat @BUILD_HOME@/zen-gmc/stick-120hz.log
sha256sum "$RAD_OUT/AnathemaRadeon.kext/Contents/MacOS/AnathemaRadeon"

echo "=== 3. Repack compact xkc.bin ==="
python3 - <<'PY'
from pathlib import Path
s = Path("@BUILD_HOME@/m27-26C62-appfix-scratch/int2/tools/kcbuild.py")
code = s.read_text(encoding="utf-8")
old = '             xml({"_PrelinkInfoDictionary": infos}) + "\\n</plist>\\n\\0").encode()'
new = '             "\\n".join(l.lstrip("\\t") for l in xml({"_PrelinkInfoDictionary": infos}).split("\\n")) + "\\n</plist>\\n\\0").encode()'
assert code.count(old) == 1
Path("/tmp/kcbuild_compact.py").write_text(code.replace(old, new, 1), encoding="utf-8")
PY

rm -rf "$OUT/ext_mt_wifi_amfi/AnathemaFB.kext" "$OUT/ext_mt_wifi_amfi/AnathemaRadeon.kext"
cp -a "$FB_SRC/AnathemaFB.kext" "$OUT/ext_mt_wifi_amfi/"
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

KC_NAME=xkc-fast-acfix-mtgate-wifi5gstab-120hz-dmg-amfi-mt2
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

echo "=== 4. Stage stick-next54-staged.img (from stick-next53: Wi-Fi stab + 120Hz + drop dead anacp=2) ==="
SRC=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next53-staged.img
DST=@BUILD_HOME@/m27-26C62-appfix-scratch/stick-next54-staged.img
cp -f "$SRC" "$DST"
mkdir -p /tmp/esp54rw
mount -o loop "$DST" /tmp/esp54rw
cp -f "$OUT/$KC_NAME.bin" /tmp/esp54rw/anathema/xkc.bin
python3 - <<'PY'
p = "/tmp/esp54rw/anathema/xargs.txt"
s = open(p).read().strip()
tokens = s.split()
tokens = [t for t in tokens if not t.startswith("anacp=") and not t.startswith("an120hz=")]
tokens.append("an120hz=1")
out = " ".join(tokens) + "\n"
assert len(out) < 1023, f"xargs.txt too long: {len(out)}"
open(p, "w").write(out)
print(f"xargs.txt ({len(out)} B): {out.strip()}")
PY
sync
umount /tmp/esp54rw
mount -o loop,ro "$DST" /tmp/esp54rw
echo "XKC_IN_ESP: $(sha256sum /tmp/esp54rw/anathema/xkc.bin)"
echo "XARGS_IN_ESP: $(cat /tmp/esp54rw/anathema/xargs.txt)"
umount /tmp/esp54rw
chown @BUILD_USER@:@BUILD_USER@ "$DST"
cp -f "$DST" @EVIDENCE@/stick-next54-staged.img
sha256sum @EVIDENCE@/stick-next54-staged.img
