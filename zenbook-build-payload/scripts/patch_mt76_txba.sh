#!/usr/bin/env bash
set -euo pipefail
F=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp
[ -f "$F.before-txba" ] || cp -a "$F" "$F.before-txba"
python3 - <<'EOF'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

# 1. Extend AddbaReq to carry tx=0 (incoming ADDBA Req -> RX BA) vs tx=1 (incoming ADDBA Resp -> TX BA)
old_st = "\tstruct AddbaReq { uint8_t token, tid, amsdu; uint16_t timeout, ssn, winsize; };\n"
new_st = "\tstruct AddbaReq { uint8_t token, tid, amsdu, tx, status; uint16_t timeout, ssn, winsize; };\n"
assert old_st in s, "AddbaReq struct not found"
if "uint8_t token, tid, amsdu, tx, status;" not in s:
    s = s.replace(old_st, new_st, 1)

# 2. Log every sub==0xd0 Action frame + handle both ADDBA Request (action 0) and ADDBA Response (action 1)
old_act = """\tif (sub == 0xd0) {
\t\tstruct mt76_air_bss_info i;
\t\tif (len > 24 && mt76_air_csa_action(f + 24, len - 24, &i))
\t\t\tapMoves(i);
\t\treturn;
\t}"""
new_act = """\tif (sub == 0xd0) {
\t\tstruct mt76_air_bss_info i;
\t\tif (len >= 26)
\t\t\tLOG("action frame: cat %u act %u len %u", f[24], f[25], len);
\t\tif (len >= 33 && f[24] == 3 && f[25] == 0 && c3 && staAdded) {  /* ADDBA Request (RX BA) */
\t\t\tuint16_t capab = le16(f + 27);
\t\t\tuint16_t buf = (capab >> 6) & 0x3ff;
\t\t\tAddbaReq rq = { f[26], (uint8_t)((capab >> 2) & 0x0f), (uint8_t)(capab & 1), 0, 0,
\t\t\t                le16(f + 29), (uint16_t)((le16(f + 31) >> 4) & 0x0fff),
\t\t\t                (uint16_t)(buf && buf < 64 ? buf : 64) };
\t\t\tIOLockLock(evLock);
\t\t\tuint32_t nxt = (addbaHead + 1) & 7;
\t\t\tif (nxt != addbaTail) {
\t\t\t\taddbaQ[addbaHead] = rq;
\t\t\t\taddbaHead = nxt;
\t\t\t\tevents |= EV_ADDBA;
\t\t\t\tIOLockWakeup(evLock, &events, false);
\t\t\t}
\t\t\tIOLockUnlock(evLock);
\t\t} else if (len >= 33 && f[24] == 3 && f[25] == 1 && c3 && staAdded) {  /* ADDBA Response (TX BA) */
\t\t\tuint16_t status = le16(f + 27);
\t\t\tuint16_t capab = le16(f + 29);
\t\t\tuint16_t buf = (capab >> 6) & 0x3ff;
\t\t\tAddbaReq rq = { f[26], (uint8_t)((capab >> 2) & 0x0f), (uint8_t)(capab & 1), 1, (uint8_t)status,
\t\t\t                le16(f + 31), 0, (uint16_t)(buf && buf < 64 ? buf : 64) };
\t\t\tIOLockLock(evLock);
\t\t\tuint32_t nxt = (addbaHead + 1) & 7;
\t\t\tif (nxt != addbaTail) {
\t\t\t\taddbaQ[addbaHead] = rq;
\t\t\t\taddbaHead = nxt;
\t\t\t\tevents |= EV_ADDBA;
\t\t\t\tIOLockWakeup(evLock, &events, false);
\t\t\t}
\t\t\tIOLockUnlock(evLock);
\t\t} else if (len > 24 && mt76_air_csa_action(f + 24, len - 24, &i)) {
\t\t\tapMoves(i);
\t\t}
\t\treturn;
\t}"""
assert old_act in s, "sub==0xd0 block not found"
s = s.replace(old_act, new_act, 1)

