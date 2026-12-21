#!/usr/bin/env bash
set -euo pipefail
F=@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp
[ -f "$F.before-ba" ] || cp -a "$F" "$F.before-ba"
python3 - <<'EOF'
p = "@BUILD_HOME@/zen-gmc/wifi-ht/AnathemaWiFi/src/mt76/Mt76Backend.cpp"
s = open(p).read()

# 1. Add EV_ADDBA event bit
old_ev = "\tEV_SLOT = 1u << 10,        /* the access point changed the slot time */\n"
new_ev = old_ev + "\tEV_ADDBA = 1u << 11,       /* incoming ADDBA Request -> STA_REC_BA + ADDBA Response */\n"
assert old_ev in s, "EV_SLOT not found"
if "EV_ADDBA" not in s:
    s = s.replace(old_ev, new_ev, 1)

# 2. Add pendingAddba queue state next to mgmtFrame
old_st = "\tuint8_t mgmtFrame[512];\n\tuint32_t mgmtLen = 0;\n"
new_st = old_st + (
    "\tstruct AddbaReq { uint8_t token, tid, amsdu; uint16_t timeout, ssn, winsize; };\n"
    "\tAddbaReq addbaQ[8] = {};\n"
    "\tuint32_t addbaHead = 0, addbaTail = 0;\n"
)
assert old_st in s, "mgmtFrame not found"
if "addbaQ[8]" not in s:
    s = s.replace(old_st, new_st, 1)

# 3. Declare handleAddba() method next to apMoves declaration
old_decl = "\tvoid apMoves(const struct mt76_air_bss_info &i);\n"
new_decl = old_decl + "\tvoid handleAddba();\n"
assert old_decl in s, "apMoves decl not found"
if "void handleAddba();" not in s:
    s = s.replace(old_decl, new_decl, 1)

# 4. Handle Action category 3 (Block Ack) ADDBA Request in sub == 0xd0
old_act = """\tif (sub == 0xd0) {
\t\tstruct mt76_air_bss_info i;
\t\tif (len > 24 && mt76_air_csa_action(f + 24, len - 24, &i))
\t\t\tapMoves(i);
\t\treturn;
\t}"""
new_act = """\tif (sub == 0xd0) {
\t\tstruct mt76_air_bss_info i;
\t\tif (len >= 33 && f[24] == 3 && f[25] == 0 && c3 && staAdded) {  /* ADDBA Request */
\t\t\tuint16_t capab = le16(f + 27);
\t\t\tuint16_t buf = (capab >> 6) & 0x3ff;
\t\t\tAddbaReq rq = { f[26], (uint8_t)((capab >> 2) & 0x0f), (uint8_t)(capab & 1),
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
\t\t} else if (len > 24 && mt76_air_csa_action(f + 24, len - 24, &i)) {
\t\t\tapMoves(i);
\t\t}
\t\treturn;
\t}"""
assert old_act in s, "sub == 0xd0 block not found"
if "ADDBA Request" not in s:
    s = s.replace(old_act, new_act, 1)

# 5. Add handleAddba() implementation right before apMoves() impl
old_impl = "void Mt76Backend::apMoves(const struct mt76_air_bss_info &i)\n"
new_impl = """void Mt76Backend::handleAddba()
{
\twhile (c3 && staAdded) {
\t\tIOLockLock(evLock);
\t\tif (addbaTail == addbaHead) {
\t\t\tIOLockUnlock(evLock);
\t\t\tbreak;
\t\t}
\t\tAddbaReq rq = addbaQ[addbaTail];
\t\taddbaTail = (addbaTail + 1) & 7;
\t\tIOLockUnlock(evLock);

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
\t\t    r == 0 ? "enabled" : "declined", rq.tid, rq.ssn, rq.winsize, r);
\t}
}

""" + old_impl
assert old_impl in s, "apMoves impl not found"
if "void Mt76Backend::handleAddba()" not in s:
    s = s.replace(old_impl, new_impl, 1)

# 6. Call handleAddba() in the main event loop right after EV_COUNTRY
old_loop = "\t\tif ((got & EV_COUNTRY) && setRegulatory()) {\n\t\t\tpost(EV_FW_ERROR);              /* limits half changed: stop the card and start it over */\n\t\t\tctlBusy = false;\n\t\t\tcontinue;\n\t\t}\n"
new_loop = old_loop + "\t\tif (got & EV_ADDBA)\n\t\t\thandleAddba();\n"
assert old_loop in s, "EV_COUNTRY loop not found"
if "if (got & EV_ADDBA)" not in s:
    s = s.replace(old_loop, new_loop, 1)

open(p, "w").write(s)
print("PATCHED Mt76Backend.cpp")
EOF
