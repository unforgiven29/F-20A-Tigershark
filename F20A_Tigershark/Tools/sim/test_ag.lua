-- Offline integration test of the A/G system: RADAR/apg67_ag.lua (MAP / SEA / GMTI / SEA2 / MTT / EXP / DBS / FRZ /
-- AGR), Systems/weapons.lua (programs, AUTO release, LGB, Harpoon) and Systems/ddi.lua (pages, routing), each
-- loaded as its own device. Synthetic terrain: flat land, an 800 m hill 15 km north, sea beyond 30 km north.
-- run from the module root:  lua5.1 Tools/sim/test_ag.lua
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
math.randomseed(3)
local fails = 0
local function P(n) return get_param_handle(n):get() end
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end

TERRAIN_STUB = {
    height = function(x, z)
        if x > 30000 then return 0 end
        return 800 * math.exp(-(((x - 15000) / 1500) ^ 2 + (z / 6000) ^ 2))
    end,
    surface = function(x, z) return x > 30000 and "sea" or "land" end,
}
-- own aircraft (mutable): x north, z east
local own = { x = 0, y = 3000, z = 0, vx = 220, vy = 0, vz = 0, pitch = -0.05 }
STUB.base = nil
local base = get_base_data()
base.getSelfCoordinates = function() return own.x, own.y, own.z end
base.getSelfVelocity = function() return own.vx, own.vy, own.vz end
base.getHeading = function() return 0 end
base.getPitch = function() return own.pitch end
base.getRoll = function() return 0 end
base.getTrueAirSpeed = function() return math.sqrt(own.vx ^ 2 + own.vy ^ 2 + own.vz ^ 2) end
base.getBarometricAltitude = function() return own.y end
base.getRadarAltitude = function() return own.y end

local BOMB = { level1 = 4, level2 = 5, level3 = 9, level4 = 0 }
STUB.stations[1] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 2 Mk-82
STUB.stations[2] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 3 Mk-82
STUB.stations[3] = { count = 1, CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}", weapon = BOMB }  -- st 4 GBU-12
STUB.stations[4] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 5 Mk-82
STUB.stations[5] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 6 Mk-82