# 3. Handle both RX and TX BA in handleAddba()
old_h = """\t\tuint8_t cmd[64];
\t\tsize_t n = mt7925_ba_cmd(cmd, sizeof cmd, kApWcid, kBssIdx, kOmacIdx,
\t\t                         rq.tid, 0, 1, rq.ssn, rq.winsize);
\t\tint r = n ? mcu(MCU_UNI_CMD(MCU_UNI_CMD_STA_REC_UPDATE), cmd, (uint32_t)n, true) : kWiFiErrInval;
\t\tuint16_t status = r == 0 ? 0 : 37;                  /* 0=SUCCESS, 37=DECLINED */
\t\tuint16_t capab = (uint16_t)((rq.amsdu & 1) | (1u << 1) | ((rq.tid & 0x0f) << 2) | ((rq.winsize & 0x3ff) << 6));
\t\tuint8_t resp[9] = { 3, 1, rq.token, (uint8_t)status, (uint8_t)(status >> 8),
\t\t                    (uint8_t)capab, (uint8_t)(capab >> 8),
\t\t                    (uint8_t)rq.timeout, (uint8_t)(rq.timeout >> 8) };
\t\tsendMgmt(0xd0, resp, sizeof resp);
\t\tLOG("RX Block Ack %s: tid %u, ssn %u, window %u (rc %d)",
\t\t    r == 0 ? "enabled" : "declined", rq.tid, rq.ssn, rq.winsize, r);"""
new_h = """\t\tif (rq.tx) {
\t\t\tif (rq.status == 0) {
\t\t\t\tuint8_t cmd[64];
\t\t\t\tsize_t n = mt7925_ba_cmd(cmd, sizeof cmd, kApWcid, kBssIdx, kOmacIdx,
\t\t\t\t                         rq.tid, 1, 1, 0, rq.winsize);
\t\t\t\tint r = n ? mcu(MCU_UNI_CMD(MCU_UNI_CMD_STA_REC_UPDATE), cmd, (uint32_t)n, true) : kWiFiErrInval;
\t\t\t\tLOG("TX Block Ack %s: tid %u, window %u (rc %d)",
\t\t\t\t    r == 0 ? "enabled" : "failed", rq.tid, rq.winsize, r);
\t\t\t} else {
\t\t\t\tLOG("TX Block Ack rejected by AP: tid %u, status %u", rq.tid, rq.status);
\t\t\t}
\t\t\tcontinue;
\t\t}
\t\tuint8_t cmd[64];
\t\tsize_t n = mt7925_ba_cmd(cmd, sizeof cmd, kApWcid, kBssIdx, kOmacIdx,
\t\t                         rq.tid, 0, 1, rq.ssn, rq.winsize);
\t\tint r = n ? mcu(MCU_UNI_CMD(MCU_UNI_CMD_STA_REC_UPDATE), cmd, (uint32_t)n, true) : kWiFiErrInval;
\t\tuint16_t status = r == 0 ? 0 : 37;                  /* 0=SUCCESS, 37=DECLINED */
\t\tuint16_t capab = (uint16_t)((rq.amsdu & 1) | (1u << 1) | ((rq.tid & 0x0f) << 2) | ((rq.winsize & 0x3ff) << 6));
\t\tuint8_t resp[9] = { 3, 1, rq.token, (uint8_t)status, (uint8_t)(status >> 8),
\t\t                    (uint8_t)capab, (uint8_t)(capab >> 8),
\t\t                    (uint8_t)rq.timeout, (uint8_t)(rq.timeout >> 8) };
\t\tsendMgmt(0xd0, resp, sizeof resp);
\t\tLOG("RX Block Ack %s: tid %u, ssn %u, window %u (rc %d)",
\t\t    r == 0 ? "enabled" : "declined", rq.tid, rq.ssn, rq.winsize, r);"""
assert old_h in s, "handleAddba body not found"
s = s.replace(old_h, new_h, 1)

# 4. Proactively send TX ADDBA Request (TID 0, window 64) right after link up
old_up = '\tLOG("link up (WPA2-PSK, CCMP keys in the chip)");\n'
new_up = old_up + """\tif (c3 && cur.ht.present) {
\t\tuint16_t capab = (uint16_t)((1u << 1) | (0u << 2) | (64u << 6));  /* immediate BA, TID 0, buf 64 */
\t\tuint8_t req[9] = { 3, 0, 1, (uint8_t)capab, (uint8_t)(capab >> 8), 0, 0, 0, 0 };
\t\tint rc = sendMgmt(0xd0, req, sizeof req);
\t\tLOG("sent TX ADDBA Request (tid 0, window 64, rc %d)", rc);
\t}
"""
assert old_up in s, "link up log not found"
if "sent TX ADDBA Request" not in s:
    s = s.replace(old_up, new_up, 1)

open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp (TX ADDBA + action logging)")
EOF
