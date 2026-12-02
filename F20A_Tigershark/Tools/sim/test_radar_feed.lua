-- End-to-end: Scripts/F20A_RadarExport.lua (Export env, stubbed LoGet* API) -> RADAR/apg67_ctl.lua.
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
local NM = 1852
STUB.sensor = { getPitch = function() return 0 end, getHeading = function() return 0 end,
    getBarometricAltitude = function() return 6000 end, getTrueAirSpeed = function() return 250 end,
    getMachNumber = function() return 0.8 end, getWOW_LeftMainLandingGear = function() return 0 end }
dofile("Cockpit/Scripts/RADAR/apg67_ctl.lua")
local ctl_SetCommand, ctl_update = SetCommand, update
-- ---- Export environment stub: own ship at 6,000 m heading north; world objects in front
local mtime = 0
local OBJ = {}
local terrain_h = 0
function LoGetSelfData() return { Name = "F20A", UnitName = "me", CoalitionID = 2, Heading = 0, Pitch = 0, Bank = 0,
                                  Position = { x = 0, y = 6000, z = 0 } } end
function LoGetVectorVelocity() return { x = 250, y = 0, z = 0 } end
function LoGetModelTime() return mtime end
function LoGetWorldObjects() return OBJ end
function LoGetAltitude(x, z) return terrain_h(x, z) end
function GetDevice(id) assert(id == 4); return { SetCommand = function(_, c, v) ctl_SetCommand(c, v) end } end
dofile("Scripts/F20A_RadarExport.lua")
local function P(n) return get_param_handle(n):get() end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
local function obj(id, name, coal, x, y, z, vx) OBJ[id] = { Name = name, UnitName = "u" .. id, CoalitionID = coal,
    Type = { level1 = 1 }, Position = { x = x, y = y, z = z }, vx = vx or 0 } end
local function step(sec)
    for _ = 1, math.floor(sec / 0.05) do
        mtime = mtime + 0.05
        for _, o in pairs(OBJ) do o.Position.x = o.Position.x + o.vx * 0.05 end
        LuaExportAfterNextFrame()
        ctl_update()
    end
end
terrain_h = function() return 0 end
math.randomseed(3)
ctl_SetCommand(RDR_CMD.POWER_CYCLE, 1); ctl_SetCommand(RDR_CMD.POWER_CYCLE, 1)
step(151)
ctl_SetCommand(104, 1); step(0.1)                   -- 80 nm scale
-- B-52 (100 m^2) at 70 nm and F-16 (1.2 m^2) at 70 nm, both level, head-on
obj(101, "B-52H", 1, 70 * NM, 6000, 0, -200)
obj(102, "F-16C_50", 1, 70 * NM, 6000, 2000, -200)
step(17)                                            -- two 8 s frames
local slot_b, slot_f
for k = 1, 15 do
    if P(string.format("RDR_C%02d_V", k)) == 1 then
        local y = P(string.format("RDR_C%02d_Y", k))
        if y > 0 then slot_b = slot_b or k end
    end
end
local shown = 0
for k = 1, 15 do shown = shown + P(string.format("RDR_C%02d_V", k)) end
check("feed active: one contact shown at ~70 nm (B-52 only; F-16 RCS 1.2 m^2 detection ~32 nm)", shown == 1)
-- terrain masking: a ridge between us and a target 20 nm ahead at low level
OBJ = {}
obj(201, "MiG-29S", 1, 20 * NM, 300, 0, -150)
terrain_h = function(x, z) if x > 9 * NM and x < 11 * NM then return 5000 end return 0 end
step(17)
shown = 0; for k = 1, 15 do shown = shown + P(string.format("RDR_C%02d_V", k)) end
check("terrain-masked target is not detected", shown == 0)
terrain_h = function() return 0 end
-- target is now ~10 deg below the horizon: tilt the antenna down 6 deg (antenna elevation control)
ctl_SetCommand(RDR_CMD.ELEV_DOWN, 1); step(0.2); ctl_SetCommand(RDR_CMD.ELEV_STOP, 1)
step(17)
shown = 0; for k = 1, 15 do shown = shown + P(string.format("RDR_C%02d_V", k)) end
check("same target with the ridge removed is detected (look-down, 150 m/s closing doppler)", shown == 1)
-- beaming look-down target (no doppler vs ground) disappears into the notch
OBJ = {}
obj(301, "MiG-29S", 1, 15 * NM, 300, 0, 0)
step(17)
shown = 0; for k = 1, 15 do shown = shown + P(string.format("RDR_C%02d_V", k)) end
check("look-down target with zero ground doppler is in the notch", shown == 0)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
