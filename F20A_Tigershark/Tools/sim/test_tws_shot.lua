-- Offline test: AIM-120 launched from TWS (Systems/weapons.lua + RADAR/apg67_ctl.lua). DCS guides an AIM-120 only from
-- its own radar (devices.RADAR) track, so the TWS shot locks that radar onto the priority-1 target in the background,
-- launches, then keeps the lock as a mid-course datalink until the missile goes active (~10 nm out, 40 s cap) and
-- releases it - while the APG-67 display stays in TWS.
-- run from the module root:  lua5.1 Tools/sim/test_tws_shot.lua
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
local AAM = { level1 = 4, level2 = 4, level3 = 7, level4 = 0 }
STUB.stations[1] = { count = 1, CLSID = "{LAU-115 - AIM-120C}", weapon = AAM }    -- st 2 AIM-120C
STUB.stations[5] = { count = 1, CLSID = "{LAU-115 - AIM-7M}", weapon = AAM }      -- st 6 AIM-7M
STUB.sensor = { getPitch = function() return 0 end, getHeading = function() return 0 end, getRoll = function() return 0 end,
    getBarometricAltitude = function() return 6000 end, getTrueAirSpeed = function() return 250 end,
    getMachNumber = function() return 0.8 end, getWOW_LeftMainLandingGear = function() return 0 end }
local RC = STUB_LOAD_DEVICE(4, "Cockpit/Scripts/RADAR/apg67_ctl.lua")
local W = STUB_LOAD_DEVICE(6, "Cockpit/Scripts/Systems/weapons.lua")
-- fake DCS avSimpleRadar (devices.RADAR = 3): its lock command toggles a track at the TDC range
local native_cmds = 0
-- DCS TDC cursor: slewed by the radar's own left/right/up/down commands (88/89/90/91, held while re-sent, stopped by 235).
-- Rates are ESTIMATES. Without this the Lua side could never align the cursor and the lock never formed.
local cur = { az = 0, dir_x = 0, dir_y = 0, age_x = 9, age_y = 9 }
local function cursor_cmd(c)
    if c == 88 then cur.dir_x, cur.age_x = -1, 0
    elseif c == 89 then cur.dir_x, cur.age_x = 1, 0
    elseif c == 90 then cur.dir_y, cur.age_y = 1, 0
    elseif c == 91 then cur.dir_y, cur.age_y = -1, 0
    elseif c == 235 then cur.dir_x, cur.dir_y = 0, 0 end
end
function cursor_step()
    -- DCS model (matches dcs.log): while RADAR_MODE is 3 (STT) the track range follows the target; a drop sets RADAR_MODE
    -- to 2 and leaves RADAR_STT_RANGE at its last value. Modelled drop: the cursor leaves the azimuth gate (+/-3 deg).
    -- The log also showed DCS holding a track ~23 km from the cursor, so there is no range gate here.
    if (get_param_handle("RADAR_MODE"):get() or 0) == 3 then
        if math.abs(cur.az - 0.02) > 3 * math.pi / 180 then
            get_param_handle("RADAR_MODE"):set(2); lock_drops = (lock_drops or 0) + 1
        else
            get_param_handle("RADAR_STT_RANGE"):set(get_param_handle("RADAR_CONTACT_01_RANGE"):get() or 0)
        end
    end
    cur.age_x = cur.age_x + 0.05; cur.age_y = cur.age_y + 0.05
    if cur.age_x > 0.3 then cur.dir_x = 0 end
    if cur.age_y > 0.3 then cur.dir_y = 0 end
    if cur.dir_x ~= 0 then cur.az = cur.az + cur.dir_x * 3 * math.pi / 180 * 0.05; get_param_handle("RADAR_TDC_AZIMUTH"):set(cur.az) end
    if cur.dir_y ~= 0 then
        local r = (get_param_handle("RADAR_TDC_RANGE"):get() or 0) + cur.dir_y * 2000 * 0.05
        get_param_handle("RADAR_TDC_RANGE"):set(math.max(0, r))
    end
