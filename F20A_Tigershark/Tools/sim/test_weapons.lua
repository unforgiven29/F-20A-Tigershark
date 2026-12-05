-- Offline test of Cockpit/Scripts/Systems/weapons.lua against the stub weapon system.
-- run from the module root:  lua5.1 Tools/sim/test_weapons.lua
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
local AAM = { level1 = 4, level2 = 4, level3 = 7, level4 = 0 }
local BOMB = { level1 = 4, level2 = 5, level3 = 9, level4 = 0 }
local TANK = { level1 = 1, level2 = 3, level3 = 43, level4 = 0 }
STUB.stations[0] = { count = 1, CLSID = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}", weapon = AAM }   -- st 1 AIM-9P
STUB.stations[1] = { count = 1, CLSID = "{8D399DDA-FF81-4F14-904D-099B34FE7918}", weapon = AAM }   -- st 2 AIM-7M
STUB.stations[2] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 3 Mk-82
STUB.stations[3] = { count = 1, CLSID = "{0395076D-2F77-4420-9D33-087A4398130B}", weapon = TANK }  -- st 4 tank
STUB.stations[4] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 5 Mk-82
STUB.stations[5] = { count = 1, CLSID = "{8D399DDA-FF81-4F14-904D-099B34FE7918}", weapon = AAM }   -- st 6 AIM-7M
STUB.stations[6] = { count = 1, CLSID = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}", weapon = AAM }   -- st 7 AIM-9P
dofile("Cockpit/Scripts/Systems/weapons.lua")
post_initialize()
local AGR = STUB_LOAD_DEVICE(8, "Cockpit/Scripts/RADAR/apg67_ag.lua")      -- A/G radar: HUD designation ranging
local fails = 0
local function P(n) return get_param_handle(n):get() end
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
local function tick(n) for _ = 1, (n or 1) do STUB.t = (STUB.t or 0) + 0.05; update(); AGR.update() end end
tick(25)
check("station types: 1=AIM9 2=AIM7 3=bomb 4=tank", P("WPN_ST1_TYPE") == 1 and P("WPN_ST2_TYPE") == 2 and P("WPN_ST3_TYPE") == 3 and P("WPN_ST4_TYPE") == 5)
check("counts AIM-9 2, AIM-7 2", P("WPN_N_AIM9") == 2 and P("WPN_N_AIM7") == 2)
-- A/A missile DOWN: AIM-9, radar RWS 20
SetCommand(WPN_CMD.AA_SRM, 1); tick()
check("AA_SRM selects AIM-9 station 1, master A/A", P("WPN_SEL") == 2 and P("WPN_STATION") == 1 and P("WPN_MASTER") == 1)
check("AA_SRM requests radar RWS 20 nm", P("RDR_REQ") == 2)
SetCommand(WPN_CMD.TRIGGER_ON, 1); tick()
check("SAFE: trigger does not launch", #STUB.launched == 0)
SetCommand(WPN_CMD.TRIGGER_OFF, 1)
SetCommand(WPN_CMD.MASTER_ARM_TOGGLE, 1); tick()
SetCommand(WPN_CMD.TRIGGER_ON, 1); SetCommand(WPN_CMD.TRIGGER_OFF, 1); tick()
check("ARM: AIM-9 launched from station 1", STUB.launched[1] == 0)
check("next AIM-9 is station 7", P("WPN_STATION") == 7)
-- AIM-7: inhibited without STT
SetCommand(WPN_CMD.AA_MRM, 1); tick()
check("AA_MRM selects AIM-7 station 2 (no AIM-7 on 3/5)", P("WPN_SEL") == 3 and P("WPN_STATION") == 2)
check("AA_MRM requests RWS 40 nm", P("RDR_REQ") == 3)
SetCommand(WPN_CMD.TRIGGER_ON, 1); SetCommand(WPN_CMD.TRIGGER_OFF, 1); tick()
check("AIM-7 without radar lock is inhibited", #STUB.launched == 1 and P("WPN_INHIBIT") == 1)
get_param_handle("RDR_STT_V"):set(1); get_param_handle("RDR_STT_RNG"):set(12); get_param_handle("RDR_STT_VC"):set(400)
get_param_handle("RADAR_MODE"):set(3); get_param_handle("RADAR_STT_RANGE"):set(12 * 1852)   -- AIM-7 is semi-active: DCS must be in STT (RADAR_MODE 3)
tick()
check("AIM-7 shoot cue with STT at 12 nm, 400 kt closure (rmax 14 nm)", P("WPN_SHOOT") == 1)
SetCommand(WPN_CMD.TRIGGER_ON, 1); SetCommand(WPN_CMD.TRIGGER_OFF, 1); tick()
check("AIM-7 launched from station 2 with STT", STUB.launched[2] == 1)
check("next AIM-7 station 6", P("WPN_STATION") == 6)
-- guns
SetCommand(WPN_CMD.AA_GUN, 1); tick()
check("AA_GUN requests AUTO ACQ", P("RDR_REQ") == 1 and P("WPN_SEL") == 1)
STUB.actions = {}
SetCommand(WPN_CMD.TRIGGER_ON, 1); tick(20)
check("gun fires (iCommandPlaneFire dispatched)", STUB.actions[1] == 84)
check("rounds count down (1 s burst ~25 rds/gun)", P("WPN_GUN_L") < 260 and P("WPN_GUN_L") > 250)
SetCommand(WPN_CMD.TRIGGER_OFF, 1); tick()
check("gun stops (FireOff)", STUB.actions[#STUB.actions] == 85)
-- A/G
SetCommand(WPN_CMD.AG_MODE, 1); tick()
check("A/G: Mk-82 first priority, station 3 (no bomb on 2)", P("WPN_MASTER") == 2 and P("WPN_SEL") == 4 and P("WPN_STATION") == 3)
SetCommand(WPN_CMD.AG_MODE, 1); tick()
check("A/G mode select steps to the next same-weapon station 5", P("WPN_STATION") == 5)
SetCommand(WPN_CMD.RELEASE_ON, 1); SetCommand(WPN_CMD.RELEASE_OFF, 1); tick()
check("release drops station 5", STUB.launched[3] == 4)
SetCommand(WPN_CMD.EMER_JETTISON, 1)
check("emergency jettison", STUB.jettisoned)
-- ---- A/G: Mavericks, rockets, weapon cycling, HUD designation, CCIP
local MAV = { level1 = 4, level2 = 4, level3 = 8, level4 = 0 }
local RKT = { level1 = 4, level2 = 7, level3 = 33, level4 = 0 }
STUB.stations[1] = { count = 1, CLSID = "LAU_117_AGM_65B", weapon = MAV }            -- st 2
STUB.stations[5] = { count = 1, CLSID = "LAU_117_AGM_65B", weapon = MAV }            -- st 6
STUB.stations[2] = { count = 7, CLSID = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}", weapon = RKT }   -- st 3
STUB.stations[4] = { count = 1, CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}", weapon = BOMB }  -- st 5
local new_sensor = { getHeading = function() return 0 end, getPitch = function() return -0.35 end, getRoll = function() return 0 end,
                getRadarAltitude = function() return 1000 end, getBarometricAltitude = function() return 1000 end,
                getSelfVelocity = function() return 200, -70, 0 end, getAngleOfSlide = function() return 0 end,
                getTrueAirSpeed = function() return 212 end }
for k, v in pairs(new_sensor) do STUB.base[k] = v end
SetCommand(WPN_CMD.NAV_MODE, 1); tick(25)
check("station 2 classified as AGM-65", P("WPN_ST2_TYPE") == 7 and P("WPN_N_MAV") == 2)
SetCommand(WPN_CMD.AG_MODE, 1); tick()
check("A/G entry: bombs first priority (station 5)", P("WPN_SEL") == 4 and P("WPN_STATION") == 5)
SetCommand(WPN_CMD.WPN_STEP, 1); tick()
check("weapon step -> rockets", P("WPN_SEL") == 5 and P("WPN_STATION") == 3)
SetCommand(WPN_CMD.WPN_STEP, 1); tick()
check("weapon step -> Maverick, inboard-first order 3,5,2,6 -> station 2", P("WPN_SEL") == 6 and P("WPN_STATION") == 2)
local n0 = #STUB.launched
SetCommand(WPN_CMD.RELEASE_ON, 1); SetCommand(WPN_CMD.RELEASE_OFF, 1); tick()
check("Maverick launched on weapon release", #STUB.launched == n0 + 1 and STUB.launched[#STUB.launched] == 1)
SetCommand(WPN_CMD.WPN_STEP, 1); tick()
check("weapon step wraps to bombs", P("WPN_SEL") == 4)
check("CCIP solution valid in a 20 deg dive at 1,000 m", P("HUD_CCIP_V") == 1)
-- bomb from 1000 m AGL, 200 m/s horizontal, 70 m/s descent: t = 8.83 s, dx = 1766 m, depression 29.5 deg,
-- pitch -20 deg -> pipper (29.5 - 20) deg = 165 mrad below the boresight
-- with Mk-82 low-drag ballistics the bomb falls short of the vacuum point: pipper a few mrad lower
check(string.format("CCIP elevation -165 mrad vacuum, lower with drag (%.0f)", P("HUD_CCIP_Y")), P("HUD_CCIP_Y") < -165 and P("HUD_CCIP_Y") > -185)
SetCommand(WPN_CMD.SCS_FWD, 1); tick()
check("sensor control FWD in A/G: designator to HUD", P("WPN_TDC") == 1 and P("HUD_AGTD_V") == 1)
SetCommand(WPN_CMD.TDC_RIGHT, 1); tick(20); SetCommand(WPN_CMD.TDC_STOP, 1)
local x1 = P("HUD_AGTD_X")
check("TDC slews the HUD diamond", x1 > 50)
SetCommand(WPN_CMD.TDC_DEPRESS, 1); tick(2)          -- radar ranges the diamond LOS, weapons projects it back
check("TDC depress designates (stabilised)", P("HUD_AGTD_DES") == 1 and math.abs(P("HUD_AGTD_X") - x1) < 1)
SetCommand(RDR_CMD.UNDESIGNATE, 1); tick(2)
check("undesignate clears the A/G target", P("HUD_AGTD_DES") == 0)
-- ---- countermeasures
local c0, f0 = STUB.chaff, STUB.flare
SetCommand(CMS_CMD.PROG, 1); SetCommand(CMS_CMD.PROG, 1); tick()        -- program 3: chaff 2 x 4 salvos, flare 2
check("program 3 selected", P("CMS_PROG") == 3)
SetCommand(CMS_CMD.FLARE, 1); tick(20)
check("flare program drops 2 flares", f0 - STUB.flare == 2 and P("CMS_FLARE_N") == STUB.flare)
SetCommand(CMS_CMD.CHAFF, 1); tick(60)
check("chaff program drops 8 cartridges over ~1.6 s", c0 - STUB.chaff == 8)
local l, r = 0, 0
for _, d in ipairs(STUB.drops) do if d[2] == 0 then l = l + 1 else r = r + 1 end end
check("dispensers alternate left/right", math.abs(l - r) <= 1)
SetCommand(CMS_CMD.CHAFF, 1); tick(3); SetCommand(CMS_CMD.STOP, 1); local cs = STUB.chaff; tick(40)
check("STOP cancels the running program", STUB.chaff == cs)
print(fails .. " failure(s)")
os.exit(fails == 0 and 0 or 1)
