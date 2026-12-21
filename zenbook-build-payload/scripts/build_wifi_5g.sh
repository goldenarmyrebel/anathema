#!/bin/bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path

p = Path.home() / "zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = p.read_text(encoding="utf-8")

def replace_once(old: str, new: str):
    global s
    assert s.count(old) == 1, f"expected 1 match, got {s.count(old)}:\n{old[:140]}"
    s = s.replace(old, new, 1)

# 1. Retry checkTxPower() up to 3 times with 20 ms delay on empty 8-byte answer
replace_once(
    """\t\tuint8_t rq[12] = { 0, 0, 0, 0, 7, 0, 8, 0, 0, 2, kBandIdx, 0 }, d[1024];
\t\tuint32_t dn = sizeof d;
\t\tint r = mcu(MCU_UNI_CMD(MCU_UNI_CMD_TXPOWER), rq, sizeof rq, true, d, &dn);
\t\tint worst = r ? -128 : mt7925_txpwr_max(d, dn, g5);""",
    """\t\tuint8_t rq[12] = { 0, 0, 0, 0, 7, 0, 8, 0, 0, 2, kBandIdx, 0 }, d[1024];
\t\tuint32_t dn = sizeof d;
\t\tint r = 0, worst = -128;
\t\tfor (int attempt = 0; attempt < 3; attempt++) {
\t\t\tdn = sizeof d;
\t\t\tr = mcu(MCU_UNI_CMD(MCU_UNI_CMD_TXPOWER), rq, sizeof rq, true, d, &dn);
\t\t\tworst = r ? -128 : mt7925_txpwr_max(d, dn, g5);
\t\t\tif (worst != -128)
\t\t\t\tbreak;
\t\t\tIOSleep(20);
\t\t}""",
)

# 2. Prefer 5 GHz BSSIDs (+20 dB score bonus when RSSI >= -78 dBm) so we land on VHT 80 MHz instead of 2.4 GHz HT20
replace_once(
    """\t\tif (!best || b.r.rssi > best->r.rssi)
\t\t\tbest = &b;""",
    """\t\tint score = (int)b.r.rssi + (b.r.channel > 14 && b.r.rssi >= -78 ? 20 : 0);
\t\tint bscore = best ? (int)best->r.rssi + (best->r.channel > 14 && best->r.rssi >= -78 ? 20 : 0) : -999;
\t\tif (!best || score > bscore)
\t\t\tbest = &b;""",
)

p.write_text(s, encoding="utf-8")
print("Patched Mt76Backend.cpp (checkTxPower 3x retry + 5 GHz preference)")
PY

# Rebuild AnxWiFi80211.kext
PATH=/usr/lib/llvm-22/bin:$PATH \
  SDK=~/m27-26C62-appfix-scratch/work/sdk/MacOSX.sdk \
  KEXTLD=~/zen-mt-build/target/release/anathema-kextld \
  ANX_INTEL_SRC=~/zen-gmc/wifi-ht/AnathemaWiFi \
  IWL_FW_DIR=~/m27-26C62-appfix-scratch/work/fw \
  MT76_FW_DIR=~/m27-26C62-appfix-scratch/work/fw/mt76 \
  bash ~/m27-26C62-appfix-scratch/int2/tools/m27/kext/portable/build.sh ~/zen-gmc/wifi-ht/AnxWiFi80211

sha256sum ~/zen-gmc/wifi-ht/AnxWiFi80211/AnxWiFi80211.kext/Contents/MacOS/AnxWiFi80211
