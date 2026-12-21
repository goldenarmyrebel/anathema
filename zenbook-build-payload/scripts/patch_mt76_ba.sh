#!/usr/bin/env bash
set -euo pipefail
D=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76
for f in mt7925.h mt7925_cmd.c test_mt7925.c; do
    [ -f "$D/$f.before-ba" ] || cp -a "$D/$f" "$D/$f.before-ba"
done

python3 - <<'EOF'
# 1. mt7925.h
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/mt7925.h"
s = open(p).read()
if "STA_REC_BA" not in s:
    old = "#define STA_REC_HDR_TRANS\t\t0x2b\n"
    new = (
        "#define STA_REC_BA\t\t\t0x06\n"
        "#define STA_REC_HDR_TRANS\t\t0x2b\n"
        "#define MT_BA_TYPE_ORIGINATOR\t\t1\n"
        "#define MT_BA_TYPE_RECIPIENT\t\t2\n"
    )
    assert old in s, "mt7925.h STA_REC_HDR_TRANS not found"
    s = s.replace(old, new, 1)

    old2 = "size_t mt7925_key_cmd(uint8_t *out, size_t size, uint16_t wcid, uint8_t bss_idx, uint8_t muar, const uint8_t *peer,\n    int pairwise, uint8_t key_id, const uint8_t *key);\n"
    new2 = old2 + (
        "/* Block Ack (A-MPDU) session for one TID (mt7925_mcu_sta_ba) */\n"
        "size_t mt7925_ba_cmd(uint8_t *out, size_t size, uint16_t wcid, uint8_t bss_idx, uint8_t muar,\n"
        "    uint8_t tid, int tx, int en, uint16_t ssn, uint16_t winsize);\n"
    )
    assert old2 in s, "mt7925.h mt7925_key_cmd not found"
    s = s.replace(old2, new2, 1)
    open(p, "w").write(s)
    print("PATCHED mt7925.h")

# 2. mt7925_cmd.c
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/mt7925_cmd.c"
s = open(p).read()
if "mt7925_ba_cmd(" not in s:
    anchor = "size_t mt7925_key_cmd("
    idx = s.index(anchor)
    fn = """size_t mt7925_ba_cmd(uint8_t *out, size_t size, uint16_t wcid, uint8_t bss_idx, uint8_t muar,
    uint8_t tid, int tx, int en, uint16_t ssn, uint16_t winsize)
{
\tstruct buf b = { out, 0, size, 0 };
\tuint8_t *h = sta_hdr(&b, wcid, bss_idx, muar), *v;

\tif (!(v = tlv(&b, STA_REC_BA, 12)))
\t\treturn 0;
\tv[0] = tid & 0x0f;
\tv[1] = tx ? MT_BA_TYPE_ORIGINATOR : MT_BA_TYPE_RECIPIENT;
\tv[2] = 0;                                           /* no A-MSDU inside A-MPDU */
\tv[3] = en ? 1 : 0;
\twr16(v + 4, ssn & 0x0fff);
\twr16(v + 6, winsize);
\treturn sta_end(&b, h, 1);
}

"""
    s = s[:idx] + fn + s[idx:]
    open(p, "w").write(s)
    print("PATCHED mt7925_cmd.c")

# 3. test_mt7925.c
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/test_mt7925.c"
s = open(p).read()
if "mt7925_ba_cmd(" not in s:
    anchor = "\tn = mt7925_chan_domain_cmd("
    assert anchor in s, "test_mt7925.c anchor not found"
    test = """\tn = mt7925_ba_cmd(o, sizeof o, 1, 0, 0, 0, 0, 1, 0x123, 64);
\tassert(n == 8 + 16 && tags(o, 8, n, t, 32) == 1 && t[0] == STA_REC_BA);
\tconst uint8_t *ba_tlv = mt7925_tlv(o + 8, (uint32_t)(n - 8), STA_REC_BA);
\tassert(ba_tlv && rd16(ba_tlv + 2) == 16 && ba_tlv[4] == 0 && ba_tlv[5] == MT_BA_TYPE_RECIPIENT &&
\t    ba_tlv[6] == 0 && ba_tlv[7] == 1 && rd16(ba_tlv + 8) == 0x123 && rd16(ba_tlv + 10) == 64);
\tassert(mt7925_ba_cmd(o, 23, 1, 0, 0, 0, 0, 1, 0, 64) == 0);

"""
    s = s.replace(anchor, test + anchor, 1)
    open(p, "w").write(s)
    print("PATCHED test_mt7925.c")
EOF

cc -std=c11 -O2 -Wall -Wextra -Werror -I"$D" "$D/mt76_fw.c" "$D/mt76_air.c" "$D/mt7925_cmd.c" "$D/test_mt7925.c" -o /tmp/test_mt7925
/tmp/test_mt7925
echo "HOST TEST PASSED"
