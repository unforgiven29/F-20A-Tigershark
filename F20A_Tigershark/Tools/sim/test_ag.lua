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
local MV = STUB_LOAD_DEVICE(10, "Cockpit/Scripts/Systems/maverick.lua")
W.post_initialize()
local objs = {}
local function feed()
    AG.SetCommand(4650, #objs)
    for k, o in ipairs(objs) do
        AG.SetCommand(4651, k)
        for i, v in ipairs({ o.x, 0, o.z, o.vx, o.vz, o.id, o.kind, o.rcs }) do AG.SetCommand(4652 + i - 1, v) end
    end
    AG.SetCommand(4669, #objs)
    MV.SetCommand(4650, #objs)
    for k, o in ipairs(objs) do
        MV.SetCommand(4651, k)
        for i, v in ipairs({ o.x, 0, o.z, o.vx, o.vz, o.id, o.kind, o.rcs }) do MV.SetCommand(4652 + i - 1, v) end
    end
    MV.SetCommand(4669, #objs)
end
local function tick(n, fly)
    for _ = 1, (n or 1) do
        STUB.t = (STUB.t or 0) + 0.05
        if fly then own.x = own.x + own.vx * 0.05; own.y = own.y + own.vy * 0.05; own.z = own.z + own.vz * 0.05 end
        for _, o in ipairs(objs) do o.x = o.x + o.vx * 0.05; o.z = o.z + o.vz * 0.05 end
        feed(); W.update(); AG.update(); D.update(); MV.update()
    end
end
-- a DDI button press as a clickable sends it: press (1) then release (0)
local function ddi(side, pb) local c = (side == "L" and DDI_L_PB0 or DDI_R_PB0) + pb; D.SetCommand(c, 1); D.SetCommand(c, 0) end
local function cell(i, j) return P(AGV_KEY(i, j)) / AGV_GAIN end   -- undo the display brightness scale
local NRV, NAV = AG.NR, AG.NA
-- strongest / mean video over a ground-range interval (m) and azimuth interval (deg) of the PPI
local function area(r0, r1, a0, a1)
    local sc = P("AGR_RANGE") * 1852
    local mx, sum, n = 0, 0, 0
    for i = 1, NRV do
        local r = (i - 0.5) / NRV * sc
        if r >= r0 and r <= r1 then
            for j = 1, NAV do
                local a = ((j - 0.5) / NAV * 2 - 1) * 60
                if a >= a0 and a <= a1 then local v = cell(i, j); mx = math.max(mx, v); sum = sum + v; n = n + 1 end
            end
        end
    end
    return mx, sum / math.max(n, 1)
end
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
-- the automatic stores display is disabled (Systems/ddi.lua DDI_AUTO_STORES): select it from the index display
check("A/G mode: left DDI does NOT switch by itself", P("DDI_L_PAGE") == DDI_PAGE.HSD)
ddi("L", 18); tick(); ddi("L", 4); tick()
check("A/G priorities: 82GP and GB12 at PB-6 / PB-7", (P("WPN_PRI1") == 5 and P("WPN_PRI2") == 14) or (P("WPN_PRI1") == 14 and P("WPN_PRI2") == 5))
ddi("L", P("WPN_PRI1") == 5 and 6 or 7); tick()                         -- select 82GP on the stores display
check("stores display PB selects the Mk-82 (82GP)", P("WPN_CODE") == 5 and P("WPN_SEL") == 4)
tick(90)
check("stores display selected from the index stays up", P("DDI_L_PAGE") == DDI_PAGE.STRS)
ddi("L", 18); tick()
check("PB-18 IDX -> index display", P("DDI_L_PAGE") == DDI_PAGE.IDX)
ddi("L", 7); tick()
check("index PB-7 -> BIT display", P("DDI_L_PAGE") == DDI_PAGE.BIT)
ddi("L", 18); ddi("L", 4); tick()
check("index PB-4 -> stores display (stays)", P("DDI_L_PAGE") == DDI_PAGE.STRS)

-- ================================================================ MAP video: hill, shadow, sea
check("range 20 nm (initial)", P("AGR_RANGE") == 20)
tick(120)
-- hill face 13-14.8 km dead ahead; radar shadow 16.5-20 km (line of sight from 3,000 m over the 800 m crest at
-- 15 km); flat land 6-9 km off to the side
local face = area(13000, 14800, -3, 3)
local _, shadow = area(16500, 20000, -2, 2)
local _, plain = area(6000, 9000, -40, -20)
check(string.format("hill face facing the radar is bright (%.2f)", face), face > 0.75)
check(string.format("radar shadow behind the hill (mean %.2f)", shadow), shadow < 0.05)
check(string.format("flat land returns, dimmer than the face (mean %.2f)", plain), plain > 0.15 and plain < face)
local cols, edge = 0, 0                 -- picture continuity: neighbouring azimuth cells differ little on flat land
for i = 8, 20 do for j = 10, 20 do cols = cols + 1; edge = edge + math.abs(cell(i, j) - cell(i, j + 1)) end end
check(string.format("continuous video, mean neighbour step %.2f (no blocks)", edge / cols), edge / cols < 0.2)
dump("p_ag_map", DDI_RDR)
local sea_map = 0
ddi("R", 11); tick(140)                                                -- 40 nm: sea beyond 30 km = bins 7..16
sea_map = select(2, area(33000, 60000, -5, 5))
-- ================================================================ SEA: sea clutter filtered, ships remain
-- truck 17.5 kt heading south-east, i.e. with a closing (radial) component: GMTI sees only line-of-sight speed
objs = { { x = 21000, z = 2000, vx = -8, vz = 4, id = 1, kind = 2, rcs = 15 },
         { x = 42000, z = -6000, vx = 6, vz = 0, id = 2, kind = 3, rcs = 2000 },       -- ship, 11.7 kt north
         { x = 9000, z = -3000, vx = 0, vz = 0, id = 3, kind = 2, rcs = 15 } }         -- parked vehicle
ddi("R", 3); ddi("R", 3); tick(120)                                    -- MAP -> GMTI -> SEA
check("PB-3 steps to SEA", P("AGR_MODE") == 3)
local sea_sea = 0
sea_sea = select(2, area(33000, 60000, -5, 5))
check(string.format("SEA mode suppresses sea clutter (MAP %.2f -> SEA %.2f)", sea_map, sea_sea), sea_map > 0.1 and sea_sea < 0.3 * sea_map)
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
local tx0, tn0 = P("AG_TGT_Z"), P("AG_TGT_X")
tick(40)
local moved = math.sqrt((P("AG_TGT_Z") - tx0) ^ 2 + (P("AG_TGT_X") - tn0) ^ 2)
check(string.format("MTT follows the target (%.0f m)", moved), moved > 12)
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
for j = 1, NAV do snap[j] = cell(12, j) end
ddi("R", 9); tick(); own.z = own.z + 3000; tick(40, true)
local same = true
for j = 1, NAV do if cell(12, j) ~= snap[j] then same = false end end
check("FRZ: video frozen, own-aircraft symbol shown", same and P("AGR_FRZ") == 1 and P("AGR_AC_V") == 1)
ddi("R", 8); tick()
local sum = 0
for i = 1, NRV do for j = 1, NAV do sum = sum + cell(i, j) end end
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
-- ================================================================ Maverick seeker / MAV display
STUB.stations[1] = { count = 1, CLSID = "LAU_117_AGM_65B", weapon = { level1 = 4, level2 = 4, level3 = 8, level4 = 0 } }
own.x, own.y, own.z, own.vx, own.vy, own.vz, own.pitch = -40000, 1500, 0, 0.01, 0, 0, -0.1
objs = { { x = -32000, z = 300, vx = 0, vz = 6, id = 7, kind = 2, rcs = 15 } }   -- truck 8 km ahead, moving east
W.SetCommand(RDR_CMD.UNDESIGNATE, 1); AG.SetCommand(AG_CMD.UNDESIGNATE, 1); tick(25)
for _ = 1, 6 do if P("WPN_SEL") ~= 6 then W.SetCommand(WPN_CMD.WPN_STEP, 1); tick() end end
check("Maverick selected", P("WPN_SEL") == 6)
ddi("L", 18); ddi("L", 3); tick(2)                                    -- left DDI -> HSD, then MAV appears
W.SetCommand(WPN_CMD.NAV_MODE, 1); tick(); W.SetCommand(WPN_CMD.AG_MODE, 1); tick()
for _ = 1, 6 do if P("WPN_SEL") ~= 6 then W.SetCommand(WPN_CMD.WPN_STEP, 1); tick() end end
tick(90)
check("MAV display on the left DDI after selection", P("DDI_L_PAGE") == DDI_PAGE.MAV or P("DDI_L_PAGE") == DDI_PAGE.STRS)
tick(70)
check("MAV display, seeker ready after the gyro run-up, BORE", P("DDI_L_PAGE") == DDI_PAGE.MAV and P("MAV_READY") == 1 and P("MAV_MODE") == 1)
W.SetCommand(WPN_CMD.SCS_LEFT, 1); W.SetCommand(WPN_CMD.CAGE_TOGGLE, 1); tick()
-- slew the seeker onto the truck (az / el in mrad on the HUD cue)
local tr = objs[1]
local function tgt_mrad()
    local dx, dz = tr.x - own.x, tr.z - own.z
    local f = dx * math.cos(own.pitch) + (0 - own.y) * math.sin(own.pitch)
    local u = -dx * math.sin(own.pitch) + (0 - own.y) * math.cos(own.pitch)
    return math.atan(dz / f) * 1000, math.atan(u / f) * 1000
end
for _ = 1, 600 do
    local ta, te = tgt_mrad()
    local ax, ay = P("HUD_MAV_X"), P("HUD_MAV_Y")
    if math.abs(ax - ta) < 4 and math.abs(ay - te) < 4 then break end
    W.SetCommand(math.abs(ax - ta) >= 4 and (ax < ta and WPN_CMD.TDC_RIGHT or WPN_CMD.TDC_LEFT) or (ay < te and WPN_CMD.TDC_UP or WPN_CMD.TDC_DOWN), 1)
    tick()
end
W.SetCommand(WPN_CMD.TDC_STOP, 1)
W.SetCommand(WPN_CMD.TDC_DEPRESS, 1); tick(2)
check("TDC depress: contrast lock on the truck (TRACK)", P("MAV_MODE") == 3 and P("MAV_TRACK") == 1)
local a0 = P("HUD_MAV_X")
tick(60)
check(string.format("seeker follows the moving truck (%.1f mrad)", P("HUD_MAV_X") - a0), P("HUD_MAV_X") - a0 > 2)
local c = P("MAVV_16_16") + P("MAVV_17_17") + P("MAVV_16_17") + P("MAVV_17_16")
local e = P("MAVV_03_03") + P("MAVV_03_30") + P("MAVV_30_03") + P("MAVV_30_30")
check(string.format("TV video: tracked vehicle dark against the ground (centre %.2f, edges %.2f)", c / 4, e / 4), c < e)
check(string.format("range to the track %.1f nm, IN RNG", P("MAV_RNG")), P("MAV_INRNG") == 1 and math.abs(P("MAV_RNG") - 4.4) < 0.4)
W.SetCommand(WPN_CMD.MASTER_ARM_TOGGLE, 1); tick()
dump("p_mav", { DDI_L_PAGE = 7, WPN_ARM = 1 })
W.SetCommand(RDR_CMD.UNDESIGNATE, 1); tick(2)
check("undesignate breaks the Maverick track", P("MAV_TRACK") == 0)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