end
STUB.devices[3] = { SetCommand = function(c, v)
    cursor_cmd(c)
    if c == 509 then   -- the radar's lock command is the Target Lock press (509); 510 is its release (not toggled here)
        native_cmds = native_cmds + 1
        if (get_param_handle("RADAR_MODE"):get() or 0) == 3 then get_param_handle("RADAR_MODE"):set(1)      -- press on a lock: release it
        else get_param_handle("RADAR_MODE"):set(3); get_param_handle("RADAR_STT_RANGE"):set(get_param_handle("RADAR_CONTACT_01_RANGE"):get() or 0) end
    end
end }
local function P(n) return get_param_handle(n):get() or 0 end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
local function tick(n) for _ = 1, (n or 1) do cursor_step(); RC.update(); W.update() end end
-- one fighter 15 nm ahead, closing (avSimpleRadar contact slot 1; fallback contact path)
local function contact(r) get_param_handle("RADAR_CONTACT_01_RANGE"):set(r); get_param_handle("RADAR_CONTACT_01_AZIMUTH"):set(0.02)
    get_param_handle("RADAR_CONTACT_01_ELEVATION"):set(0); get_param_handle("RADAR_CONTACT_01_FRIENDLY"):set(0) end
W.post_initialize(); RC.post_initialize()
RC.SetCommand(RDR_CMD.POWER_CYCLE, 1); RC.SetCommand(RDR_CMD.POWER_CYCLE, 1)
local r = 15 * 1852
for _ = 1, 3100 do contact(r); tick() end                              -- 155 s warm-up; target holds 15 nm (closing it here would run it past zero range)
RC.SetCommand(RDR_CMD.MODE_TWS, 1)
for _ = 1, 400 do r = r - 10; contact(r); tick() end                  -- TWS frames build the track file
check("TWS with a priority-1 track", P("RDR_MODE") == 4 and P("RDR_P1_V") == 1)
W.SetCommand(WPN_CMD.MASTER_ARM_SET, 1); W.SetCommand(WPN_CMD.AA_MRM, 1); tick()
check("FORWARD: AIM-120 selected (HUD AM)", P("WPN_SEL") == 3 and P("WPN_SEL_120") == 1 and P("WPN_STATION") == 2)
RC.SetCommand(RDR_CMD.MODE_TWS, 1); for _ = 1, 200 do r = r - 10; contact(r); tick() end   -- (weapon select asked for RWS 40)
check("back in TWS before the shot", P("RDR_MODE") == 4 and P("RDR_P1_V") == 1)
local launched0 = #STUB.launched
W.SetCommand(WPN_CMD.TRIGGER_ON, 1); W.SetCommand(WPN_CMD.TRIGGER_OFF, 0)
local fired_at = nil
for k = 1, 300 do r = r - 10; contact(r); tick(); if not fired_at and #STUB.launched > launched0 then fired_at = k end end
check(string.format("AIM-120 launched from TWS (after %s frames)", tostring(fired_at)), fired_at ~= nil and STUB.launched[launched0 + 1] == 1)
check("DCS radar was locked for the launch", native_cmds >= 1)
check("DCS lock never dropped by the cursor during the datalink", (lock_drops or 0) == 0)
check("APG-67 display stays in TWS (no STT)", P("RDR_MODE") == 4)
-- mid-course datalink: the lock on P1 is held until the missile goes active (or the 40 s cap), then released
check("datalink flag follows the held DCS lock", (P("RDR_DATALINK") > 0.5) == (P("RADAR_MODE") == 3))
for _ = 1, 1000 do r = r - 10; contact(r); tick() end                  -- 50 s later (> DATALINK_MAX_S)
check("DCS radar released after the datalink ends", P("RADAR_MODE") ~= 3 and P("RDR_DATALINK") == 0)
check("no NO TRK cue on a good shot", P("WPN_INHIBIT") == 0)
-- AIM-7 in TWS: still needs STT
W.SetCommand(WPN_CMD.WPN_STEP, 1); tick()
check("step to the AIM-7 (st 6)", P("WPN_STATION") == 6 and P("WPN_SEL_120") == 0)
local l1 = #STUB.launched
W.SetCommand(WPN_CMD.TRIGGER_ON, 1); W.SetCommand(WPN_CMD.TRIGGER_OFF, 0); for _ = 1, 40 do r = r - 10; contact(r); tick() end
check("AIM-7 is NOT launched from TWS (semi-active: needs STT)", #STUB.launched == l1)
print(fails .. " failure(s)")