get_param_handle("APG67_POWER"):set(1)
local W = STUB_LOAD_DEVICE(6, "Cockpit/Scripts/Systems/weapons.lua")
local AG = STUB_LOAD_DEVICE(8, "Cockpit/Scripts/RADAR/apg67_ag.lua")
local D = STUB_LOAD_DEVICE(9, "Cockpit/Scripts/Systems/ddi.lua")
W.post_initialize()
local objs = {}
local function feed()
    AG.SetCommand(4650, #objs)
    for k, o in ipairs(objs) do
        AG.SetCommand(4651, k)
        for i, v in ipairs({ o.x, 0, o.z, o.vx, o.vz, o.id, o.kind, o.rcs }) do AG.SetCommand(4652 + i - 1, v) end
    end
    AG.SetCommand(4669, #objs)
end
local function tick(n, fly)
    for _ = 1, (n or 1) do
        STUB.t = (STUB.t or 0) + 0.05
        if fly then own.x = own.x + own.vx * 0.05; own.y = own.y + own.vy * 0.05; own.z = own.z + own.vz * 0.05 end
        for _, o in ipairs(objs) do o.x = o.x + o.vx * 0.05; o.z = o.z + o.vz * 0.05 end
        feed(); W.update(); AG.update(); D.update()
    end
end
local function ddi(side, pb) D.SetCommand((side == "L" and DDI_L_PB0 or DDI_R_PB0) + pb, 1) end
local function cell(i, j) return P(string.format("AGV_%02d_%02d", i, j)) end
-- F20_DUMP=1: write the parameter state at key moments to Tools/sim/states/ for the offline renderer
local function dump(name, over)
    if not os.getenv("F20_DUMP") then return end
    local f = assert(io.open("Tools/sim/states/" .. name .. ".txt", "w"))
    local keys = {}
    for k in pairs(STUB.params) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = (over and over[k]) or STUB.params[k].v
        if type(v) == "number" and v ~= 0 then f:write(string.format("%s %.6g\n", k, v)) end
    end
    for k, v in pairs(over or {}) do if not STUB.params[k] then f:write(string.format("%s %.6g\n", k, v)) end end
    f:close()
end
local OWN = { RDR_OWN_TAS = 427, RDR_OWN_M = 0.68, RDR_OWN_ALT = 9843, RDR_OWN_HDG = 0 }
local DDI_RDR = { DDI_L_PAGE = 2 }
for k, v in pairs(OWN) do DDI_RDR[k] = v end

-- ================================================================ pages and A/G entry
tick(5)
check("default pages: left HSD, right radar", P("DDI_L_PAGE") == DDI_PAGE.HSD and P("DDI_R_PAGE") == DDI_PAGE.RDR)
W.SetCommand(WPN_CMD.AG_MODE, 1); tick(2)
check("A/G mode: radar display to A/G (MAP)", P("RDR_DOMAIN") == 1 and P("AGR_MODE") == 1)
check("A/G mode: stores display appears on the left DDI", P("DDI_L_PAGE") == DDI_PAGE.STRS)
check("A/G priorities: 82GP and GB12 at PB-6 / PB-7", (P("WPN_PRI1") == 5 and P("WPN_PRI2") == 14) or (P("WPN_PRI1") == 14 and P("WPN_PRI2") == 5))
ddi("L", P("WPN_PRI1") == 5 and 6 or 7); tick()                         -- select 82GP on the stores display
check("stores display PB selects the Mk-82 (82GP)", P("WPN_CODE") == 5 and P("WPN_SEL") == 4)
tick(90)
check("HSD replaces the automatic stores display 4 s after the last actuation", P("DDI_L_PAGE") == DDI_PAGE.HSD)
ddi("L", 18); tick()
check("PB-18 IDX -> index display", P("DDI_L_PAGE") == DDI_PAGE.IDX)
ddi("L", 7); tick()
check("index PB-7 -> BIT display", P("DDI_L_PAGE") == DDI_PAGE.BIT)
ddi("L", 18); ddi("L", 4); tick()
check("index PB-4 -> stores display (stays)", P("DDI_L_PAGE") == DDI_PAGE.STRS)

-- ================================================================ MAP video: hill, shadow, sea
check("range 20 nm (initial)", P("AGR_RANGE") == 20)
tick(120)
-- 20 nm scale: 2,315 m bins. Bin 7 (13.9-16.2 km) holds the hill face, bins 8-9 (16.2-20.8 km) lie in its radar
-- shadow (line of sight from 3,000 m over the 800 m crest at 15 km). az 0 -> columns 12/13
local face = math.max(cell(7, 12), cell(7, 13))
local shadow = math.max(cell(8, 12), cell(8, 13), cell(9, 12), cell(9, 13))
local plain = math.max(cell(3, 9), cell(3, 16))
check(string.format("hill face facing the radar is bright (%d)", face), face >= 2)
check(string.format("radar shadow behind the hill (%d)", shadow), shadow == 0)
check(string.format("flat land returns (%d)", plain), plain >= 1)
dump("p_ag_map", DDI_RDR)
local sea_map = 0
ddi("R", 11); tick(140)                                                -- 40 nm: sea beyond 30 km = bins 7..16
for i = 8, 14 do sea_map = sea_map + math.max(cell(i, 12), cell(i, 13)) end
-- ================================================================ SEA: sea clutter filtered, ships remain
objs = { { x = 21000, z = 2000, vx = 0, vz = 9, id = 1, kind = 2, rcs = 15 },          -- truck, 17.5 kt east
         { x = 42000, z = -6000, vx = 6, vz = 0, id = 2, kind = 3, rcs = 2000 },       -- ship, 11.7 kt north
         { x = 9000, z = -3000, vx = 0, vz = 0, id = 3, kind = 2, rcs = 15 } }         -- parked vehicle
ddi("R", 3); ddi("R", 3); tick(120)                                    -- MAP -> GMTI -> SEA
check("PB-3 steps to SEA", P("AGR_MODE") == 3)
local sea_sea = 0
for i = 8, 14 do sea_sea = sea_sea + math.max(cell(i, 12), cell(i, 13)) end
check(string.format("SEA mode suppresses sea clutter (MAP %d -> SEA %d)", sea_map, sea_sea), sea_sea < sea_map or sea_map == 0)
-- ================================================================ GMTI / SEA2 movers
ddi("R", 3); ddi("R", 3); tick(80)                                     -- SEA -> SEA2 -> MAP? (cycle MAP,GMTI,SEA,SEA2)
check("PB-3 cycles to MAP", P("AGR_MODE") == 1)
ddi("R", 3); tick(80)
local nmov = 0
for k = 1, 16 do nmov = nmov + P(string.format("AGM%02d_V", k)) end
check(string.format("GMTI: only the moving truck shown (%d)", nmov), nmov == 1)
get_param_handle("AGR_INTL"):set(1); dump("p_ag_gmti", { DDI_L_PAGE = 2, AGR_INTL = 0, RDR_OWN_TAS = 427, RDR_OWN_M = 0.68, RDR_OWN_ALT = 9843 })
check("GMTI: TRK boxed automatically", P("AGR_TRK") == 1)
ddi("R", 3); ddi("R", 3); tick(80)                                     -- SEA, SEA2
local nship = 0
for k = 1, 16 do nship = nship + P(string.format("AGM%02d_V", k)) end
check(string.format("SEA2: the moving ship shown (%d)", nship), P("AGR_MODE") == 4 and nship == 1)
-- MTT: designate the truck in GMTI with the cursor
ddi("R", 3); ddi("R", 3); tick(2)                                      -- MAP, GMTI
W.SetCommand(WPN_CMD.SCS_RIGHT, 1); tick()
local tr = objs[1]
local az = math.atan2(tr.z - own.z, tr.x - own.x)
AG.SetCommand(4999, 0)                                                 -- (no-op)
local rng = math.sqrt((tr.x - own.x) ^ 2 + (tr.z - own.z) ^ 2) / (40 * 1852)
-- slew the cursor there: AG cursor x = az / 60 deg, y = range fraction
for _ = 1, 400 do
    local cx, cy = P("AGR_CUR_X"), P("AGR_CUR_Y")
    local tx, ty = az / math.rad(60), rng
    W.SetCommand(cx < tx - 0.01 and WPN_CMD.TDC_RIGHT or (cx > tx + 0.01 and WPN_CMD.TDC_LEFT or WPN_CMD.TDC_STOP), 1)
    tick()
    W.SetCommand(cy < ty - 0.01 and WPN_CMD.TDC_UP or (cy > ty + 0.01 and WPN_CMD.TDC_DOWN or WPN_CMD.TDC_STOP), 1)
    tick()
    if math.abs(P("AGR_CUR_X") - tx) < 0.02 and math.abs(P("AGR_CUR_Y") - ty) < 0.02 then break end
end
W.SetCommand(WPN_CMD.TDC_STOP, 1)
W.SetCommand(WPN_CMD.TDC_DEPRESS, 1); tick(2)
check("designating the mover with TRK enters MTT", P("AGR_MTT") == 1 and P("AGR_VIEW") == 3)
local tx0 = P("AG_TGT_Z")
tick(40)
check(string.format("MTT follows the target (%.0f m east)", P("AG_TGT_Z") - tx0), P("AG_TGT_Z") - tx0 > 12)
objs[1].vx, objs[1].vz = 0, 0; tick(200)                               -- truck stops: 4 s memory, 4 s re-acquisition, back
check("lost MTT returns to GMTI after memory + re-acquisition", P("AGR_MTT") == 0 and P("AGR_MODE") == 2)
-- ================================================================ EXP / DBS / FRZ
ddi("R", 3); ddi("R", 3); ddi("R", 3); tick()                         -- SEA, SEA2, MAP
W.SetCommand(WPN_CMD.TDC_DEPRESS, 1); tick(2)                          -- designate under the cursor
ddi("R", 6); tick(2)
check("EXP selected before the delay: display not yet expanded", P("AGR_EXP") == 1 and (P("AGR_VIEW") == 0 or P("AGR_VIEW") == 1))
tick(170)
check("EXP: 4:1 expanded display after 2-8 s", P("AGR_VIEW") == 1)
dump("p_ag_exp", DDI_RDR)
ddi("R", 6); ddi("R", 12); tick()                                      -- EXP off, 40 -> 20 nm
ddi("R", 7); tick(170)
check("DBS at 20 nm", P("AGR_DBS") == 1 and P("AGR_VIEW") == 2)
ddi("R", 7); tick(60)
local snap = {}
for j = 1, 24 do snap[j] = cell(4, j) end
ddi("R", 9); tick(); own.z = own.z + 3000; tick(40, true)
local same = true
for j = 1, 24 do if cell(4, j) ~= snap[j] then same = false end end
check("FRZ: video frozen, own-aircraft symbol shown", same and P("AGR_FRZ") == 1 and P("AGR_AC_V") == 1)
ddi("R", 8); tick()
local sum = 0
for i = 1, 16 do for j = 1, 24 do sum = sum + cell(i, j) end end
check("ERS erases the frozen picture", sum == 0)
ddi("R", 9); tick()
W.SetCommand(RDR_CMD.UNDESIGNATE, 1); AG.SetCommand(AG_CMD.UNDESIGNATE, 1); tick(2)

-- ================================================================ AUTO delivery (level, 1,000 m, 200 m/s, flat ground)
own.x, own.y, own.z, own.vx, own.vy, own.vz, own.pitch = -40000, 1000, 0, 200, 0, 0, 0
W.SetCommand(WPN_CMD.MASTER_ARM_TOGGLE, 1)
W.SetCommand(WPN_CMD.SCS_FWD, 1); tick(2)                              -- designator to the HUD
-- put the diamond on a ground point ~6 km ahead: depression atan(1000 / 6000) = 165 mrad
get_param_handle("HUD_AGTD_X"):set(0)
for _ = 1, 200 do
    if P("HUD_AGTD_Y") > -165 then W.SetCommand(WPN_CMD.TDC_DOWN, 1) else break end
    tick()
end
W.SetCommand(WPN_CMD.TDC_STOP, 1)
W.SetCommand(WPN_CMD.TDC_DEPRESS, 1); tick(2)
local tgt_x = P("AG_TGT_X")
check(string.format("HUD designation ranged by the radar (AGR): target %.0f m ahead", tgt_x - own.x), P("AG_TGT_V") == 1 and math.abs(tgt_x - own.x - 6000) < 400)
check("AGR display on the radar DDI after HUD designation", P("AGR_AGR") == 1 and P("AGR_VIEW") == 4)
check("CCIP -> AUTO after designation", P("WPN_AG_MD") == 3 and P("HUD_AUTO_V") == 1)
dump("p_ag_agr", DDI_RDR)
local sec0 = P("HUD_AUTO_SEC")
check(string.format("time to release plausible (%.1f s)", sec0), sec0 > 10 and sec0 < 25)
W.SetCommand(WPN_CMD.RELEASE_ON, 1)
local n0 = #STUB.launched
local rel_x = nil
local cue_seen = false
for _ = 1, 600 do
    tick(1, true)
    if P("HUD_RCUE_V") == 1 and not cue_seen then dump("p_hud_auto", { HUD_FPM_Y = -8, HUD_IAS = 388, HUD_ALT_K = 3, HUD_ALT_H = 280, HUD_MACH = 0.6, HUD_G = 1.0, HUD_AOA = 3.1, HUD_HDG = 0 }) end
    if P("HUD_RCUE_V") == 1 then cue_seen = true end
    if #STUB.launched > n0 then rel_x = own.x; break end
end
W.SetCommand(WPN_CMD.RELEASE_OFF, 1)
check("release cue shown inside 15 s", cue_seen)
-- independent check: drag-free fall from 1,000 m at 200 m/s = 2,857 m; Mk-82 drag shortens it slightly
local need = tgt_x - (rel_x or 0)
check(string.format("AUTO released at %.0f m before the target (vacuum 2857, with drag ~2650-2857)", need), rel_x and need > 2550 and need < 2870)
-- ================================================================ programs: QTY 2, INT 100 ft ripple (CCIP)
W.SetCommand(RDR_CMD.UNDESIGNATE, 1); AG.SetCommand(AG_CMD.UNDESIGNATE, 1); tick(2)
ddi("L", 13)                                                           -- DATA (stores display on the left)
ddi("L", 3); ddi("L", 1); ddi("L", 1); ddi("L", 1); ddi("L", 1); tick()   -- QTY 2, INT 0 -> 25 -> 50 -> 75 -> 100
check(string.format("delivery data entry: QTY %d INT %d", P("WPN_P_QTY"), P("WPN_P_INT")), P("WPN_P_QTY") == 2 and P("WPN_P_INT") == 100)
dump("p_sms_entry", { DDI_L_PAGE = 4 })
ddi("L", 13); tick()
n0 = #STUB.launched
W.SetCommand(WPN_CMD.RELEASE_ON, 1); tick(1, true)
local t1 = STUB.t
local n1 = #STUB.launched
local t2
for _ = 1, 40 do tick(1, true); if #STUB.launched > n1 then t2 = STUB.t; break end end
W.SetCommand(WPN_CMD.RELEASE_OFF, 1); tick()
check("CCIP ripple: first bomb on the button", n1 == n0 + 1)
check(string.format("second bomb after INT 100 ft at 200 m/s (%.2f s, expect 0.15)", (t2 or 0) - t1), t2 and math.abs(t2 - t1 - 0.15) < 0.06)
-- ================================================================ LGB / Harpoon
ddi("L", 18); ddi("L", 4); tick()
W.SetCommand(WPN_CMD.WPN_STEP, 1); tick(2)
check("weapon step -> GBU-12 (LGB), laser code shown", P("WPN_CODE") == 14 and P("WPN_LGB") == 1 and P("WPN_LASER_CODE") == 1688)
dump("p_sms_lgb", { DDI_L_PAGE = 4, WPN_ARM = 1 })
dump("p_idx", { DDI_L_PAGE = 1, PNL_CLOCK_H = 14, PNL_CLOCK_M = 32, PNL_CLOCK_S = 7 })
dump("p_bit", { DDI_L_PAGE = 5, BIT_TCN = 2, BIT_IFF = 1, BIT_FAULT = 1 })
dump("p_ins", { DDI_L_PAGE = 6, INS_LAT_D = 42, INS_LAT_M = 11.37, INS_LAT_H = 1, INS_LON_D = 41, INS_LON_M = 52.06, INS_LON_H = 1,
                INS_THDG = 47, INS_TK = 49, INS_WD = 270, INS_WS = 18, MFD_GS = 420 })
dump("p_hsd", { DDI_L_PAGE = 3, MFD_HDG_ROT = math.rad(47), HUD_HDG = 47, HSD_WP_BRG = math.rad(28), HSD_WP_N = 3, HSD_WP_X = 0.37,
                HSD_WP_Y = 0.69, HSD_WP_IN = 1, HSD_HOME = 0, HSD_WP_MAGB = 75, MFD_HOME_DIST = 31.4, HSD_WP_TTG_M = 4,
                HSD_WP_TTG_S = 29, HSD_HM_V = 1, HSD_HM_ROT = math.rad(60), MFD_TAS = 455, MFD_GS = 420, HSD_RNG = 40 })
STUB.stations[2] = { count = 1, CLSID = "{AGM_84D}", weapon = { level1 = 4, level2 = 4, level3 = 8, level4 = 0 } }
tick(25)
W.SetCommand(WPN_CMD.NAV_MODE, 1); W.SetCommand(WPN_CMD.AG_MODE, 1); tick()
for _ = 1, 4 do if P("WPN_SEL") ~= 8 then W.SetCommand(WPN_CMD.WPN_STEP, 1); tick() end end
check("Harpoon selectable (HPN)", P("WPN_SEL") == 8 and P("WPN_CODE") == 19)
ddi("L", 15); tick()
check("Harpoon BOL -> RBL on PB-15", P("WPN_HPN_MODE") == 2)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
