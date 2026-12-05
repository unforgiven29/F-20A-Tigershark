-- AN/APG-67(V) radar controller (F-20A), implemented from NTM 1F-20A-1 (15 Jan 1984) pp 1-101..1-120.
-- Target detection comes from ED's avSimpleRadar (RADAR/apg67.lua), which publishes
-- RADAR_CONTACT_NN_{RANGE,AZIMUTH,ELEVATION,FRIENDLY,VX,VZ}. This device implements the APG-67 behaviour
-- and drives the DDI radar page (MFD/pg_radar_aa.lua) and the HUD.
--
--   power selector OFF / STBY / OPR; ~2.5 min warm-up + BIT; RF only in OPR, weight off wheels, timeout
--     complete; initializes in RWS (p 1-101)
--   A/A modes RWS, VS, TWS, AUTO ACQ (super search, vertical acquisition, boresight), STT (pp 1-108..1-117)
--   range 5/10/20/40/80 nm, PB-11 doubles / PB-12 halves, wrapping (p 1-103)
--   azimuth scan 20/60/120 deg (RWS, VS), 20/40/80 deg (TWS, bars automatic 4/2/1) (p 1-102)
--   bars 1/2/4 (RWS, VS); antenna elevation +/-60 deg (p 1-102, 1-91)
--   PRF LO/MED/AUTO in RWS; VS high PRF; TWS medium only; AUTO ACQ medium (p 1-102, 1-116)
--   target history 1-4 (RWS), velocity reject 25/55/80 kt (RWS, AUTO ACQ), channel 1-4, declutter
--   TWS: up to 10 targets ranked by time to intercept, 8 shown with aspect pointers to the nearest 45 deg,
--     priority 1 = launch/steering target, designate -> priority 1, designate P1 -> STT, RSET
--   AUTO ACQ: medium PRF, auto lock-on within 10 nm (5 nm vertical acquisition); boresight 0 deg az /
--     -2 deg el, 7 x 4.5 deg; super search 20 deg circle (HUD FOV); vertical acq +/-4 deg az, 0..+60 deg el
--   STT: lost track -> 4 s memory (predicted position), re-acquisition search, then previous search mode
-- Weapon select requests (Systems/weapons.lua): guns -> AUTO ACQ, AIM-9 -> RWS 20 nm, FORWARD -> RWS 40 nm.
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local sensor = get_base_data()

local NM = 1852.0
local MS_TO_KT = 1.943844
local DEG = math.pi / 180
local MAX_CONTACTS = 15
local GIMBAL_AZ, GIMBAL_EL = 60 * DEG, 60 * DEG   -- antenna gimbal limits
local WARMUP_S = 150                      -- "approximately 2-1/2 minutes" (p 1-101)
local RANGES = { 5, 10, 20, 40, 80 }
local AZ_STD = { 20, 60, 120 }            -- RWS / VS scan widths
local AZ_TWS = { 20, 40, 90 }             -- TWS scan widths (fig 1-63 PB-19, fig 1-72) ...
local BARS_TWS = { 4, 2, 1 }              -- ... and their automatic bar counts
local BARS = { 1, 2, 4 }
local VREJ = { 25, 55, 80 }
local VS_SCALE_KT = 2400                  -- VS closure scale "maximum of 2400 knots" (fig 1-68)
-- ---- own APG-67 detection model (replaces avSimpleRadar's detection logic; avSimpleRadar only supplies
-- the raw list of airborne objects, set to its widest volume in RADAR/apg67.lua).
-- Published (secondary) figures: fighter-size target detection 47 nm look-up / 38 nm look-down,
-- beam 3.7 deg az x 5.4 deg el (cmano-db / armedconflicts). Taken as the single-dwell 50 % detection range
-- (radar-range-equation R^4 law). Target RCS is not available from DCS's contact list: all targets = fighter.
local BEAM_AZ, BEAM_EL = 3.7, 5.4
local BAR_DEG = 4.3                       -- bar spacing ~0.8 beamwidth (ESTIMATE)
local SCAN_RATE = 60                      -- antenna azimuth rate, deg/s (ESTIMATE)
-- Published ranges taken as 50 % cumulative detection per frame; a target is normally covered by two
-- overlapping bars, so the single-dwell 50 % range is R / (ln 0.293 / ln 0.5)^(1/4) = R / 1.154.
local R50_UP, R50_DOWN = 47 * NM / 1.154, 38 * NM / 1.154
local VS_GAIN = 1.2                       -- high PRF head-on range advantage (ESTIMATE)
local function pd_of(r, r50) return 0.5 ^ ((r / r50) ^ 4) end

-- ---------------------------------------------------------------- commands
local CMD = {   -- DCS iCommand ids (keyboard/joystick bindings in Input/)
    POWER = 86, LEFT = 88, RIGHT = 89, UP = 90, DOWN = 91, STOP = 235,
    LOCK = 100, NEXT = 102, RANGE_DN = 103, RANGE_UP = 104,
    NAV = 105, BVR = 106, VS = 107, BORE = 108, HELMET = 109, MODE_CYCLE = 285,
}
for _, c in pairs(CMD) do dev:listen_command(c) end
for _, c in pairs(RDR_CMD) do dev:listen_command(c) end
for n = 1, 20 do dev:listen_command(RDR_PB0 + n) end
-- ---- world-data feed from Scripts/F20A_RadarExport.lua (DCS Export environment)
local FEED_BEGIN, FEED_OBJ, FEED_F0, FEED_END = 4600, 4601, 4602, 4640
for c = FEED_BEGIN, FEED_END do dev:listen_command(c) end
local feed = { building = {}, objs = nil, t = -1e9, cur = nil, slot_of = {}, next_slot = 1 }
local FEED_FIELDS = { "r", "az", "el", "vc", "rad", "hrel", "spd", "alt", "rcs", "flags", "id", "azb", "elb", "aspect" }
local function feed_command(command, value)
    if command == FEED_BEGIN then feed.building = {}; return true
    elseif command == FEED_OBJ then feed.cur = {}; feed.building[math.floor(value + 0.5)] = feed.cur; return true
    elseif command >= FEED_F0 and command < FEED_F0 + #FEED_FIELDS then
        if feed.cur then feed.cur[FEED_FIELDS[command - FEED_F0 + 1]] = value end; return true
    elseif command == FEED_END then feed.objs = feed.building; feed.t = feed.clock or 0; return true end
    return false
end
for _, c in ipairs({ WPN_CMD.SCS_FWD, WPN_CMD.SCS_AFT, WPN_CMD.SCS_LEFT, WPN_CMD.SCS_RIGHT }) do dev:listen_command(c) end
local P_WPN_MASTER = get_param_handle("WPN_MASTER")
local P_DOMAIN = get_param_handle("RDR_DOMAIN")          -- 1 = radar display in A/G (RADAR/apg67_ag.lua)
local function ag_mode() return (P_WPN_MASTER:get() or 0) > 1.5 or (P_DOMAIN:get() or 0) > 0.5 end
local function forward(dev_id, command, value)
    if not GetDevice or not dev_id then return end
    local ok, d = pcall(GetDevice, dev_id)
    if ok and d then pcall(function() d:SetCommand(command, value or 1) end) end
end

-- ---------------------------------------------------------------- state
local det = {}                            -- [slot] = { c = contact snapshot at the last paint, t = time }
local dwelt = {}                          -- [slot] = beam pass id of the last detection opportunity
local st = {
    power = "OFF", warm = 0.0,
    mode = "RWS", prev = "RWS", acq = "SS",
    range_i = 4,                          -- 40 nm
    az_i = 3, bars_i = 3, tws_az_i = 2,   -- RWS 120 deg / 4 bar; TWS 40 deg
    prf = "AUTO", hist = 1, vr_i = 1, chan = 1, dcl = false,
    elev = 0.0, elev_rate = 0.0,          -- antenna elevation (rad), +/-60 deg
    scan_center = 0.0,                    -- azimuth scan centre (rad), movable at 20/60 deg widths
    tdc_x = 0.0, tdc_y = 0.5, slew_x = 0.0, slew_y = 0.0,
    lock = nil,                           -- { az, el, r, vc, t_seen, vx, vz, from }
    coast = 0.0,                          -- STT memory timer
    reacq = 0.0,                          -- re-acquisition search timer
    tws_p1 = nil,                         -- designated priority-1 contact key
    t = 0.0, sweep = 0.0, sweep_dir = 1,
    req_n = 0,
}
local prev_contacts = {}                  -- for closure and target history
local history = {}                        -- [slot] = { {x,y}, ... } most recent first

