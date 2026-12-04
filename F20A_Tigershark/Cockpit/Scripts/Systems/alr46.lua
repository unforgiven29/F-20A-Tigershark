-- AN/ALR-46(V) radar warning receiver (F-20A; ALR-46 attribution from reference works, not the NTM).
-- Behaviour follows the public Heatblur F-4E ALR-46 documentation (f4.manuals.heatblur.se, "Radar warning
-- receiver") and the physics of a four-quadrant spiral-antenna amplitude-comparison receiver:
--   RECEIVER  2-18 GHz in three bands (low / mid / high amplifier channels). Four cavity-backed spirals
--             (+/-45, +/-135 deg; -3 dB at 45 deg, -12 dB at 90 deg off boresight, elevation roll-off,
--             fuselage shadow below). Bearing by amplitude comparison with noise and a per-emitter airframe
--             bias (~12 deg RMS in the wing plane, much worse at high elevation). Received power vs. the
--             catalogued emitter output gives a relative threat RANGE (+/- a few dB -> range error).
--   DISPLAY   up to 16 symbols (OPEN) or the 5 most dangerous (PRIORITY). Bearing: nose up. Proximity to the
--             centre = threat level from range vs. the threat's engagement range; inside the middle ring =
--             within engagement range. Floating priority diamond, or latched with HANDOFF. Circle around an
--             emitter in ACTIVITY / MISSILE LAUNCH. S symbols only in SEARCH mode, U symbols only after
--             UNKNOWN is pressed (the button flashes when an unknown is present). TGT SEP spreads overlapping
--             symbols for 3 s. LOW ALT keeps low-altitude AAA/SAM in priority above their envelope.
--             Three excess-noise strobes (9 / 12 / 3 o'clock = low / mid / high band) while the band is clean.
--   AUDIO     new-guy (3 beeps in 1.5 s at the diamond emitter's PRF, for each new emitter or PRF change),
--             launch (~7 beeps of 1 kHz in 1.5 s, once per launch), handoff (steady tone at the latched
--             diamond emitter's PRF). Volume: AUDIO knob.
--   POWER     9 s self test at switch-on; automatic restart 15 s after power returns (+9 s test); SEARCH
--             is off after a restart, LOW ALT keeps its state. SYS TEST: 1 / 2 / 3 in four quadrants, the
--             225 deg one in a diamond, with tones. Threat files: LAND (default), SEA, TRAINING.
-- Antenna pattern, sensitivity, DF noise, emitter output (ERP), PRF and engagement envelopes are ESTIMATES.
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "Systems/alr46_symbols.lua")
dofile(LockOn_Options.script_path .. "Systems/power.lua")
local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local sensor = get_base_data()

local DEG = math.pi / 180
local MAX_OPEN, MAX_PRIORITY = 16, 5
local ID_DELAY = 1.0             -- s from first intercept to displayed symbol (processing / identification)
local AGE_OUT = 4.0              -- s after the last intercept
local SENSITIVITY = 38           -- dB on the relative ERP / R^2 scale below
local DF_NOISE_DB = 1.5
local DF_BIAS_DB = 2.0
local POWER_ERR_DB = 2.5         -- received-power estimate error (1 sigma) -> range-estimate error
local ANT = { 45, -45, 135, -135 }
local K_AZ = 3 / 45 ^ 2

local FEED_BEGIN, FEED_OBJ, FEED_F0, FEED_END = 4700, 4701, 4702, 4740
-- control panel commands (Input/f20a_bindings.lua "RWR (ALR-46)")
RWR_CMD = { POWER = 4760, MODE = 4761, SEARCH = 4762, HANDOFF_DN = 4763, HANDOFF_UP = 4764, LAUNCH = 4765,
            LOW_ALT = 4766, TGT_SEP = 4767, SYS_TEST = 4768, UNKNOWN = 4769, AUDIO_UP = 4770, AUDIO_DN = 4771 }
for c = FEED_BEGIN, FEED_END do dev:listen_command(c) end
for _, c in pairs(RWR_CMD) do dev:listen_command(c) end
local FIELDS = { "azb", "elb", "r", "sig", "code", "id", "power" }
local feed = { building = {}, objs = {} }

local function p(n) return get_param_handle(n) end
local P = { lock = p("RWR_LOCK"), launch = p("RWR_LAUNCH"), activity = p("RWR_ACTIVITY"), n = p("RWR_N"),
            pwr = p("RWR_POWER"), unk = p("RWR_UNKNOWN_LT"), mode = p("RWR_MODE_PRIORITY"), search = p("RWR_SEARCH"),
            lowalt = p("RWR_LOW_ALT"), latched = p("RWR_HANDOFF_LATCHED"), test = p("RWR_TEST"), file = p("RWR_FILE"),
            strobe = { p("RWR_STROBE_LO"), p("RWR_STROBE_MID"), p("RWR_STROBE_HI") }, slots = {} }
for i = 1, MAX_OPEN do
    local k = string.format("RWR_S%02d_", i)
    P.slots[i] = { x = p(k .. "X"), y = p(k .. "Y"), v = p(k .. "V"), code = p(k .. "CODE"), pri = p(k .. "PRI"),
                   circ = p(k .. "CIRC") }
end

local st = { on = true, test_t = 9.0, restart_t = 0, was_powered = true, mode_priority = false, search = false,
             low_alt = false, unknown_shown = false, latched = nil, handoff_held = false, handoff_t = 0,
             tgtsep_t = 0, systest_t = 0, file = 1, audio = 0.8, test_press_t = -10, clock = 0 }
local tracks = {}                -- [emitter id] = track file
local function gauss()
    local u1, u2 = math.max(1e-9, math.random()), math.random()
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
local function wrap180(a) return (a + 180) % 360 - 180 end

-- ================================================================ receiver physics
function ANT_GAIN(i, az, el)
    local off = math.abs(wrap180(az - ANT[i]))
    local g = -K_AZ * off * off
    if off > 90 then g = -K_AZ * 90 * 90 - (off - 90) * 0.25 end
    g = g - 12 * (el / 50) ^ 2
    if el < -35 then g = g - (math.min(el, -35) + 35) * -0.5 end
    return math.max(g, -40)
end
-- one intercept -> measured bearing (deg) and received power (dB), or nil
function INTERCEPT(az, el, r, code, bias)
    local th = THREATS[code]
    if not th or th.band == 0 then return nil end
    local base = th.erp - 20 * math.log10(math.max(0.1, r / 1000))
    local g = {}
    for i = 1, 4 do g[i] = base + ANT_GAIN(i, az, el) end
    local best = 1
    for i = 2, 4 do if g[i] > g[best] then best = i end end
    if g[best] < SENSITIVITY then return nil end
    local nb, nbv = nil, -1e9
    for i = 1, 4 do
        if i ~= best and math.abs(wrap180(ANT[i] - ANT[best])) < 100 and g[i] > nbv then nb, nbv = i, g[i] end
    end
    local snr = g[best] - SENSITIVITY
    local sigma = DF_NOISE_DB * (1 + 6 / (1 + snr))
    local delta = (g[best] - nbv) + gauss() * sigma + (bias or 0)
    local c1, c2 = ANT[best], ANT[best] + wrap180(ANT[nb] - ANT[best])
    local t = (c2 * c2 - c1 * c1 - delta / K_AZ) / (2 * (c2 - c1))
    t = math.max(math.min(c1, c2) - 45, math.min(math.max(c1, c2) + 45, t))
    -- strongest-channel power, used for the range estimate (the receiver does not know the antenna gain)
    return wrap180(t), g[best]
end
-- relative range from received power vs. catalogued output (antenna gain unknown -> long off-axis)
local function range_estimate(code, p_rx, err)
    local th = THREATS[code]
    return 1000 * 10 ^ ((th.erp - (p_rx + err)) / 20)
end

-- ================================================================ audio
local snd = {}
local function sound_init()
    if not create_sound_host then return end
    local ok, host = pcall(create_sound_host, "RWR_HEADPHONES", "HEADPHONES", 0, 0, 0)
    if not ok or not host then return end
    snd.prf = host:create_sound("Aircrafts/F20A/rwr_prf")          -- pulse train at 1 kHz, pitched to the PRF
    snd.newguy = host:create_sound("Aircrafts/F20A/rwr_newguy")    -- 3 pulse-train beeps in 1.5 s (1 kHz PRF)
    snd.launch = host:create_sound("Aircrafts/F20A/rwr_launch")    -- 7 x 1 kHz beeps in 1.5 s
end
AUDIO_EVENTS = {}                                                  -- offline log of played sounds
local function play(name, prf)
    AUDIO_EVENTS[#AUDIO_EVENTS + 1] = { name = name, prf = prf }
    local s = snd[name]
    if not s then return end
    pcall(function() s:update(prf and prf / 1000 or 1.0, st.audio, nil); s:play_once() end)
end
HANDOFF_TONE = { on = false, prf = 0 }
local function handoff_tone(on, prf)
    if snd.prf then
        pcall(function()
            if on then snd.prf:update(prf / 1000, st.audio * 0.7, nil); if not HANDOFF_TONE.on then snd.prf:play_continue() end
            elseif HANDOFF_TONE.on then snd.prf:stop() end
        end)
    end
    HANDOFF_TONE.on = on; HANDOFF_TONE.prf = prf
end

-- ================================================================ controls
function SetCommand(command, value)
    if command == FEED_BEGIN then feed.building = {}
    elseif command == FEED_OBJ then feed.cur = {}; feed.building[#feed.building + 1] = feed.cur
    elseif command >= FEED_F0 and command < FEED_F0 + #FIELDS then
        if feed.cur then feed.cur[FIELDS[command - FEED_F0 + 1]] = value end
    elseif command == FEED_END then feed.objs = feed.building; feed.t = st.clock
    elseif command == RWR_CMD.POWER then
        st.on = not st.on
        if st.on then st.test_t = 9.0; st.search = false; tracks = {} end
    elseif not st.on then return
    elseif command == RWR_CMD.MODE then st.mode_priority = not st.mode_priority
    elseif command == RWR_CMD.SEARCH then st.search = not st.search
    elseif command == RWR_CMD.LOW_ALT then st.low_alt = not st.low_alt
    elseif command == RWR_CMD.TGT_SEP then
        if st.clock - st.test_press_t < 1.0 then st.file = (st.file == 3) and 1 or 3; st.systest_t = 0   -- training file
        else st.tgtsep_t = 3.0 end
    elseif command == RWR_CMD.UNKNOWN then
        if st.clock - st.test_press_t < 1.0 then st.file = (st.file == 2) and 1 or 2; st.systest_t = 0   -- sea file
        else st.unknown_shown = not st.unknown_shown end
    elseif command == RWR_CMD.SYS_TEST then st.systest_t = 6.0; st.test_press_t = st.clock; play("newguy", 1000)
    elseif command == RWR_CMD.LAUNCH then play("launch")                           -- BIT: launch audio
    elseif command == RWR_CMD.HANDOFF_DN then st.handoff_held = true; st.handoff_t = 0; st.handoff_moved = false
    elseif command == RWR_CMD.HANDOFF_UP then
        st.handoff_held = false
        if not st.handoff_moved then st.latched = nil end   -- momentary press: back to the floating diamond
    elseif command == RWR_CMD.AUDIO_UP then st.audio = math.min(1.0, st.audio + 0.1)
    elseif command == RWR_CMD.AUDIO_DN then st.audio = math.max(0.0, st.audio - 0.1)
    end
end

function post_initialize() sound_init() end

-- ================================================================ default source: DCS avSimpleRWR (Systems/rwr_src.lua)
-- Used whenever the Export feed has not delivered a frame for 0.6 s (feed not installed, or a server that blocks
-- export). DCS gives the emitter type, bearing, elevation, signal and a 0..1 power, but not the true range, so:
--   * threat code from the unit type name (same patterns as Scripts/F20A_RadarExport.lua - keep in sync)
--   * range from the power: 0 = at the receiver's sensitivity, 1 = 40 dB above it (ESTIMATE)
-- The receiver model (antenna pattern, DF error, threat level) then runs exactly as with the feed.
DCS_RWR_AZ_SIGN = 1      -- DCS RWR azimuth: + = left of the nose (A-4E-C draws it that way); set -1 if mirrored
local NAME_CODES = {
    { "1L13", 0 }, { "55G6", 0 }, { "P%-19", 0 }, { "p%-19", 0 }, { "FPS%-117", 0 },
    { "SNR_75", 1 }, { "S%-75", 1 }, { "RD_75", 1 }, { "snr s%-125", 2 }, { "S%-125", 2 }, { "S%-200", 3 }, { "RPC_5N62", 3 },
    { "Kub 1S91", 4 }, { "Kub", 4 }, { "HQ%-7_STR", 5 }, { "HQ%-7", 17 }, { "Osa", 6 },
    { "S%-300PS 40B6M tr", 7 }, { "S%-300PS 30N6", 7 }, { "S%-300PS 40B6MD", 17 }, { "S%-300PS 64H6E", 17 },
    { "SA%-11 Buk SR", 17 }, { "Buk", 8 }, { "Tor", 9 }, { "Tunguska", 10 }, { "ZSU%-23", 11 }, { "SON_9", 12 },
    { "Gepard", 13 }, { "Hawk cwar", 17 }, { "Hawk sr", 17 }, { "Hawk tr", 14 }, { "Patriot str", 15 }, { "Pantsir", 15 },
    { "Roland Radar", 17 }, { "Roland ADS", 16 }, { "Dog Ear", 17 }, { "NASAMS_Radar", 17 }, { "rapier", 17 },
    { "E%-3", 18 }, { "A%-50", 18 }, { "KJ%-2000", 18 },
    { "MiG%-29", 19 }, { "Su%-27", 19 }, { "Su%-30", 19 }, { "Su%-33", 19 }, { "J%-11", 19 }, { "Su%-34", 19 },
    { "MiG%-31", 19 }, { "F%-14", 19 }, { "F%-15", 19 }, { "F%-16", 19 }, { "F/A%-18", 19 }, { "FA%-18", 19 },
    { "JF%-17", 19 }, { "M%-2000", 19 }, { "Mirage%-F1", 20 }, { "AJS%-37", 20 }, { "F%-4", 20 }, { "MiG%-19", 20 },
    { "MiG%-21", 20 }, { "MiG%-23", 20 }, { "MiG%-25", 20 }, { "F%-5", 20 }, { "Tornado", 20 }, { "F20A", 20 },
    { "REZKY", 25 }, { "PIOTR", 25 }, { "ALBATROS", 25 }, { "NEUSTRASH", 25 }, { "KUZNECOW", 25 },
    { "MOSCOW", 26 }, { "MOLNIYA", 26 }, { "VINSON", 27 }, { "Stennis", 27 }, { "CVN", 27 }, { "LHA", 27 },
    { "Forrestal", 27 }, { "PERRY", 28 }, { "TICONDEROG", 15 }, { "USS_Arleigh", 15 },
}
function RWR_CODE_OF(name, general_type)
    name = tostring(name or "")
    for _, e in ipairs(NAME_CODES) do if string.find(name, e[1]) then return e[2] end end
    if general_type == 1 then return 19 end                 -- unknown aircraft radar: fighter symbol
    if general_type == 0 then return 17 end                 -- early warning / search
    return 23                                               -- unknown (mid band)
end
local DCS = {}
for i = 1, 16 do
    local k = string.format("RWR_CONTACT_%02d_", i)
    DCS[i] = { az = p(k .. "AZIMUTH"), el = p(k .. "ELEVATION"), pw = p(k .. "POWER"), ty = p(k .. "UNIT_TYPE"),
               gt = p(k .. "GENERAL_TYPE"), sig = p(k .. "SIGNAL"), t = p(k .. "TIME"), src = p(k .. "SOURCE") }
end
local function num(h) local v = h:get(); return tonumber(v) or 0 end
local function dcs_rwr_objs()
    local list = {}
    for i = 1, 16 do
        local c = DCS[i]
        local pw = num(c.pw)
        if pw > 0 and num(c.t) < 3.0 then
            local gt = math.floor(num(c.gt) + 0.5)
            local code = RWR_CODE_OF(c.ty:get(), gt)
            local th = THREATS[code]
            if th then
                -- received level the power stands for; +12 dB so a contact DCS already detected is never lost to
                -- the antenna pattern (worst gain between two antennas is about -12 dB at the fin)
                local rx = SENSITIVITY + 12 + 40 * math.min(1, pw)
                local r = 1000 * 10 ^ ((th.erp - rx) / 20)
                local s = math.floor(num(c.sig) + 0.5)                   -- 1 search, 2 lock, 3 launch
                local id = math.floor(num(c.src) + 0.5)
                if id == 0 then id = 900000 + i end
                list[#list + 1] = { azb = -DCS_RWR_AZ_SIGN * num(c.az), elb = num(c.el), r = r,
                                    sig = math.max(0, s - 1), code = code, id = id, power = pw }
            end
        end
    end
    return list
end

-- ================================================================ processing
local function process_intercepts(own_alt_m)
    -- Export feed when it is running (true geometry), else DCS's own RWR contacts
    if st.clock - (feed.t or -1e9) > 0.6 then feed.objs = dcs_rwr_objs(); st.source = 2 else st.source = 1 end
    for _, e in ipairs(feed.objs) do
        local id = math.floor(e.id or 0)
        local code = math.floor(e.code or 0)
        if FILE_REMAP[st.file] and FILE_REMAP[st.file][code] then code = FILE_REMAP[st.file][code] end
        local tr = tracks[id]
        if not tr then tr = { first = st.clock, bias = gauss() * DF_BIAS_DB, perr = gauss() * POWER_ERR_DB, id = id }; tracks[id] = tr end
        local brg, prx = INTERCEPT((e.azb or 0) / DEG, (e.elb or 0) / DEG, e.r or 1e5, code, tr.bias)
        if brg then
            local th = THREATS[code]
            local sig = math.floor(e.sig or 0)
            if tr.sig and tr.shown and sig ~= tr.sig then tr.prf_changed = true end   -- PRF change -> new guy
            tr.last, tr.brg, tr.code, tr.sig, tr.th = st.clock, brg, code, sig, th
            tr.r_est = range_estimate(code, prx, tr.perr)
            -- launch only for systems whose guidance uplink the ALR-46 recognises; otherwise ACTIVITY
            tr.launch = sig == 2 and th.launch
            tr.activity = sig == 2 and not th.launch
            if tr.launch and not tr.launch_played then tr.launch_played = true; play("launch") end
            -- threat level: lethality and range relative to the engagement envelope, altitude priority
            local rel = tr.r_est / th.eng
            local lvl = th.lethal * (1 + 0.5 * sig) / math.max(0.2, rel)
            if not st.low_alt and th.max_alt and own_alt_m > th.max_alt then lvl = lvl * 0.15 end
            tr.level = lvl
            -- middle ring (0.50) = engagement range; inside it 0.30..0.50, outside 0.50..0.86 (was 0.12..0.86 so
            -- close / lethal threats collapsed onto the centre cross)
            if rel <= 1 then tr.radius = 0.30 + 0.20 * math.max(0, rel)
            else tr.radius = math.min(0.86, 0.50 + 0.18 * (rel - 1)) end
        end
    end
    feed.objs = {}
end

function update()
    st.clock = st.clock + DT
    -- diagnostics in dcs.log every 5 s (F20A.RWR): why the scope is empty
    st.diag_t = (st.diag_t or 0) + DT
    if st.diag_t >= 5 and log and log.write then
        st.diag_t = 0
        local ndcs, first = 0, ""
        for i = 1, 16 do
            local c = DCS[i]
            if num(c.pw) > 0 then
                ndcs = ndcs + 1
                if first == "" then first = string.format(" first=%s az=%.2f pw=%.2f sig=%s t=%.1f", tostring(c.ty:get()), num(c.az), num(c.pw), tostring(c.sig:get()), num(c.t)) end
            end
        end
        local ntr = 0; for _ in pairs(tracks) do ntr = ntr + 1 end
        pcall(log.write, "F20A.RWR", log.INFO, string.format(
            "on=%s powered=%s restart=%.0f selftest=%.1f source=%s feed_age=%.1fs | DCS contacts=%d%s | tracks=%d shown=%s",
            tostring(st.on), tostring(POWER_OK({ "AC2", "ESS_DC" })), st.restart_t, st.test_t, tostring(st.source),
            st.clock - (feed.t or -1e9), ndcs, first, ntr, tostring(P.n:get())))
    end
    local powered = POWER_OK({ "AC2", "ESS_DC" }) and not SYS_FAILED("RWR_FAIL")   -- bus assignment ESTIMATE
    if not powered then
        st.was_powered = false; st.restart_t = 15.0
    elseif not st.was_powered then
        st.restart_t = st.restart_t - DT
        if st.restart_t <= 0 then st.was_powered = true; st.test_t = 9.0; st.search = false; tracks = {} end
    end
    local alive = st.on and powered and st.was_powered
    P.pwr:set(alive and 1 or 0)
    for i = 1, MAX_OPEN do P.slots[i].v:set(0); P.slots[i].pri:set(0); P.slots[i].circ:set(0) end
    P.lock:set(0); P.launch:set(0); P.activity:set(0); P.n:set(0); P.test:set(0)
    for b = 1, 3 do P.strobe[b]:set(0) end
    if not alive then handoff_tone(false, 0); feed.objs = {}; return end
    local blink = (math.floor(st.clock * 4) % 2 == 0)

    -- 9 s power-up self test: display and lights flash
    if st.test_t > 0 then
        st.test_t = st.test_t - DT
        P.test:set(blink and 1 or 0)
        feed.objs = {}
        return
    end
    for b = 1, 3 do P.strobe[b]:set(1) end      -- no excess noise in any band
    -- SYS TEST: band 1, 2, 3 in all four quadrants, the 225 deg position in a diamond (2 s per band)
    if st.systest_t > 0 then
        st.systest_t = st.systest_t - DT
        local band = math.min(3, 3 - math.floor(st.systest_t / 2.0))
        for i, a in ipairs({ 45, 135, 225, 315 }) do
            local s = P.slots[i]
            s.x:set(0.55 * math.sin(a * DEG)); s.y:set(0.55 * math.cos(a * DEG))
            s.code:set(TEST_CODE[band]); s.v:set(1); s.pri:set(a == 225 and 1 or 0)
        end
        feed.objs = {}
        return
    end

    local own_alt_m = sensor.getBarometricAltitude and sensor.getBarometricAltitude() or 0
    process_intercepts(own_alt_m)

    -- displayable track files
    local list, unknown_present = {}, false
    for id, tr in pairs(tracks) do
        if not tr.last or st.clock - tr.last > AGE_OUT then
            if st.clock - (tr.last or tr.first) > AGE_OUT then tracks[id] = nil; if st.latched == id then st.latched = nil end end
        elseif st.clock - tr.first >= ID_DELAY then
            local cat = tr.th.cat
            local show = true
            if cat == "search" and not st.search then show = false end
            if cat == "unknown" then unknown_present = true; if not st.unknown_shown then show = false end end
            if show then list[#list + 1] = tr end
        end
    end
    table.sort(list, function(a, b) return a.level > b.level end)
    local limit = st.mode_priority and MAX_PRIORITY or MAX_OPEN
    while #list > limit do table.remove(list) end

    -- HANDOFF: held -> cycle the diamond through the displayed emitters every 0.6 s, latched on release
    if st.handoff_held then
        st.handoff_t = st.handoff_t + DT
        if st.handoff_t >= 0.6 and #list > 0 then
            st.handoff_t = 0; st.handoff_moved = true
            local idx = 0
            for k, tr in ipairs(list) do if tr.id == st.latched then idx = k end end
            st.latched = list[(idx % #list) + 1].id
        end
    end
    local diamond = list[1]
    if st.latched then
        diamond = nil
        for _, tr in ipairs(list) do if tr.id == st.latched then diamond = tr end end
        if not diamond then st.latched = nil; diamond = list[1] end
    end

    -- TGT SEP: spread symbols closer than 15 deg for 3 s
    st.tgtsep_t = math.max(0, st.tgtsep_t - DT)
    local lock, launch, activity = 0, 0, 0
    for i, tr in ipairs(list) do
        local s = P.slots[i]
        local brg = tr.brg
        if st.tgtsep_t > 0 then
            local n_close = 0
            for j = 1, i - 1 do if math.abs(wrap180(list[j].brg - brg)) < 15 then n_close = n_close + 1 end end
            brg = brg + n_close * 18
        end
        local a = brg * DEG
        s.x:set(tr.radius * math.sin(a)); s.y:set(tr.radius * math.cos(a)); s.code:set(tr.code)
        local new = st.clock - tr.first < ID_DELAY + 3
        s.v:set((not (new or tr.launch) or blink) and 1 or 0)
        s.pri:set(tr == diamond and 1 or 0)
        s.circ:set((tr.launch or tr.activity) and 1 or 0)
        if tr.sig >= 1 then lock = 1 end
        if tr.launch then launch = 1 end
        if tr.activity then activity = 1 end
        -- new-guy audio: first display or PRF change, at the diamond emitter's PRF
        if not tr.shown or tr.prf_changed then
            tr.shown = true; tr.prf_changed = false
            local d = diamond or tr
            play("newguy", d.th.prf * (d.sig >= 1 and 2 or 1))
        end
    end
    handoff_tone(st.latched ~= nil and diamond ~= nil, diamond and diamond.th.prf * (diamond.sig >= 1 and 2 or 1) or 1000)
    P.lock:set(lock); P.launch:set(launch); P.activity:set(activity)
    P.unk:set(unknown_present and not st.unknown_shown and (blink and 1 or 0) or (st.unknown_shown and 1 or 0))
    P.n:set(#list); P.mode:set(st.mode_priority and 1 or 0); P.search:set(st.search and 1 or 0)
    P.lowalt:set(st.low_alt and 1 or 0); P.latched:set(st.latched and 1 or 0); P.file:set(st.file)
    get_param_handle("RWR_SOURCE"):set(st.source or 0)       -- 1 Export feed, 2 DCS built-in RWR
end

need_to_be_closed = false