-- ---------------------------------------------------------------- parameters
local function p(n) return get_param_handle(n) end
local P = {
    power = p("APG67_POWER"),
    mode = p("RDR_MODE"), range = p("RDR_RANGE"), warm = p("RDR_WARM"),
    bars = p("RDR_BARS"), azw = p("RDR_AZW"), prf = p("RDR_PRF"), hist = p("RDR_HIST"), vr = p("RDR_VR"),
    chan = p("RDR_CHAN"), dcl = p("RDR_DCL"), elev = p("RDR_ELEV"), scan = p("RDR_SCAN_X"),
    scan_l = p("RDR_SCAN_L"), scan_r = p("RDR_SCAN_R"),
    tdc_x = p("RDR_TDC_X"), tdc_y = p("RDR_TDC_Y"), cur_top = p("RDR_CUR_TOP"), cur_bot = p("RDR_CUR_BOT"),
    own_tas = p("RDR_OWN_TAS"), own_m = p("RDR_OWN_M"), own_alt = p("RDR_OWN_ALT"), own_hdg = p("RDR_OWN_HDG"),
    stt_v = p("RDR_STT_V"), stt_rng = p("RDR_STT_RNG"), stt_vc = p("RDR_STT_VC"), stt_asp = p("RDR_STT_ASP"),
    stt_alt = p("RDR_STT_ALT"), stt_hdg = p("RDR_STT_HDG"), stt_x = p("RDR_STT_X"), stt_y = p("RDR_STT_Y"),
    stt_az = p("RDR_STT_AZ"), stt_el = p("RDR_STT_EL"), stt_mem = p("RDR_STT_MEM"), stt_m = p("RDR_STT_M"),
    p1_v = p("RDR_P1_V"), p1_x = p("RDR_P1_X"), p1_y = p("RDR_P1_Y"), p1_m = p("RDR_P1_M"), p1_alt = p("RDR_P1_ALT"),
    hud_td_v = p("HUD_TD_V"), hud_td_x = p("HUD_TD_X"), hud_td_y = p("HUD_TD_Y"),
    hud_rng = p("HUD_TGT_RNG"), hud_vc = p("HUD_TGT_VC"), hud_acm = p("HUD_ACM"),
    req = p("RDR_REQ"), req_n = p("RDR_REQ_N"),
    -- avSimpleRadar inputs / outputs
    tdc_azi = p("RADAR_TDC_AZIMUTH"), tdc_range = p("RADAR_TDC_RANGE"),
    sz_el = p("SCAN_ZONE_ORIGIN_ELEVATION"), sz_az = p("SCAN_ZONE_ORIGIN_AZIMUTH"),
    sz_vol_az = p("SCAN_ZONE_VOLUME_AZIMUTH"), sz_vol_el = p("SCAN_ZONE_VOLUME_ELEVATION"),
    nat_stt_rng = p("RADAR_STT_RANGE"), nat_stt_az = p("RADAR_STT_AZIMUTH"), nat_stt_el = p("RADAR_STT_ELEVATION"),
    nat_mode = p("RADAR_MODE"),          -- DCS avSimpleRadar mode: 3 = STT (track held). RADAR_STT_RANGE keeps its last value after a drop
}
local C, OUT = {}, {}
for i = 1, MAX_CONTACTS do
    local k = string.format("_%02d_", i)
    C[i] = { rng = p("RADAR_CONTACT" .. k .. "RANGE"), az = p("RADAR_CONTACT" .. k .. "AZIMUTH"),
             el = p("RADAR_CONTACT" .. k .. "ELEVATION"), fr = p("RADAR_CONTACT" .. k .. "FRIENDLY"),
             vx = p("RADAR_CONTACT" .. k .. "VX"), vz = p("RADAR_CONTACT" .. k .. "VZ") }
    local o = string.format("RDR_C%02d_", i)
    OUT[i] = { x = p(o .. "X"), y = p(o .. "Y"), v = p(o .. "V"), trend = p(o .. "TREND"), tv = p(o .. "TV"),
               pri = p(o .. "PRI"), h = {} }
    for h = 1, 3 do OUT[i].h[h] = { x = p(o .. "H" .. h .. "X"), y = p(o .. "H" .. h .. "Y"), v = p(o .. "H" .. h .. "V") } end
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function wrap_pi(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function scale_nm() return RANGES[st.range_i] end
local function scale_m() return RANGES[st.range_i] * NM end
dofile(LockOn_Options.script_path .. "Systems/power.lua")
-- APG-67 is powered by the 28 vdc main bus and main ac No. 1 bus (NTM p 1-101)
local function powered() return POWER_OK({ "AC1", "DC_MAIN" }) and not SYS_FAILED("RADAR_FAIL") end
local function radiating() return st.power == "OPR" and st.warm >= WARMUP_S and not st.on_ground and powered() end
local function is_search(m) return m == "RWS" or m == "VS" or m == "TWS" end
local function az_width()
    if st.mode == "TWS" then return AZ_TWS[st.tws_az_i] end
    return AZ_STD[st.az_i]
end
local function bars()
    if st.mode == "TWS" then return BARS_TWS[st.tws_az_i] end
    return BARS[st.bars_i]
end
local function eff_prf()
    if st.mode == "VS" then return "HI" end
    if st.mode == "TWS" or st.mode == "AACQ" or st.mode == "STT" then return "MED" end
    -- AUTO: the radar selects the PRF for the conditions (p 1-102). Low PRF only for clear look-up
    -- (antenna above +3 deg), medium PRF otherwise (look-down capable). Threshold is an ESTIMATE.
    if st.prf == "AUTO" then return (st.elev > 3 * DEG) and "LO" or "MED" end
    return st.prf
end

local function set_mode(m)
    if m ~= st.mode or m == "AACQ" then for k in pairs(det) do det[k] = nil end end
    if m ~= st.mode then
        if is_search(st.mode) or st.mode == "AACQ" then st.prev = st.mode end
        st.mode = m
    end
    if m ~= "STT" then st.lock = nil; st.coast = 0; st.reacq = 0 end
    if m == "AACQ" then st.range_i = 2 end   -- 10 nm presentation
end

-- ---- DCS radar lock for missile guidance. DCS guides AIM-7 / AIM-120 only from its own avSimpleRadar (devices.RADAR)
-- track, never from this Lua track: every Lua lock is mirrored there by pointing its TDC at the target and sending it
-- the lock command (directly to that device, so this device does not see it as a second LOCK press).
-- DCS holds a track only while RADAR_MODE is 3 (STT). RADAR_STT_RANGE is NOT cleared when the track drops (log 02:51:27:
-- stt_rng stayed 14632 in RWS), so it cannot be used as the lock flag.
local function native_locked() return (P.nat_mode:get() or 0) == 3 end
-- DCS's avSimpleRadar takes the Target Lock as a press and a release: iCommandPlane_LockOn_start (509) and
-- iCommandPlane_LockOn_finish (510) (stock radar example: "Target Lock" = Enter). The old single LOCK (100) did nothing.
local function native_pulse(c, v)
    local ok, d = pcall(GetDevice, devices.RADAR)
    if ok and d then pcall(function() d:SetCommand(c, v) end) end
end
local function native_cmd()
    -- the lock command toggles and DCS's track parameters lag a frame: at most one command per 0.5 s
    if not GetDevice or (st.native_cd or 0) > 0 then return end
    st.native_cd = 0.5
    native_pulse(509, 1)
    st.lock_release = 0.1       -- release (510) after 0.1 s
end
-- RADAR_TDC_AZIMUTH / RADAR_TDC_RANGE are OUTPUTS of DCS's radar (its cursor position); writing them from Lua does nothing
-- (the C++ device overwrites them), so the lock command always hit an empty cursor and DCS never locked: no mid-course.
-- The cursor must be slewed with DCS's own radar commands (left / right = azimuth, up / down = range, stop) until it sits on
-- the Lua track, and only then is the lock command sent. native_want() sets where the cursor has to go; native_servo() (every
-- frame) moves it and sends the lock when it is there.
local NAT = { az = nil, r = nil, pending = false, relock = false, dx = 0, dy = 0 }
local function native_dev() if not GetDevice then return nil end local ok, d = pcall(GetDevice, devices.RADAR); return ok and d or nil end
local function native_send(c) local d = native_dev(); if d then pcall(function() d:SetCommand(c, 1) end) end end
local function native_want(az, r) NAT.az, NAT.r = az, r end
local function native_lock(az, r)
    NAT.az, NAT.r = az, r
    NAT.pending = true
    NAT.relock = native_locked()                                 -- locked on another target: drop it first, then re-lock
end
local function native_servo()
    local dx, dy = 0, 0
    local a, r = P.tdc_azi:get() or 0, P.tdc_range:get() or 0
    local aligned = false
    if NAT.az then
        -- keep the cursor on the Lua track while DCS holds the lock too: avSimpleRadar drops a track whose target drifts
        -- out of the TDC gate, and a cursor left parked at the lock point lost every moving target within seconds
        local ea, er = NAT.az - a, NAT.r - r
        local ta, tr = 3.0 * DEG, math.max(2500, 0.10 * NAT.r)   -- the cursor lags a moving target: lock inside this window (DCS picks the track nearest the cursor)
        dx = (math.abs(ea) > ta) and (ea > 0 and 1 or -1) or 0
        dy = (math.abs(er) > tr) and (er > 0 and 1 or -1) or 0
        aligned = dx == 0 and dy == 0
    end
    -- DCS's cursor slew commands may act on each press rather than hold: the log showed the range cursor creeping
    -- ~400 m in 50 s while the target closed 30 km. So while off target the direction is re-sent every 0.25 s, and
    -- each axis stops on its own once it is inside its window (a STOP used to be sent only when BOTH axes were aligned).
    st.servo_t = (st.servo_t or 0) - DT
    local changed = dx ~= NAT.dx or dy ~= NAT.dy
    if dx ~= 0 or dy ~= 0 then
        if changed or st.servo_t <= 0 then
            if changed then native_send(CMD.STOP) end                  -- an axis changed: clear the old slew first
            if dx ~= 0 then native_send(dx > 0 and CMD.RIGHT or CMD.LEFT) end
            if dy ~= 0 then native_send(dy > 0 and CMD.UP or CMD.DOWN) end
            st.servo_t = 0.25
        end
    elseif changed then
        native_send(CMD.STOP)
    end
    NAT.dx, NAT.dy = dx, dy
    if NAT.pending then
        if NAT.relock and native_locked() then native_cmd(); NAT.relock = false           -- release the old track
        elseif aligned and (st.native_cd or 0) <= 0 then native_cmd(); NAT.pending = false; st.native_t = 0 end
    end
    NAT.aligned = aligned
end
-- a radar missile in flight (WPN_SARH_N, Systems/weapons.lua) needs DCS's lock for mid-course / illumination: never release it
-- while st.sarh_hold runs (a lost Lua track, gimbal break or mode change used to drop the lock and the missile flew ballistic)
local function native_unlock() if native_locked() and (st.sarh_hold or 0) <= 0 then native_cmd() end end

local function break_lock()
    native_unlock()
    for k in pairs(det) do det[k] = nil end
    st.lock = nil; st.coast = 0; st.reacq = 0
    st.mode = st.prev or "RWS"
end

-- ---------------------------------------------------------------- commands
-- left DDI radar pushbuttons (fig 1-63)
local PB_MAP = { [1] = RDR_CMD.PRF, [2] = RDR_CMD.VEL_REJECT, [5] = RDR_CMD.CHANNEL, [6] = RDR_CMD.BARS,
                 [10] = RDR_CMD.HISTORY, [11] = 104, [12] = 103, [17] = RDR_CMD.DECLUTTER, [19] = RDR_CMD.AZ_SCAN }
function SetCommand(command, value)
    -- dead zone 0.15: with 0.06 a slightly off-centre thumb stick crept the cursor (and, in TWS / narrow RWS, the scan
    -- centre that follows it) steadily to one side
    if command == WPN_CMD.TDC_AXIS_X then st.slew_x = TDC_SHAPE(value); return
    elseif command == WPN_CMD.TDC_AXIS_Y then st.slew_y = TDC_SHAPE(value); return end
    if command >= FEED_BEGIN and command <= FEED_END then feed_command(command, value); return end
    if command == RDR_CMD.UNDESIGNATE and ag_mode() then forward(devices.RADAR_AG, AG_CMD.UNDESIGNATE, 1); return end
    if ag_mode() then                                     -- A/G radar display: the A/A radar ignores the HOTAS cursor / range
        for _, c in pairs(CMD) do if command == c and c ~= CMD.POWER then return end end
    end
    if command > RDR_PB0 and command <= RDR_PB0 + 20 then  -- radar display PB (forwarded by devices.DDI)
        if value ~= nil and value < 0.5 then return end      -- clickable release (default_button sends 1 then 0)
        local pb = command - RDR_PB0
        if pb == 3 then                                   -- MAP (NAV only): radar display to A/G
            if (P_WPN_MASTER:get() or 0) < 0.5 then forward(devices.RADAR_AG, AG_CMD.DOMAIN_AG, 1) end
            return
        elseif pb == 4 then                                   -- search mode select: RWS -> VS -> TWS (boxed)
            set_mode(({ RWS = "VS", VS = "TWS", TWS = "RWS" })[st.mode] or "RWS"); return
        elseif pb == 13 then st.tws_p1 = nil; return      -- target priority reset (TWS only)
        elseif PB_MAP[pb] then command = PB_MAP[pb]
        else return end                                   -- PB-3 MAP (NAV only), PB-7..9, 14..16, 18, 20: no A/A function
    end
    -- power: legacy toggle steps OFF -> OPR (through warm-up) -> OFF; selector cycles OFF/STBY/OPR
    if command == CMD.POWER then
        if st.power == "OFF" then st.power = "OPR"; st.warm = 0 else st.power = "OFF"; st.lock = nil end
    elseif command == RDR_CMD.POWER_CYCLE then
        if st.power == "OFF" then st.power = "STBY"; st.warm = 0
        elseif st.power == "STBY" then st.power = "OPR"
        else st.power = "OFF"; st.lock = nil end
    elseif command == WPN_CMD.TDC_LEFT then st.slew_x = -1
    elseif command == WPN_CMD.TDC_RIGHT then st.slew_x = 1
    elseif command == WPN_CMD.TDC_UP then st.slew_y = 1
    elseif command == WPN_CMD.TDC_DOWN then st.slew_y = -1
    elseif command == WPN_CMD.TDC_STOP then st.slew_x, st.slew_y = 0, 0
    elseif command == CMD.LEFT then st.slew_x = -1
    elseif command == CMD.RIGHT then st.slew_x = 1
    elseif command == CMD.UP then st.slew_y = 1
    elseif command == CMD.DOWN then st.slew_y = -1
    elseif command == CMD.STOP then st.slew_x, st.slew_y = 0, 0
    -- PB-11 range increase (doubles, 80 wraps to 5) / PB-12 range decrease (halves, 5 wraps to 80)
    elseif command == CMD.RANGE_UP then st.range_i = (st.range_i % #RANGES) + 1
    elseif command == CMD.RANGE_DN then st.range_i = ((st.range_i - 2) % #RANGES) + 1
    elseif command == CMD.BVR or command == CMD.NAV or command == RDR_CMD.MODE_RWS then set_mode("RWS")
    elseif command == RDR_CMD.MODE_TWS then set_mode("TWS")
    elseif command == RDR_CMD.MODE_VS then set_mode("VS")
    elseif command == CMD.MODE_CYCLE then
        set_mode((st.mode == "RWS") and "TWS" or ((st.mode == "TWS") and "VS" or "RWS"))
    -- sensor control switch (A/A): FWD boresight, L/R super search, AFT vertical acquisition.
    -- Reselecting AUTO ACQ while in STT rejects the target and restarts the search (p 1-116).
    elseif command == CMD.BORE then st.acq = "BST"; set_mode("AACQ")
    elseif command == CMD.HELMET then st.acq = "SS"; set_mode("AACQ")
    elseif command == CMD.VS then st.acq = "VA"; set_mode("AACQ")
    elseif command == RDR_CMD.AUTO_ACQ then
        st.acq = ({ SS = "VA", VA = "BST", BST = "SS" })[st.acq] or "SS"; set_mode("AACQ")
    -- sensor control switch (A/A only): FWD boresight, LEFT/RIGHT super search, AFT vertical acquisition
    elseif command == WPN_CMD.SCS_FWD and not ag_mode() then st.acq = "BST"; set_mode("AACQ")
    elseif (command == WPN_CMD.SCS_LEFT or command == WPN_CMD.SCS_RIGHT) and not ag_mode() then st.acq = "SS"; set_mode("AACQ")
    elseif command == WPN_CMD.SCS_AFT and not ag_mode() then st.acq = "VA"; set_mode("AACQ")
    elseif command == CMD.LOCK then
        if ag_mode() then return end
        if st.lock then break_lock() else st.want_lock = true end
    elseif command == RDR_CMD.UNDESIGNATE then
        if st.lock or st.mode == "AACQ" then break_lock() end
    elseif command == CMD.NEXT then st.next_target = true
    elseif command == RDR_CMD.BARS then
        if st.mode == "RWS" or st.mode == "VS" then st.bars_i = (st.bars_i % #BARS) + 1 end
    elseif command == RDR_CMD.AZ_SCAN then
        if st.mode == "TWS" then st.tws_az_i = (st.tws_az_i % #AZ_TWS) + 1
        else st.az_i = (st.az_i % #AZ_STD) + 1 end
    elseif command == RDR_CMD.PRF then
        if st.mode == "RWS" then st.prf = ({ LO = "MED", MED = "AUTO", AUTO = "LO" })[st.prf] end
    elseif command == RDR_CMD.HISTORY then
        if st.mode == "RWS" then st.hist = (st.hist % 4) + 1 end
    elseif command == RDR_CMD.VEL_REJECT then st.vr_i = (st.vr_i % #VREJ) + 1
    elseif command == RDR_CMD.CHANNEL then
        -- channel may not be changed in TWS (or MAP/SEA); in RWS the PRF must be LO (p 1-102)
        if st.mode == "VS" or (st.mode == "RWS" and st.prf == "LO") then st.chan = (st.chan % 4) + 1 end
    elseif command == RDR_CMD.DECLUTTER then st.dcl = not st.dcl
    elseif command == RDR_CMD.ELEV_UP then st.elev_rate = 1
    elseif command == RDR_CMD.ELEV_DOWN then st.elev_rate = -1
    elseif command == RDR_CMD.ELEV_STOP then st.elev_rate = 0
    end
end

-- ---------------------------------------------------------------- contacts
local function read_contacts_feed()
    -- stable display slots per world object id (15 display slots, nearest objects first)
    local list, used = {}, {}
    for _, o in pairs(feed.objs) do
        local slot = feed.slot_of[o.id]
        if slot and not used[slot] then used[slot] = true; o.slot = slot end
    end
    for _, o in pairs(feed.objs) do
        if not o.slot then
            for k = 1, MAX_CONTACTS do if not used[k] then used[k] = true; o.slot = k; feed.slot_of[o.id] = k; break end end
        end
        if o.slot then
            local fl = math.floor(o.flags or 0)
            list[#list + 1] = { i = o.slot, r = o.r, az = o.az, el = o.el, fr = math.floor(fl / 2) % 2,
                                vc = o.vc, rad = o.rad, hrel = o.hrel, gs = (o.spd or 0) * MS_TO_KT, rcs = o.rcs,
                                masked = fl % 2 == 1, lookdown = math.floor(fl / 4) % 2 == 1, azb = o.azb, elb = o.elb,
                                talt = o.alt, vx = 0, vz = 0 }
        end
    end
    return list
end
local function read_contacts()
    if feed.objs and (feed.clock or 0) - feed.t < 0.6 then return read_contacts_feed() end
    local list = {}
    for i = 1, MAX_CONTACTS do
        local r = C[i].rng:get()
        if r and r > 1 then
            list[#list + 1] = { i = i, r = r, az = C[i].az:get() or 0, el = C[i].el:get() or 0, fr = C[i].fr:get() or 0,
                                vx = C[i].vx:get() or 0, vz = C[i].vz:get() or 0 }
        end
    end
    -- closure from range rate, associated with the previous frame by slot then by nearest position
    for _, c in ipairs(list) do
        local pr = prev_contacts[c.i]
        if not pr or math.abs(pr.r - c.r) > 600 or math.abs(pr.az - c.az) > 4 * DEG then
            pr = nil
            for _, q in pairs(prev_contacts) do
                if math.abs(q.r - c.r) < 600 and math.abs(q.az - c.az) < 4 * DEG then pr = q; break end
            end
        end
        local vc = pr and (pr.r - c.r) / DT or 0
        c.vc = pr and (pr.vc + (vc - pr.vc) * 0.15) or vc
        c.gs = math.sqrt(c.vx * c.vx + c.vz * c.vz) * MS_TO_KT
    end
    prev_contacts = {}
    for _, c in ipairs(list) do prev_contacts[c.i] = { r = c.r, az = c.az, vc = c.vc } end
    return list
end

-- is the contact inside the current scan volume, PRF and velocity filters?
local own_tas = 200
-- target radial velocity relative to the ground (m/s, + closing): main-beam clutter notch test
local function tgt_radial(c)
    if c.rad then return c.rad end                       -- true target doppler from the world feed
    return (c.vc or 0) - own_tas * math.cos(c.az) * math.cos(c.el)
end
-- probability of detecting the contact in one beam dwell (ignores scan geometry)
local function dwell_pd(c, own_alt_m, pitch)
    local prf = eff_prf()
    local tgt_alt = own_alt_m + c.r * math.sin(c.el + pitch)
    local look_down = (c.el + pitch) < -1 * DEG and tgt_alt < own_alt_m
    if c.lookdown ~= nil then look_down = c.lookdown end   -- feed: LOS beyond the target meets terrain
    if c.masked then return 0 end                         -- feed: terrain masking
    local r50 = look_down and R50_DOWN or R50_UP
    if c.rcs then r50 = r50 * (math.max(0.01, c.rcs) / 5) ^ 0.25 end   -- radar equation: R ~ RCS^(1/4)
    if prf == "HI" then
        if (c.vc or 0) <= 0 then return 0 end                -- VS: closing targets only
        r50 = r50 * VS_GAIN
    end
    if look_down then
        if prf == "LO" then
            if math.abs(tgt_radial(c)) < 150 then return 0 end   -- low PRF: main-beam clutter
        else
            local vr = (st.mode == "RWS" or st.mode == "AACQ") and VREJ[st.vr_i] or 55
            if math.abs(tgt_radial(c)) * MS_TO_KT < vr then return 0 end   -- doppler notch
        end
    end
    return pd_of(c.r, r50)
end
local function detectable(c, own_alt_m, pitch)
    local half_el = (bars() * BAR_DEG) / 2 * DEG + 1.75 * DEG
    local prf = eff_prf()
    if st.mode == "AACQ" then
        if st.acq == "BST" then
            return c.r < 10 * NM and math.abs(c.az) < 2.25 * DEG and math.abs(c.el + 2 * DEG) < 3.5 * DEG
        elseif st.acq == "SS" then
            return c.r < 10 * NM and (c.az * c.az + c.el * c.el) < (10 * DEG) ^ 2
        else
            return c.r < 5 * NM and math.abs(c.az) < 4 * DEG and c.el > -1 * DEG and c.el < 60 * DEG
        end
    end
    local half_az = az_width() / 2 * DEG
    if math.abs(wrap_pi(c.az - st.scan_center)) > half_az then return false end
    if math.abs(c.el - st.elev) > half_el then return false end
    -- look-down: target below own altitude against the ground
    local tgt_alt = own_alt_m + c.r * math.sin(c.el + pitch)
    local look_down = (c.el + pitch) < -1 * DEG and tgt_alt < own_alt_m
    if prf == "LO" and look_down then
        -- low PRF: main-beam clutter; head-on targets still visible by their doppler (closure > ground speed)
        if c.vc < 150 then return false end
    end
    if prf == "HI" and c.vc <= 0 then return false end              -- VS: closing targets only
    -- velocity reject needs a known target ground speed. The avSimpleRadar fallback (no Export feed) often reports
    -- VX/VZ = 0, which made every contact look stationary and rejected ALL of them in RWS.
    local gs_known = c.rad ~= nil or (c.vx or 0) ~= 0 or (c.vz or 0) ~= 0
    if (st.mode == "RWS") and gs_known and (c.gs or 0) < VREJ[st.vr_i] then return false end
    return true
end

local function to_screen(c)
    local x = clamp(c.az / (60 * DEG), -1, 1)
    local y
    if st.mode == "VS" then y = clamp(c.vc * MS_TO_KT / VS_SCALE_KT, 0, 1)
    else y = clamp(c.r / scale_m(), 0, 1) end
    return x, y
end

local function acquire(c, from)
    st.lock = { az = c.az, el = c.el, r = c.r, vc = c.vc or 0, t_seen = st.t, vx = c.vx, vz = c.vz, from = from,
                hrel = c.hrel, gs = c.gs, azb = c.azb, elb = c.elb, talt = c.talt }
    st.coast = 0; st.reacq = 0
    if st.mode ~= "STT" then st.prev = st.mode end
    st.mode = "STT"
    native_lock(c.az, c.r)
end

local function tti(c)   -- time to intercept used for TWS priority (closing targets first)
    if (c.vc or 0) > 5 then return c.r / c.vc end
    return 1e6 + c.r
end

-- ---------------------------------------------------------------- update
local req_seen = 0
local P_TWS_REQ, P_TWS_DONE = get_param_handle("WPN_TWS_REQ"), get_param_handle("WPN_TWS_DONE")
local P_DL = get_param_handle("RDR_DATALINK")
local DATALINK_ACTIVE_NM, DATALINK_MAX_S, DATALINK_MAX = 10, 40, 8       -- AIM-120 goes active ~10 nm out (ESTIMATE); datalink cap
function update()
    st.t = st.t + DT
    st.native_cd = math.max(0, (st.native_cd or 0) - DT)
    if st.lock_release then
        st.lock_release = st.lock_release - DT
        if st.lock_release <= 0 then native_pulse(510, 0); st.lock_release = nil end
    end
    st.sarh_hold = math.max(0, (st.sarh_hold or 0) - DT)
    local sn = get_param_handle("WPN_SARH_N"):get() or 0
    if sn ~= st.sarh_seen then
        if st.sarh_seen then st.sarh_hold = 60 end            -- AIM-7 / AIM-120 time of flight (ESTIMATE, long shots)
        st.sarh_seen = sn
    end
    -- ---- TWS shot (AIM-120 from TWS, Systems/weapons.lua): DCS guides the missile only from its own radar track, so for
    -- the launch DCS's radar is locked onto the priority-1 TWS target in the background, while this radar stays in TWS.
    -- WPN_TWS_REQ counts requests; WPN_TWS_DONE counts launches done (release DCS's radar again).
    local treq, tdone = P_TWS_REQ:get() or 0, P_TWS_DONE:get() or 0
    st.links = st.links or {}; st.trk = st.trk or {}
    if treq ~= st.tws_req_seen then
        st.tws_req_seen = treq
        if st.mode == "TWS" and st.p1 then
            st.tws_shot = { t = 30.0, az = st.p1.az, r = st.p1.r, el = st.p1.el, vc = st.p1.vc, i = st.p1.i }   -- time to slew the cursor onto P1 (the range slew is slow: 18 km -> 40 km took >2.5 s in the log)
            if st.dl_i ~= st.p1.i then st.dl_i = nil end              -- DCS lock is on another target: re-lock below
        end
    end
    -- mid-course datalink, several missiles at once. DCS's AIM-120 is only updated from DCS's own radar track, which
    -- can hold ONE target, so every missile in flight is kept in st.links (target + estimated time to active) and the
    -- lock is time-shared: it always sits on the target whose missile goes active first, then moves to the next one.
    -- Time to active is ESTIMATED from the launch range: missile ~850 m/s plus target closure, active ~10 nm out.
    if tdone ~= st.tws_done_seen then
        st.tws_done_seen = tdone
        local s = st.tws_shot
        if s and native_locked() then                                    -- (no DCS lock = NO TRK, nothing was launched)
            local dl = (s.r / NM - DATALINK_ACTIVE_NM) * NM / (850 + math.max(s.vc or 0, 0))
            dl = clamp(dl, 1.0, DATALINK_MAX_S)
            local found
            for _, l in ipairs(st.links) do if l.i == s.i then l.t = math.max(l.t, dl); found = true end end
            if not found and #st.links < DATALINK_MAX then st.links[#st.links + 1] = { i = s.i, t = dl, az = s.az, r = s.r } end
        end
        st.tws_shot = nil
        -- an AIM-120 from TWS is guided by its datalink (the links above), not the 60 s semi-active hold that the launch
        -- set in the WPN_SARH_N check: release that hold, or the lock sits for a minute after the datalink has ended
        st.sarh_hold = 0
    end
    for k = #st.links, 1, -1 do
        local l = st.links[k]
        l.t = l.t - DT
        local tr = st.trk[l.i]
        if l.t <= 0 or st.mode ~= "TWS" or not tr then table.remove(st.links, k)   -- timed out / left TWS / target lost
        else l.az, l.r = tr.az, tr.r end
    end
    local want                                                           -- target the DCS lock must sit on right now
    if st.tws_shot then
        st.tws_shot.t = st.tws_shot.t - DT
        if st.tws_shot.t <= 0 or st.mode ~= "TWS" then st.tws_shot = nil
        else want = st.tws_shot; if st.p1 and st.p1.i == want.i then want.az, want.r, want.el = st.p1.az, st.p1.r, st.p1.el end end
    end
    if not want then
        for _, l in ipairs(st.links) do if not want or l.t < want.t then want = l end end   -- earliest pitbull first
    end
    st.dl_cur = want
    if want then
        if st.dl_i ~= want.i then
            if (st.native_cd or 0) <= 0 then native_lock(want.az, want.r); st.dl_i = want.i end
        elseif not native_locked() then native_want(want.az, want.r); NAT.pending = true end   -- a lock command can be skipped
    else st.dl_i = nil end
    P_DL:set(#st.links)                                                  -- HUD / DDI "LINK n" cue (missiles being supported)
    feed.clock = st.t
    local wow = sensor.getWOW_LeftMainLandingGear and sensor.getWOW_LeftMainLandingGear() or 0
    st.on_ground = (wow or 0) > 0
    if not st.init_done then
        st.init_done = true
        -- fallback when birth_place is not reported: spawning airborne is always a hot start
        if not st.on_ground and st.power == "OFF" then st.power = "OPR"; st.warm = WARMUP_S; st.grace = 20 end
    end
    if st.grace and st.grace > 0 then
        -- the EFM publishes bus power only after its first frames: do not count that as a power loss at an air-hot spawn
        st.grace = st.grace - DT
        if st.power ~= "OFF" then st.warm = math.min(WARMUP_S, st.warm + (powered() and DT or 0)) end   -- hold, never reset
    elseif st.power ~= "OFF" and powered() then st.warm = math.min(WARMUP_S, st.warm + DT) else st.warm = 0 end   -- power loss: re-timeout
    local ready = radiating()
    P.power:set(ready and 1 or 0)
    P.warm:set(st.power ~= "OFF" and (WARMUP_S - st.warm) or 0)

    -- weapon-select radar requests (p 1-92): guns -> AUTO ACQ, AIM-9 -> RWS 20 nm, FORWARD -> RWS 40 nm
    local rn = P.req_n:get() or 0
    if rn ~= req_seen then
        req_seen = rn
        local r = P.req:get()
        if st.mode ~= "STT" then
            if r == 1 then st.acq = "SS"; set_mode("AACQ")
            elseif r == 2 then set_mode("RWS"); st.range_i = 3
            elseif r == 3 then set_mode("RWS"); st.range_i = 4 end
        end
    end

    -- antenna elevation control: +/-60 deg, ~30 deg/s (rate ESTIMATE)
    st.elev = clamp(st.elev + st.elev_rate * 30 * DEG * DT, -60 * DEG, 60 * DEG)
    -- the antenna elevation follows the track: in STT, and while a TWS shot / datalink target is being locked, the
    -- antenna (SCAN_ZONE_ORIGIN_ELEVATION) moves to the target's elevation (rate-limited). Before, it stayed at 0 deg,
    -- so a target above or below the horizon sat outside the scan and the lock could not form.
    do
        local tel = nil
        if st.mode == "STT" and st.lock then tel = st.lock.el
        elseif st.dl_cur and st.dl_cur.el then tel = st.dl_cur.el end
        if tel then
            tel = clamp(tel, -60 * DEG, 60 * DEG)
            st.elev = st.elev + clamp(tel - st.elev, -30 * DEG * DT, 30 * DEG * DT)
        end
    end

    -- cursor slew (about one display width per 2 s)
    -- x spans -1..1 but y only 0..1, so the same rate made vertical slew twice as fast on screen: y at half rate
    st.tdc_x = clamp(st.tdc_x + st.slew_x * 0.6 * DT, -1, 1)
    st.tdc_y = clamp(st.tdc_y + st.slew_y * 0.3 * DT, 0, 1)
    -- 20 and 60 deg scans: the scan centre follows the cursor (p 1-102)
    local w = az_width()
    if w <= 60 and st.mode ~= "TWS" or (st.mode == "TWS" and w <= 40) then
        st.scan_center = clamp(st.tdc_x * 60 * DEG, (-60 + w / 2) * DEG, (60 - w / 2) * DEG)
    else st.scan_center = 0 end

    -- antenna sweep marker (60 deg/s, ESTIMATE); avSimpleRadar scan volume follows the selection
    local half = w / 2
    st.prev_sweep_abs = st.sweep_abs
    st.sweep = st.sweep + st.sweep_dir * SCAN_RATE * DT
    local nb = bars()
    if st.sweep > half or st.sweep < -half then
        st.sweep = clamp(st.sweep, -half, half); st.sweep_dir = -st.sweep_dir
        st.bar = ((st.bar or 1) % nb) + 1                     -- next bar on each reversal
        st.pass = (st.pass or 0) + 1
        st.prev_sweep_abs = nil
    end
    if (st.bar or 1) > nb then st.bar = 1 end
    st.bar_el = st.elev + ((nb + 1) / 2 - (st.bar or 1)) * BAR_DEG * DEG   -- top bar first
    st.sweep_abs = st.scan_center / DEG + st.sweep
    if not st.prev_sweep_abs then st.prev_sweep_abs = st.sweep_abs end
    local scan_c_deg = st.scan_center / DEG
    P.scan:set(clamp((scan_c_deg + st.sweep) / 60, -1, 1))
    P.scan_l:set(clamp((scan_c_deg - half) / 60, -1, 1)); P.scan_r:set(clamp((scan_c_deg + half) / 60, -1, 1))
    P.tdc_x:set(st.tdc_x); P.tdc_y:set(st.tdc_y)
    if st.mode == "STT" and st.lock then
        -- keep DCS's radar cursor on the Lua track and re-send its lock every 2 s until it holds (missile guidance)
        native_want(st.lock.az, st.lock.r)
        st.native_t = (st.native_t or 0) + DT
        -- DCS never confirmed the lock: the Lua STT used to sit there claiming a lock (dcs.log 02:57:12-33: RDR_MODE 5 while
        -- RADAR_MODE was 1 for 20 s, trigger pressed about 10 times). After 25 s without DCS in STT, drop back to search.
        if native_locked() then st.native_t = 0
        elseif st.native_t > 25 then st.native_t = 0; NAT.pending = false; break_lock() end
        if not native_locked() and not NAT.pending and st.native_t >= 1 then NAT.pending = true; NAT.relock = false end
    else
        if st.dl_cur then native_want(st.dl_cur.az, st.dl_cur.r)   -- TWS shot / datalink: DCS cursor on it
        else NAT.az = nil; NAT.pending = false end
    end
    native_servo()
    P.sz_az:set(st.scan_center); P.sz_el:set(st.elev)
    P.sz_vol_az:set(120 * DEG); P.sz_vol_el:set(120 * DEG)   -- raw source at full gimbal volume

    local list = ready and read_contacts() or {}
    -- diagnostics in dcs.log every 5 s (F20A.RADAR): why the scope is empty
    st.diag_t = (st.diag_t or 0) + DT
    if st.diag_t >= 5 and log and log.write then
        st.diag_t = 0
        local nfeed = 0; if feed.objs then for _ in pairs(feed.objs) do nfeed = nfeed + 1 end end
        local nfb = 0; for i = 1, MAX_CONTACTS do if (C[i].rng:get() or 0) > 1 then nfb = nfb + 1 end end
        local ndet = 0; for _ in pairs(det) do ndet = ndet + 1 end
        pcall(log.write, "F20A.RADAR", log.INFO, string.format(
            "power=%s warm=%.0f powered=%s on_ground=%s ready=%s mode=%s range=%d | feed objs=%d age=%.1fs | fallback contacts=%d | list=%d detected=%d elev=%.1f | DCS radar: stt_rng=%.0f az=%.1f tdc_rng=%.0f tdc_az=%.1f native_t=%.1f want_az=%.1f want_r=%.0f aligned=%s pending=%s",
            tostring(st.power), st.warm, tostring(powered()), tostring(st.on_ground), tostring(ready), tostring(st.mode),
            scale_nm(), nfeed, (feed.clock or 0) - (feed.t or -1e9), nfb, #list, ndet, st.elev / DEG,
            P.nat_stt_rng:get() or 0, (P.nat_stt_az:get() or 0) / DEG, P.tdc_range:get() or 0, (P.tdc_azi:get() or 0) / DEG, st.native_t or 0,
            (NAT.az or 0) / DEG, NAT.r or 0, tostring(NAT.aligned), tostring(NAT.pending)) ..
            string.format(" | HUDBOX x=%.0f y=%.0f lockaz=%s lockazb=%s lockel=%s lockelb=%s",
            P.hud_td_x:get() or -999, P.hud_td_y:get() or -999,
            st.lock and string.format("%.2f", (st.lock.az or 0) / DEG) or "nolock",
            st.lock and tostring(st.lock.azb and string.format("%.2f", st.lock.azb / DEG)) or "nolock",
            st.lock and string.format("%.2f", (st.lock.el or 0) / DEG) or "nolock",
            st.lock and tostring(st.lock.elb and string.format("%.2f", st.lock.elb / DEG)) or "nolock"))
    end
    local pitch = sensor.getPitch and sensor.getPitch() or 0
    local own_alt_m = sensor.getBarometricAltitude and sensor.getBarometricAltitude() or 0
    -- DCS's avSimpleRadar only forms a track when the cursor sits inside its elevation-at-range band. The stock radar
    -- example sets these two every frame (band = scan zone elevation +/- half its volume, at the cursor range); without
    -- them the band was undefined, which matched "no range to get a track". Band here: scan elevation +/- 20 deg (ESTIMATE).
    do
        local c = clamp(st.elev, -60 * DEG, 60 * DEG)
        local rng = math.max(P.tdc_range:get() or 0, 1)
        get_param_handle("RADAR_TDC_ELEVATION_AT_RANGE_UPPER"):set(own_alt_m + math.tan(c + 20 * DEG) * rng)
        get_param_handle("RADAR_TDC_ELEVATION_AT_RANGE_LOWER"):set(own_alt_m + math.tan(c - 20 * DEG) * rng)
    end
    local own_hdg = sensor.getHeading and sensor.getHeading() or 0
    own_tas = sensor.getTrueAirSpeed and sensor.getTrueAirSpeed() or own_tas
    -- ---- scan-based detection: a contact is tested only when the beam passes over it; the B-scope keeps
    -- the return of the last paint, TWS keeps a track file that coasts on its last range rate.
    local frame = bars() * az_width() / SCAN_RATE
    local a0, a1 = math.min(st.prev_sweep_abs or 0, st.sweep_abs), math.max(st.prev_sweep_abs or 0, st.sweep_abs)
    local hbw = BEAM_AZ / 2
    for _, c in ipairs(list) do
        local azd = c.az / DEG
        local in_vol = detectable(c, own_alt_m, pitch)
        if st.mode == "AACQ" then
            if in_vol and math.random() < 1 - (1 - dwell_pd(c, own_alt_m, pitch)) ^ (DT / 0.1) then
                det[c.i] = { c = c, t = st.t }
            end
        elseif in_vol and azd >= a0 - hbw and azd <= a1 + hbw and math.abs(c.el - st.bar_el) <= BEAM_EL / 2 * DEG then
            local pass = st.pass or 0
            if (dwelt[c.i] or -1) ~= pass then                -- one detection opportunity per beam pass
                dwelt[c.i] = pass
                if math.random() < dwell_pd(c, own_alt_m, pitch) then det[c.i] = { c = c, t = st.t } end
            elseif det[c.i] and det[c.i].t > st.t - 0.5 then det[c.i] = { c = c, t = st.t } end
            -- (a contact painted on this pass keeps updating while the beam is on it)
        end
    end
    local vis = {}
    if st.mode == "STT" then vis = list
    else
        local keep = (st.mode == "TWS") and 3.0 * frame or 1.1 * frame
        if st.mode == "AACQ" then keep = 0.3 end
        for i, d in pairs(det) do
            local age = st.t - d.t
            if age > keep + DT then det[i] = nil
            else
                local c = d.c
                if st.mode == "TWS" then   -- track file extrapolated in range
                    c = { i = c.i, r = math.max(0, d.c.r - (d.c.vc or 0) * age), az = c.az, el = c.el, vc = c.vc, gs = c.gs, vx = c.vx, vz = c.vz, fr = c.fr,
                          hrel = c.hrel, rad = c.rad, azb = c.azb, elb = c.elb, talt = c.talt }
                end
                vis[#vis + 1] = c
            end
        end
    end

    st.trk = {}; for _, c in ipairs(vis) do st.trk[c.i] = c end         -- current tracks by contact id (datalink)

    -- ---- TWS priority (time to intercept), designated target forced to priority 1
    if st.mode == "TWS" then
        table.sort(vis, function(a, b) return tti(a) < tti(b) end)
        while #vis > 10 do table.remove(vis) end
        if st.tws_p1 then
            for k, c in ipairs(vis) do
                if c.i == st.tws_p1 then table.remove(vis, k); table.insert(vis, 1, c); break end
            end
        end
    end

    -- ---- manual acquisition (RWS, VS, TWS): cursor over a target + TDC
    if ready and st.want_lock and is_search(st.mode) then
        local best, bd = nil, 0.12
        for _, c in ipairs(vis) do
            local x, y = to_screen(c)
            local d = math.sqrt((x - st.tdc_x) ^ 2 + (y - st.tdc_y) ^ 2)
            if d < bd then best, bd = c, d end
        end
        if best then
            if st.mode == "TWS" and vis[1] ~= best then st.tws_p1 = best.i    -- first designation: priority 1
            else acquire(best, st.mode) end
        end
    end
    st.want_lock = false
    -- ---- AUTO ACQ: automatic lock-on to the first target in the volume
    if ready and st.mode == "AACQ" then
        table.sort(vis, function(a, b) return a.r < b.r end)
        if vis[1] then acquire(vis[1], "AACQ") end
    end

    -- ---- STT tracking, 4 s memory, re-acquisition, return to search
    if st.mode == "STT" and st.lock then
        local L = st.lock
        local best, bd = nil, 1e9
        for _, c in ipairs(list) do
            local d = math.abs(c.r - L.r) / 500 + math.abs(wrap_pi(c.az - L.az)) / (3 * DEG) + math.abs(c.el - L.el) / (3 * DEG)
            if d < bd then best, bd = c, d end
        end
        -- antenna gimbal limit (+/-60 deg az / el): the antenna cannot follow a target beyond it, so the track is lost
        -- (previously STT kept the lock at any angle because it tracked the full contact list, not the antenna view)
        if best and (math.abs(best.az) > GIMBAL_AZ or math.abs(best.el) > GIMBAL_EL) then
            break_lock()
            best = nil
        end
        if st.mode ~= "STT" or not st.lock then
            -- lock was just broken at the gimbal limit
        elseif best and bd < 6 then
            L.vc = L.vc + ((best.vc or 0) - L.vc) * 0.2
            L.az, L.el, L.r, L.t_seen, L.vx, L.vz = best.az, best.el, best.r, st.t, best.vx, best.vz
            L.hrel, L.gs, L.azb, L.elb, L.talt = best.hrel, best.gs, best.azb, best.elb, best.talt
            st.coast = 0; st.reacq = 0
        else
            st.coast = st.coast + DT
            L.r = math.max(0, L.r - L.vc * DT)          -- predicted position
            if st.coast > 4.0 then
                st.reacq = st.reacq + DT
                if st.reacq > 3.0 then break_lock() end   -- re-acquisition time (ESTIMATE)
            end
        end
        -- avSimpleRadar's own track, when it has one, is the authoritative missile-guidance track
        -- Only while DCS is really in STT (RADAR_MODE 3). DCS's STT elevation is NOT trusted blindly: in dcs.log (02:58:18)
        -- it read -30 deg while the target was at -9.6 deg, the antenna followed it to the gimbal stop and the track dropped.
        -- So DCS's elevation is taken only when it agrees with the Lua lock within 3 deg.
        if native_locked() and st.lock then
            local nr = P.nat_stt_rng:get() or 0
            if nr > 1 then st.lock.r = nr end
            st.lock.az = P.nat_stt_az:get() or st.lock.az
            local del = P.nat_stt_el:get() or st.lock.el
            if math.abs(del - st.lock.el) <= 3 * DEG then st.lock.el = del end
        end
        if st.next_target and st.lock and #vis > 1 then
            table.sort(vis, function(a, b) return a.r < b.r end)
            for _, c in ipairs(vis) do if c.r > st.lock.r + 200 then acquire(c, st.prev); break end end
        end
    end
    st.next_target = false
    if not ready then st.lock = nil; if st.mode == "STT" then st.mode = st.prev or "RWS" end end
    if st.mode == "STT" and not st.lock then st.mode = st.prev or "RWS" end
    if st.mode ~= "STT" and native_locked() and not st.tws_shot and #(st.links or {}) == 0 then native_unlock() end   -- no Lua track: release DCS's radar

    -- ---- mode id: 0 OFF, 1 warm-up/STBY, 2 RWS, 3 VS, 4 TWS, 5 STT, 6 AACQ SS, 7 AACQ VA, 8 AACQ BST
    local mode_id = 0
    if st.power ~= "OFF" and not ready then mode_id = 1
    elseif ready then
        if st.mode == "STT" then mode_id = 5
        elseif st.mode == "AACQ" then mode_id = ({ SS = 6, VA = 7, BST = 8 })[st.acq]
        else mode_id = ({ RWS = 2, VS = 3, TWS = 4 })[st.mode] end
    end
    P.mode:set(mode_id)
    P.hud_acm:set((ready and st.mode == "AACQ") and ({ SS = 1, VA = 2, BST = 3 })[st.acq] or 0)
    P.range:set(scale_nm()); P.bars:set(bars()); P.azw:set(w)
    get_param_handle("RDR_RANGE_HALF"):set(scale_nm() / 2)
    P.prf:set(({ LO = 0, MED = 1, AUTO = 2, HI = 3 })[st.mode == "RWS" and st.prf or eff_prf()])
    P.hist:set(st.hist); P.vr:set(VREJ[st.vr_i]); P.chan:set(st.chan); P.dcl:set(st.dcl and 1 or 0)
    P.elev:set(st.elev / DEG)
    -- beam coverage altitudes at the cursor range (thousands of feet), shown above/below the cursor
    local cur_r = st.tdc_y * scale_m()
    local half_el = (bars() * BAR_DEG) / 2 * DEG
    P.cur_top:set(math.max(0, (own_alt_m + cur_r * math.sin(st.elev + half_el + pitch)) * 3.28084 / 1000))
    P.cur_bot:set(math.max(0, (own_alt_m + cur_r * math.sin(st.elev - half_el + pitch)) * 3.28084 / 1000))
    P.own_tas:set((sensor.getTrueAirSpeed and sensor.getTrueAirSpeed() or 0) * MS_TO_KT)
    P.own_m:set(sensor.getMachNumber and sensor.getMachNumber() or 0)
    P.own_alt:set(own_alt_m * 3.28084)
    local alt_r = math.floor(own_alt_m * 3.28084 / 10 + 0.5) * 10
    get_param_handle("RDR_OWN_ALT_K"):set(math.floor(alt_r / 1000)); get_param_handle("RDR_OWN_ALT_H"):set(alt_r % 1000)
    P.own_hdg:set((math.deg(-own_hdg)) % 360)

    -- ---- B-scope contacts, TWS pointers/priority, target history
    for i = 1, MAX_CONTACTS do
        OUT[i].v:set(0); OUT[i].tv:set(0); OUT[i].pri:set(0)
        for h = 1, 3 do OUT[i].h[h].v:set(0) end
    end
    P.p1_v:set(0); get_param_handle("RDR_P2_V"):set(0); get_param_handle("RDR_RC_V"):set(0); get_param_handle("RDR_DALT_V"):set(0)
    st.p1 = nil                                                            -- set again below while TWS has a priority-1 track
    local show_search = ready and is_search(st.mode)
    if show_search then
        local n = 0
        for rank, c in ipairs(vis) do
            local x, y = to_screen(c)
            local in_scale = (st.mode == "VS") or c.r <= scale_m()
            local limit = (st.mode == "TWS") and (st.dcl and 3 or 8) or MAX_CONTACTS
            if in_scale and n < limit then
                n = n + 1
                local o = OUT[c.i]
                o.x:set(x); o.y:set(y); o.v:set(1)
                if st.mode == "TWS" then
                    o.pri:set(rank)
                    local rel = c.hrel and wrap_pi(c.hrel) or wrap_pi(math.atan2(c.vz, c.vx) - (-own_hdg))
                    o.trend:set(-math.floor(rel / (math.pi / 4) + 0.5) * (math.pi / 4))   -- nearest 45 deg
                    o.tv:set(1)
                    if rank == 2 then
                        get_param_handle("RDR_P2_V"):set(1); get_param_handle("RDR_P2_X"):set(x); get_param_handle("RDR_P2_Y"):set(y)
                        get_param_handle("RDR_P2_TREND"):set(o.trend:get()); o.v:set(0)   -- drawn as the P2 symbol
                    end
                    if rank == 1 then
                        st.p1 = { az = c.az, el = c.el, r = c.r, vc = c.vc or 0, i = c.i }
                        get_param_handle("RDR_P1_RNG"):set(c.r / NM)                 -- AIM-120 TWS shot range (weapons.lua)
                        o.v:set(0)                                                       -- drawn as the P1 symbol
                        get_param_handle("RDR_P1_TREND"):set(o.trend:get())
                        get_param_handle("RDR_RC_V"):set(1); get_param_handle("RDR_RC_Y"):set(clamp(c.r / scale_m(), 0, 1))
                        get_param_handle("RDR_RC_VC"):set((c.vc or 0) * MS_TO_KT)
                        get_param_handle("RDR_DALT_V"):set(1)
                        get_param_handle("RDR_DALT"):set(c.r * math.sin(c.el + pitch) * 3.28084)
                        P.p1_v:set(1); P.p1_x:set(x); P.p1_y:set(y)
                        P.p1_m:set(c.gs / MS_TO_KT / 300)       -- approx. Mach from ground speed (ESTIMATE)
                        P.p1_alt:set((own_alt_m + c.r * math.sin(c.el + pitch)) * 3.28084 / 1000)
                    end
                end
                -- target history (RWS): previous positions at reduced intensity, sampled per frame scan
                local hst = history[c.i] or {}
                if st.mode == "RWS" and st.hist > 1 then
                    for h = 1, math.min(st.hist - 1, #hst) do
                        o.h[h].x:set(hst[h][1]); o.h[h].y:set(hst[h][2]); o.h[h].v:set(1)
                    end
                end
            end
        end
    end
    -- history sampling every 2 s (one scan frame, ESTIMATE)
    if math.floor(st.t / 2.0) ~= math.floor((st.t - DT) / 2.0) then
        local new = {}
        for _, c in ipairs(vis) do
            local x, y = to_screen(c)
            local hst = history[c.i] or {}
            table.insert(hst, 1, { x, y }); while #hst > 3 do table.remove(hst) end
            new[c.i] = hst
        end
        history = new
    end

    -- ---- STT outputs (also used by Systems/weapons.lua)
    if st.mode == "STT" and st.lock then
        local L = st.lock
        local tgt_hdg = math.atan2(L.vz or 0, L.vx or 0)
        local asp = math.deg(wrap_pi(tgt_hdg - (-own_hdg + L.az) + math.pi))
        P.stt_v:set(1)
        P.stt_mem:set(st.coast > 0 and 1 or 0)
        P.stt_rng:set(L.r / NM)
        P.stt_vc:set(L.vc * MS_TO_KT)
        P.stt_asp:set(math.abs(asp))
        P.stt_alt:set((own_alt_m + L.r * math.sin(L.el + pitch)) * 3.28084 / 1000)
        P.stt_hdg:set(math.deg(tgt_hdg) % 360)
        P.stt_m:set(math.sqrt((L.vx or 0) ^ 2 + (L.vz or 0) ^ 2) / 300)
        get_param_handle("RDR_STT_KTS"):set(math.sqrt((L.vx or 0) ^ 2 + (L.vz or 0) ^ 2) * MS_TO_KT)
        P.stt_x:set(clamp(L.az / (60 * DEG), -1, 1))
        P.stt_y:set(clamp(L.r / scale_m(), 0, 1))
        P.stt_az:set(L.az); P.stt_el:set(L.el)
        local tkts = L.gs or math.sqrt((L.vx or 0) ^ 2 + (L.vz or 0) ^ 2) * MS_TO_KT
        local talt_ft = own_alt_m * 3.28084 + L.r * math.sin(L.el + pitch) * 3.28084
        -- target KCAS from TAS and target altitude (ISA density ratio)
        local sigma = (1 - 6.8756e-6 * talt_ft) ^ 4.2559
        get_param_handle("RDR_STT_KCAS"):set(tkts * math.sqrt(math.max(0.05, sigma)))
        get_param_handle("RDR_STT_TALT"):set(talt_ft / 1000)
        -- missile min / max launch range ticks on the antenna line (fig 1-74)
        get_param_handle("RDR_RMIN_Y"):set(clamp(get_param_handle("WPN_RMIN_NM"):get() / scale_nm(), 0, 1))
        get_param_handle("RDR_RMAX_Y"):set(clamp(get_param_handle("WPN_RMAX_NM"):get() / scale_nm(), 0, 1))
        get_param_handle("RDR_RC_V"):set(1); get_param_handle("RDR_RC_Y"):set(clamp(L.r / scale_m(), 0, 1))
        get_param_handle("RDR_RC_VC"):set(L.vc * MS_TO_KT)
        get_param_handle("RDR_DALT_V"):set(1); get_param_handle("RDR_DALT"):set(L.r * math.sin(L.el + pitch) * 3.28084)
        local rel = L.hrel and wrap_pi(L.hrel) or wrap_pi(math.atan2(L.vz or 0, L.vx or 0) - (-own_hdg))
        get_param_handle("RDR_STT_TREND"):set(-math.floor(rel / (math.pi / 4) + 0.5) * (math.pi / 4))
        -- STT auto range: keep the target between 1/4 and 3/4 of the scale (p 1-117 "automatically selects range")
        if L.r > 0.9 * scale_m() and st.range_i < #RANGES then st.range_i = st.range_i + 1
        elseif L.r < 0.4 * scale_m() and st.range_i > 1 then st.range_i = st.range_i - 1 end
        -- HUD target designator (milliradians from the boresight, clamped to the HUD field)
        P.hud_td_v:set(1)
        -- HUD target locator box on the body-frame line of sight (feed) or the antenna angles
        P.hud_td_x:set(clamp((L.azb or L.az) * 1000, -190, 190))
        P.hud_td_y:set(clamp((L.elb or L.el) * 1000, -200, 190))
        P.hud_rng:set(L.r / NM)
        P.hud_vc:set(L.vc * MS_TO_KT)
    else
        P.stt_v:set(0); P.stt_mem:set(0); P.hud_td_v:set(0)
    end
end

-- hot starts: the radar selector is already in OPR.
--   AIR_HOT:    warm-up already finished, the radar is ready immediately.
--   GROUND_HOT: OPR, but the normal 150 s warm-up runs first (RF is also inhibited while weight is on wheels).
-- A cold start still begins OFF.
function post_initialize()
    local ic = LockOn_Options.init_conditions
    local birth = ic and ic.birth_place
    if log and log.write then pcall(log.write, "F20A.RADAR", log.INFO, "birth_place=" .. tostring(birth)) end   -- visible in dcs.log
    if birth == "AIR_HOT" then
        st.power = "OPR"
        st.warm = WARMUP_S
        st.grace = 20
    elseif birth == "GROUND_HOT" then
        st.power = "OPR"
        st.warm = 0
    end
end

need_to_be_closed = false
