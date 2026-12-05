-- F-20A weapons delivery system (avSimpleWeaponSystem), after NTM 1F-20A-1 pp 1-90..1-100.
--   * master arm SAFE/ARM (armament control panel)
--   * A/A weapon select switch: AFT guns (radar AUTO ACQ), DOWN AIM-9 (radar RWS 20 nm),
--     FORWARD missile (radar RWS 40 nm). The manual's flight-test aircraft select AIM-9 in both
--     missile positions; with AIM-7 loaded (secondary-source capability) FORWARD selects AIM-7.
--   * A/G mode select switch: A/G master mode, first-priority weapon; again: step to the next station
--     with the same weapon.
--   * trigger: guns or missile launch; weapon release button: A/G stores (CCIP/manual: on press).
--   * missile cage/uncage: AIM-9 seeker caged at boresight (or slaved to the radar line of sight in STT),
--     uncaged it tracks the heat source.
--   * guns: two M39, 280 rounds each (rounds-remaining counters on the stores display).
--   * A/G (pp 1-96..1-100, 1-118..1-127): weapons priority 1/2/3 (stores display PB-6/7/8), up to three
--     delivery programs per weapon model (PGM: WPN, MD CCIP/MAN, DR mils, FZ N/T/NT, QTY, MLT, INT);
--     CCIP with drag ballistics and radar/terrain range, AUTO release after target designation (azimuth
--     steering line, release cue, SEC / TGT), manual depressed reticle, pullup cue and breakaway X,
--     multiple releases (QTY / MLT / INT ripple), laser-guided bombs (code shown, guidance by DCS on any
--     laser spot with that code), AGM-84 Harpoon (BOL / RBL launch, what-if store: see F20A.lua).
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
dofile(LockOn_Options.script_path .. "Systems/stores_catalog.lua")
dofile(LockOn_Options.script_path .. "Systems/geo.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local sensor = get_base_data()
local function sens(fn, d) if not fn then return d end local ok, v = pcall(fn); return (ok and v) or d end

local iCommandPlaneFire, iCommandPlaneFireOff = 84, 85
local wsType_Bomb, wsType_Missile, wsType_NURS = 5, 4, 7
local wsType_AA_Missile, wsType_FuelTank, wsType_Rocket = 7, 43, 33
local wsType_AS_Missile = 8
local N_STATIONS = 7
local GUN_ROUNDS = 280
local GUN_RATE = 1500 / 60          -- rounds per second per gun (M39)

for _, c in pairs(WPN_CMD) do dev:listen_command(c) end
for _, c in pairs(CMS_CMD) do dev:listen_command(c) end
for n = 1, 20 do dev:listen_command(STR_PB0 + n) end
dev:listen_command(RDR_CMD.UNDESIGNATE)

local function p(n) return get_param_handle(n) end
local P = {
    master = p("WPN_MASTER"),       -- 0 NAV, 1 A/A, 2 A/G
    arm = p("WPN_ARM"),             -- 0 SAFE, 1 ARM
    sel = p("WPN_SEL"),             -- 0 none, 1 gun, 2 AIM-9, 3 AIM-7, 4 bomb, 5 rocket
    station = p("WPN_STATION"),     -- selected station 1..7 (0 none)
    n_aim9 = p("WPN_N_AIM9"), n_aim7 = p("WPN_N_AIM7"), n_ag = p("WPN_N_AG"),
    gun_l = p("WPN_GUN_L"), gun_r = p("WPN_GUN_R"),
    cage = p("WPN_AIM9_CAGED"), tone = p("WPN_AIM9_LOCK"),
    shoot = p("WPN_SHOOT"),         -- in-range / shoot cue for the HUD
    inhibit = p("WPN_INHIBIT"),     -- 1 when the trigger was pulled but launch was inhibited
    rdr_req = p("RDR_REQ"), rdr_req_n = p("RDR_REQ_N"),
    -- A/G: target designator assignment (1 HUD, 2 left DDI, 3 right DDI), HUD diamond, CCIP pipper
    tdc = p("WPN_TDC"), agtd_v = p("HUD_AGTD_V"), agtd_x = p("HUD_AGTD_X"), agtd_y = p("HUD_AGTD_Y"),
    agtd_des = p("HUD_AGTD_DES"), ccip_v = p("HUD_CCIP_V"), ccip_x = p("HUD_CCIP_X"), ccip_y = p("HUD_CCIP_Y"),
    n_mav = p("WPN_N_MAV"), n_bomb = p("WPN_N_BOMB"), n_rkt = p("WPN_N_RKT"),
    -- HUD weapon symbology (HUD/page.lua, NTM fig 1-69)
    ase = p("WPN_ASE"), gunmode = p("WPN_GUNMODE"),
    steer_x = p("HUD_STEER_X"), steer_y = p("HUD_STEER_Y"), rbar = p("HUD_RBAR"),
    rmin_rot = p("HUD_RMIN_ROT"), rmax_rot = p("HUD_RMAX_ROT"), seek_x = p("HUD_SEEK_X"), seek_y = p("HUD_SEEK_Y"),
    gun_x = p("HUD_GUN_X"), gun_y = p("HUD_GUN_Y"), grbar = p("HUD_GRBAR"), brk = p("HUD_BREAKAWAY"),
    tgt_kts = p("HUD_TGT_KTS"), td_x = p("HUD_TD_X"), td_y = p("HUD_TD_Y"), stt_vc = p("RDR_STT_VC"),
    stt_kts = p("RDR_STT_KTS"),   -- radar mode request: 1 AUTO ACQ, 2 RWS20, 3 RWS40
    st_type = {}, st_count = {},
    -- radar track (from RADAR/apg67_ctl.lua)
    stt = p("RDR_STT_V"), stt_rng = p("RDR_STT_RNG"), stt_az = p("RDR_STT_AZ"), stt_el = p("RDR_STT_EL"),
    nat_rng = p("RADAR_STT_RANGE"), nat_az = p("RADAR_STT_AZIMUTH"), nat_el = p("RADAR_STT_ELEVATION"),
    -- DCS IR seeker interface
    ir_lock = p("WS_IR_MISSILE_LOCK"), ir_az = p("WS_IR_MISSILE_TARGET_AZIMUTH"), ir_el = p("WS_IR_MISSILE_TARGET_ELEVATION"),
    ir_des_az = p("WS_IR_MISSILE_SEEKER_DESIRED_AZIMUTH"), ir_des_el = p("WS_IR_MISSILE_SEEKER_DESIRED_ELEVATION"),
}
for i = 1, N_STATIONS do
    P.st_type[i] = p(string.format("WPN_ST%d_TYPE", i))     -- 0 empty, 1 AIM-9, 2 AIM-7, 3 bomb, 4 rocket, 5 tank, 6 other
    P.st_count[i] = p(string.format("WPN_ST%d_N", i))
end

local st = {
    tdc = 3, td_x = 0.0, td_y = -60.0, tslew_x = 0, tslew_y = 0, agt = nil,
    arm = false, master = 0, sel = 0, station = 0,
    trigger = false, release = false, caged = true,
    gun = { GUN_ROUNDS, GUN_ROUNDS }, firing = false,
    rdr_req_n = 0, inhibit_t = 0,
}

-- ---------------------------------------------------------------- store classification
local function clsid_of(info) local ok, c = pcall(function() return info.CLSID end); return ok and c or "" end
local function classify(info)
    if not info or (info.count or 0) <= 0 then return 0 end
    local cat = store_of_clsid(clsid_of(info))
    if cat then return cat.kind end
    local w = info.weapon or {}
    local c = string.upper(clsid_of(info) or "")
    if w.level2 == wsType_Missile and w.level3 == wsType_AA_Missile then
        if c:find("AIM%-7") or c:find("8D399DDA") then return 2 end
        return 1
    end
    if w.level2 == wsType_Missile and (w.level3 == wsType_AS_Missile or c:find("AGM%-65") or c:find("444BA8AE")) then return 7 end
    if w.level2 == wsType_Bomb then return 3 end
    if w.level3 == wsType_Rocket or w.level2 == wsType_NURS then return 4 end
    if w.level3 == wsType_FuelTank then return 5 end
    return 6
end

local stations = {}
local function scan_stations()
    for i = 1, N_STATIONS do
        local ok, info = pcall(function() return dev:get_station_info(i - 1) end)
        local t = ok and classify(info) or 0
        local clsid = ok and clsid_of(info) or ""
        local cat = (t > 0) and store_of_clsid(clsid) or nil
        stations[i] = { type = t, count = (ok and info and info.count) or 0, clsid = clsid, code = cat and cat.code or 0 }
        P.st_type[i]:set(t); P.st_count[i]:set(stations[i].count)
        get_param_handle(string.format("WPN_ST%d_CODE", i)):set(stations[i].code)
    end
end

-- ================================================================ countermeasures (AN/ALE-40 type programmer)
-- Programs: { chaff = { burst qty, burst interval s, salvos, salvo interval s }, flare = { qty, interval s } }.
-- Values are ESTIMATES in the ALE-40 programming range (0-? cartridges, 0.1-? s); no F-20 data.
local CMS_PROGS = {
    { chaff = { 1, 0.1, 1, 0 },   flare = { 1, 0 } },
    { chaff = { 2, 0.1, 2, 1.0 }, flare = { 2, 0.25 } },
    { chaff = { 2, 0.1, 4, 0.5 }, flare = { 2, 0.5 } },
    { chaff = { 4, 0.1, 2, 1.0 }, flare = { 4, 0.25 } },
}
local cms = { prog = 1, queue = {}, side = 0 }
local function cms_drop(kind)
    cms.side = 1 - cms.side                                 -- alternate left / right dispenser
    if kind == "chaff" then dev:drop_chaff(1, cms.side) else dev:drop_flare(1, cms.side) end
end
local function cms_schedule(kind)
    local pr = CMS_PROGS[cms.prog]
    local t = 0
    if kind == "chaff" then
        local q, bi, n, si = pr.chaff[1], pr.chaff[2], pr.chaff[3], pr.chaff[4]
        for s = 1, n do
            for k = 1, q do cms.queue[#cms.queue + 1] = { t = t + (k - 1) * bi, kind = "chaff" } end
            t = t + (q - 1) * bi + si
        end
    else
        local q, i = pr.flare[1], pr.flare[2]
        for k = 1, q do cms.queue[#cms.queue + 1] = { t = (k - 1) * i, kind = "flare" } end
    end
end
local function cms_update(dt)
    local keep = {}
    for _, e in ipairs(cms.queue) do
        e.t = e.t - dt
        if e.t <= 0 then cms_drop(e.kind) else keep[#keep + 1] = e end
    end
    cms.queue = keep
    local function cnt(fn) local ok, v = pcall(fn, dev); return ok and v or 0 end
    get_param_handle("CMS_CHAFF_N"):set(cnt(dev.get_chaff_count))
    get_param_handle("CMS_FLARE_N"):set(cnt(dev.get_flare_count))
    get_param_handle("CMS_PROG"):set(cms.prog)
    get_param_handle("CMS_ACTIVE"):set(#cms.queue > 0 and 1 or 0)
end

-- forward a command to another cockpit device (A/G radar)
function forward(dev_id, command, value)
    if not GetDevice or not dev_id then return end
    local ok, d = pcall(GetDevice, dev_id)
    if ok and d then pcall(function() d:SetCommand(command, value or 1) end) end
end
-- device that gets the TDC when the designator is assigned to a DDI: MAV seeker if that DDI shows MAV
function tdc_device()
    local side = (st.tdc == 2) and "L" or "R"
    local pg = get_param_handle("DDI_" .. side .. "_PAGE"):get() or 0
    if pg == DDI_PAGE.MAV then return devices.MAV end
    return devices.RADAR_AG
end
-- DDI that shows the MAV page: 2 left, 3 right, nil none
local function mav_ddi()
    if (get_param_handle("DDI_L_PAGE"):get() or 0) == DDI_PAGE.MAV then return 2 end
    if (get_param_handle("DDI_R_PAGE"):get() or 0) == DDI_PAGE.MAV then return 3 end
    return nil
end
local P_FPM_X, P_FPM_Y = get_param_handle("HUD_FPM_X"), get_param_handle("HUD_FPM_Y")
function P_fpm_x() return P_FPM_X:get() or 0 end
function P_fpm_y() return P_FPM_Y:get() or 0 end

-- station priority orders (left/right alternating, outboard first for AIM-9, inboard first for AIM-7)
local ORDER = {
    [1] = { 1, 7, 2, 6, 3, 5 },          -- AIM-9
    [2] = { 2, 6, 3, 5, 1, 7, 4 },       -- radar missiles: AIM-7 (outboard, stores chart) / AIM-120 (outboard, tips)
    [3] = { 2, 6, 3, 5, 4 },             -- bombs
    [4] = { 2, 6, 3, 5, 4 },             -- rockets
    [7] = { 3, 5, 2, 6 },                -- AGM-65 Maverick (wing pylons)
    [8] = { 4, 3, 5, 2, 6 },             -- laser-guided bombs
    [9] = { 3, 5, 4 },                   -- AGM-84 Harpoon
}
-- WPN_SEL code <-> store kind
local SEL_KIND = { [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 7, [7] = 8, [8] = 9 }
local KIND_SEL = { [1] = 2, [2] = 3, [3] = 4, [4] = 5, [7] = 6, [8] = 7, [9] = 8 }
local AG_KINDS = { [3] = true, [4] = true, [7] = true, [8] = true, [9] = true }

-- first station (in the kind's release order) carrying the store; code = same model designation only
local function first_station(kind, after, code)
    local order = ORDER[kind]; if not order then return 0 end
    local start = 1
    if after and after > 0 then
        for k, s in ipairs(order) do if s == after then start = k + 1 end end
    end
    for n = 0, #order - 1 do
        local s = order[((start - 1 + n) % #order) + 1]
        local d = stations[s]
        if d and d.type == kind and d.count > 0 and (not code or code == 0 or d.code == code) then return s end
    end
    return 0
end
local function count_of(kind)
    local n = 0
    for i = 1, N_STATIONS do if stations[i] and stations[i].type == kind then n = n + stations[i].count end end
    return n
end
local function count_code(code)
    local n = 0
    for i = 1, N_STATIONS do if stations[i] and stations[i].code == code then n = n + stations[i].count end end
    return n
end
-- A/G weapons priority (p 1-96): established by the stores codes; here the loaded A/G models in the order
-- centreline, inboard, outboard (the heaviest / primary store first). Priority 1..3 labels at PB-6/7/8.
local priority = {}
local function build_priority()
    local seen = {}
    priority = {}
    for _, s in ipairs({ 4, 3, 5, 2, 6 }) do
        local d = stations[s]
        if d and AG_KINDS[d.type] and d.count > 0 and d.code > 0 and not seen[d.code] then
            seen[d.code] = true; priority[#priority + 1] = d.code
        end
    end
    -- keep the previous order for codes still loaded (priority does not reshuffle in flight)
    if st.prio_prev then
        local kept, used = {}, {}
        for _, c in ipairs(st.prio_prev) do if seen[c] then kept[#kept + 1] = c; used[c] = true end end
        for _, c in ipairs(priority) do if not used[c] then kept[#kept + 1] = c end end
        priority = kept
    end
    st.prio_prev = priority
    for k = 1, 3 do get_param_handle("WPN_PRI" .. k):set(priority[k] or 0) end
end

local function request_radar(mode)
    st.rdr_req_n = st.rdr_req_n + 1
    P.rdr_req:set(mode); P.rdr_req_n:set(st.rdr_req_n)
end
local function sel_station(s)
    st.station = s
    if s > 0 then dev:select_station(s - 1) end
end

-- GPU-5 30 mm gun pods (store kind 10) fire with the guns: their station is selected whenever GUN is (DCS fires the
-- selected gun pod with the same fire command as the internal guns)
local function select_gun_pods()
    for i = 1, N_STATIONS do
        if stations[i] and stations[i].type == 10 and stations[i].count > 0 then dev:select_station(i - 1); return i end
    end
    return 0
end
local function select_aa(kind)
    st.master = 1; st.code = 0; st.stores_t = 4.0
    if kind == 1 then st.sel = 1; st.station = 0; select_gun_pods(); request_radar(1)
    else
        local want = kind == 3 and 2 or 1
        if want == 2 and count_of(2) == 0 then want = 1 end   -- FORWARD with no AIM-7: AIM-9 (manual)
        st.sel = want == 2 and 3 or 2
        sel_station(first_station(want))
        request_radar(kind == 3 and 3 or 2)
    end
    st.caged = true
end

-- select an A/G weapon by model code (priority PB or A/G mode select)
local function select_code(code)
    local cat = STORE_BY_CODE[code]
    if not cat or count_code(code) == 0 then return false end
    st.code = code; st.sel = KIND_SEL[cat.kind] or 0
    sel_station(first_station(cat.kind, nil, code))
    return true
end
-- A/G mode select switch (p 1-92): first press = A/G master mode, priority-1 weapon, program 1;
-- further presses step to the next station carrying the same weapon model.
local function select_ag()
    st.stores_t = 4.0
    local kind = SEL_KIND[st.sel]
    if st.master == 2 and kind and AG_KINDS[kind] then
        local nxt = first_station(kind, st.station, st.code)
        if nxt > 0 then sel_station(nxt) end
    else
        st.master = 2; st.sel = 1; st.station = 0; st.code = 0      -- A/G guns if nothing else
        build_priority()
        for _, c in ipairs(priority) do if select_code(c) then break end end
        if st.sel == 1 then select_gun_pods() end          -- A/G guns (nothing else loaded): gun pods too
        st.tdc = 3                                     -- designator assigned to the radar DDI on A/G entry
    end
end
local function next_ag_weapon()
    if #priority == 0 then return end
    local cur = 0
    for i, c in ipairs(priority) do if c == st.code then cur = i end end
    for n = 1, #priority do
        if select_code(priority[((cur + n - 1) % #priority) + 1]) then return end
    end
end

local function set_gun(on)
    if on == st.firing then return end
    st.firing = on
    dispatch_action(nil, on and iCommandPlaneFire or iCommandPlaneFireOff)
end

-- AIM-7 / AIM-120 launched: the radar keeps DCS's lock for the flight (WPN_SARH_N counts launches, RADAR/apg67_ctl.lua)
local SARH_N = 0
local function sarh_launched() SARH_N = SARH_N + 1; get_param_handle("WPN_SARH_N"):set(SARH_N) end
local function launch_selected()
    if st.station <= 0 then return false end
    local d = stations[st.station]
    if not d or d.count <= 0 then return false end
    dev:launch_station(st.station - 1)
    return true
end

-- ================================================================ A/G weapons delivery programs (pp 1-96..1-100)
-- prog[code][1..3] = { md = 1 CCIP / 2 MAN, dr = depression mils (MAN, 0..150), fz = 1 N / 2 T / 3 N/T,
--                      qty = weapons per delivery, mlt = released simultaneously, int = impact spacing ft }
local programs = {}
local pgm_of = {}
local function prog_of(code)
    if not programs[code] then
        programs[code] = {
            { md = 1, dr = 0, fz = 3, qty = 1, mlt = 1, int = 0 },
            { md = 1, dr = 0, fz = 3, qty = 2, mlt = 1, int = 100 },
            { md = 2, dr = 75, fz = 3, qty = 1, mlt = 1, int = 0 },
        }
        local cat = STORE_BY_CODE[code]
        if cat and cat.kind == 4 then programs[code][3].dr = 32 end         -- fig 1-80: "MAN 32" rockets
        pgm_of[code] = 1
    end
    return programs[code][pgm_of[code]], pgm_of[code]
end
-- delivery data entry (stores display, data-entry mode, fig 1-62): PB-5 MD, PB-4 FZ, PB-3 QTY, PB-2 MLT,
-- PB-1 INT, PB-14 / PB-15 DR up / down (5 mil steps - substitute for the DEP keyboard, not simulated)
local INT_STEPS = { 0, 25, 50, 75, 100, 150, 200, 300, 500 }
local function data_entry(pb)
    local code = st.code
    if code == 0 then return end
    local pr = prog_of(code)
    if pb == 5 then pr.md = (pr.md == 1) and 2 or 1
    elseif pb == 4 then pr.fz = (pr.fz % 3) + 1
    elseif pb == 3 then pr.qty = (pr.qty % math.max(1, math.min(12, count_code(code)))) + 1; pr.mlt = math.min(pr.mlt, pr.qty)
    elseif pb == 2 then pr.mlt = (pr.mlt % math.min(2, pr.qty)) + 1
    elseif pb == 1 then
        local k = 1
        for i, v in ipairs(INT_STEPS) do if v == pr.int then k = i end end
        pr.int = INT_STEPS[(k % #INT_STEPS) + 1]
    elseif pb == 14 then pr.dr = math.min(150, pr.dr + 5)
    elseif pb == 15 then pr.dr = math.max(0, pr.dr - 5) end
end

-- ================================================================ ballistics
-- Bomb trajectory from the release state with quadratic drag (ballistic coefficient beta, ISA density).
-- Integrates until the bomb is below the terrain; returns impact x, y, z and time of fall.
local function rho(h) return 1.225 * (1 - 2.2558e-5 * math.max(0, h)) ^ 4.2559 end
local function bomb_impact(o, beta, wind_n, wind_e)
    local x, y, z = o.x, o.y, o.z
    local vn, vu, ve = o.vx, o.vy, o.vz
    local t, dt = 0, 0.1
    local g = 9.81
    local ground = GEO_HEIGHT(x, z)
    local px, py, pz = x, y, z
    while t < 90 do
        -- drag acts on the air-relative velocity
        local an, au, ae = vn - wind_n, vu, ve - wind_e
        local v = math.sqrt(an * an + au * au + ae * ae)
        local k = rho(y) * v / (2 * beta)
        vn = vn - k * an * dt; vu = vu - (k * au + g) * dt; ve = ve - k * ae * dt
        px, py, pz = x, y, z
        x = x + vn * dt; y = y + vu * dt; z = z + ve * dt
        t = t + dt
        if math.floor(t * 10 + 0.5) % 5 == 0 then ground = GEO_HEIGHT(x, z) end
        if y <= ground then
            local f = (py - ground) / math.max(1e-3, py - y)
            return px + (x - px) * f, ground, pz + (z - pz) * f, t - dt + f * dt
        end
    end
    return nil
end
-- straight-line weapons (gun 1,036 m/s muzzle, 2.75 in rocket ~700 m/s mean): impact along the velocity line
-- with gravity drop; maximum ranges for the CCIP max-range cue per p 1-118 (5,500 ft gun, 6,500 ft rocket)
local function line_impact(o, vm)
    local v = math.sqrt(o.vx * o.vx + o.vy * o.vy + o.vz * o.vz)
    local dn, du, de = o.vx / math.max(v, 1), o.vy / math.max(v, 1), o.vz / math.max(v, 1)
    local vt = v + vm
    local r = 0
    while r < 6000 do
        r = r + 25
        local t = r / vt
        local x, y, z = o.x + dn * r, o.y + du * r - 4.905 * t * t, o.z + de * r
        if y <= GEO_HEIGHT(x, z) then return x, y, z, t, r end
    end
    return nil
end
local function wind_of(o)
    local wn, we = 0, 0
    if sensor.getTrueAirSpeed and o.tas > 30 then                            -- ground minus air velocity
        local an, ae = o.tas * math.cos(o.hdg) * math.cos(o.pitch), o.tas * math.sin(o.hdg) * math.cos(o.pitch)
        wn, we = o.vx - an, o.vz - ae
        local w = math.sqrt(wn * wn + we * we)
        if w > 40 then wn, we = 0, 0 end                                      -- implausible (sideslip etc.)
    end
    return wn, we
end

-- ================================================================ release sequencing (QTY / MLT / INT)
local rel = { left = 0, next_t = 0, active = false, released_pass = false }
local function release_one()
    local cat = STORE_BY_CODE[st.code]
    if not cat then return false end
    local s = st.station
    local d = stations[s]
    if not d or d.code ~= st.code or d.count <= 0 then s = first_station(cat.kind, nil, st.code) end
    if s == 0 then return false end
    sel_station(s)
    if launch_selected() then
        scan_stations()
        local nxt = first_station(cat.kind, st.station, st.code)
        if nxt > 0 then sel_station(nxt) end
        return true
    end
    return false
end
local function release_step(o)
    local pr = prog_of(st.code)
    for _ = 1, math.min(pr.mlt, rel.left) do
        if release_one() then rel.left = rel.left - 1 end
    end
    if rel.left <= 0 or count_code(st.code) == 0 then rel.active = false; st.flash_t = 2.0; return end
    rel.next_t = (pr.int * 0.3048) / math.max(50, o.gs)                  -- spacing between impacts
end
-- the first release (MLT weapons) happens when the program starts; the rest follow at the INT spacing
local function start_program()
    local pr = prog_of(st.code)
    rel.left = math.min(pr.qty, count_code(st.code)); rel.active = rel.left > 0
    if rel.active then release_step(GEO_OWN()) end
end
local function sequence_update(o)
    if not rel.active then return end
    if not st.release then rel.active = false; return end               -- button released: program interrupted
    rel.next_t = rel.next_t - DT
    if rel.next_t > 0 then return end
    release_step(o)
end

function SetCommand(command, value)
    if command == CMS_CMD.CHAFF then cms_schedule("chaff"); return
    elseif command == CMS_CMD.FLARE then cms_schedule("flare"); return
    elseif command == CMS_CMD.BOTH then cms_schedule("chaff"); cms_schedule("flare"); return
    elseif command == CMS_CMD.STOP then cms.queue = {}; return
    elseif command == CMS_CMD.PROG then cms.prog = (cms.prog % #CMS_PROGS) + 1; return
    elseif command == CMS_CMD.SINGLE_CHAFF then cms_drop("chaff"); return
    elseif command == CMS_CMD.SINGLE_FLARE then cms_drop("flare"); return end
    -- stores display pushbuttons (figs 1-61 / 1-62), forwarded by devices.DDI:
    --   PB-6/7/8 priority 1/2/3 weapon, PB-10 GUN, PB-11 PGM, PB-12 STP, PB-13 DATA (delivery data entry),
    --   PB-1 HG hot guns; in data entry PB-1..5, 14, 15 edit the program (see data_entry)
    if command > STR_PB0 and command <= STR_PB0 + 20 then
        if value ~= nil and value < 0.5 then return end
        local pb = command - STR_PB0
        st.stores_t = 4.0
        if st.entry and (pb <= 5 or pb == 14 or pb == 15) then data_entry(pb); return end
        if pb >= 6 and pb <= 8 then
            if priority[pb - 5] then
                if st.master ~= 2 then st.master = 2 end
                select_code(priority[pb - 5])
            end
        elseif pb == 10 then st.sel = 1; st.station = 0; st.code = 0; select_gun_pods()
        elseif pb == 11 then if st.code > 0 then prog_of(st.code); pgm_of[st.code] = (pgm_of[st.code] % 3) + 1 end
        elseif pb == 12 then command = WPN_CMD.WPN_STEP
        elseif pb == 13 then st.entry = not st.entry
        elseif pb == 1 then st.hot_gun = not st.hot_gun
        elseif pb == 15 then st.hpn_rbl = not st.hpn_rbl                    -- Harpoon BOL / RBL
        else return end
        if command ~= WPN_CMD.WPN_STEP then return end
    end
    if command == WPN_CMD.TDC_AXIS_X or command == WPN_CMD.TDC_AXIS_Y then
        local v = value or 0                                                          -- raw: each device shapes it (TDC_SHAPE)
        local x = command == WPN_CMD.TDC_AXIS_X
        if st.master == 2 and st.tdc ~= 1 then forward(tdc_device(), command, v)     -- designator on a DDI
        elseif st.master == 2 then if x then st.tslew_x = TDC_SHAPE(v) else st.tslew_y = TDC_SHAPE(v) end    -- HUD designator
        else forward(devices.RADAR_CTL, command, v) end                                -- A/A radar cursor
        return
    end
    if command == WPN_CMD.MASTER_ARM_SET then st.arm = (value or 0) > 0.5
    elseif command == WPN_CMD.MASTER_ARM_TOGGLE then st.arm = not st.arm
    elseif command == WPN_CMD.AA_GUN then select_aa(1)
    elseif command == WPN_CMD.AA_SRM or command == WPN_CMD.AA_SRM_LEFT then select_aa(2)
    elseif command == WPN_CMD.AA_MRM then select_aa(3)
    elseif command == WPN_CMD.AG_MODE then select_ag()
    elseif command == WPN_CMD.NAV_MODE then st.master = 0; st.sel = 0; st.station = 0; st.code = 0
    elseif command == WPN_CMD.WPN_STEP then
        if st.master == 2 then next_ag_weapon()
        else
            local kind = SEL_KIND[st.sel]
            if kind then local n = first_station(kind, st.station); if n > 0 then sel_station(n) end end
        end
    -- sensor control switch, A/G: assign the target designator (p 1-93). A/A functions are in the radar.
    elseif command == WPN_CMD.SCS_FWD and st.master == 2 then st.tdc = 1
    elseif command == WPN_CMD.SCS_LEFT and st.master == 2 then st.tdc = 2
    elseif command == WPN_CMD.SCS_RIGHT and st.master == 2 then st.tdc = 3
    elseif command == WPN_CMD.TDC_LEFT or command == WPN_CMD.TDC_RIGHT or command == WPN_CMD.TDC_UP
        or command == WPN_CMD.TDC_DOWN or command == WPN_CMD.TDC_STOP then
        if st.master == 2 and st.tdc ~= 1 then
            forward(tdc_device(), command, value)                        -- designator on a DDI: radar cursor / MAV seeker
        elseif st.master ~= 2 then
            forward(devices.RADAR_CTL, command, value)                   -- A/A: slews the radar acquisition cursor
        elseif command == WPN_CMD.TDC_LEFT then st.tslew_x = -1
        elseif command == WPN_CMD.TDC_RIGHT then st.tslew_x = 1
        elseif command == WPN_CMD.TDC_UP then st.tslew_y = 1
        elseif command == WPN_CMD.TDC_DOWN then st.tslew_y = -1
        else st.tslew_x, st.tslew_y = 0, 0 end
    elseif command == WPN_CMD.TDC_DEPRESS and st.master == 2 then
        -- HUD: the diamond position is ranged by the radar (AGR) and becomes the designated target (p 1-92);
        -- DDI: designate under the radar cursor
        P.agtd_x:set(st.td_x); P.agtd_y:set(st.td_y)
        if st.tdc == 1 then forward(devices.RADAR_AG, AG_CMD.HUD_DESIGNATE, 1)
        else forward(tdc_device(), WPN_CMD.TDC_DEPRESS, 1) end
    elseif command == RDR_CMD.UNDESIGNATE and st.master == 2 then
        if tdc_device() == devices.MAV then forward(devices.MAV, MAV_CMD.UNDESIGNATE, 1)
        else forward(devices.RADAR_AG, AG_CMD.UNDESIGNATE, 1) end
    elseif command == WPN_CMD.CAGE_TOGGLE then
        if st.master == 2 and st.sel == 6 then
            forward(devices.MAV, MAV_CMD.CAGE, 1)                                          -- Maverick cage / uncage
            -- uncage hands the designator (TDC) to the MAV display so the TDC slews the seeker (F/A-18 logic). Before,
            -- the designator stayed on the radar DDI and the TDC moved the A/G radar cursor instead.
            local d = mav_ddi(); if d then st.tdc = d end
        end
        st.caged = not st.caged
        -- (no automatic stores display on cage: it hijacked the left DDI)
    elseif command == WPN_CMD.EMER_JETTISON then dev:emergency_jettison()
    elseif command == WPN_CMD.TRIGGER_ON then
        st.trigger = true
        -- (trigger no longer pops the stores page)
        if st.arm and st.master == 1 and (st.sel == 2 or st.sel == 3) then
            -- AIM-7 (semi-active) needs an STT track; AIM-120 also launches from TWS on the priority-1 track (the radar
            -- locks DCS's radar onto it in the background, the launch follows in update()); AIM-9 caged or uncaged
            local sd = stations[st.station]
            if log and log.write then
                pcall(log.write, "F20A.WPN", log.INFO, string.format("trigger AAM: sel=%d station=%d code=%s stt=%.0f RADAR_STT_RANGE=%.0f RADAR_MODE=%s RDR_MODE=%s P1_V=%s",
                    st.sel, st.station, tostring(sd and sd.code), P.stt:get() or 0, get_param_handle("RADAR_STT_RANGE"):get() or 0,
                    tostring(get_param_handle("RADAR_MODE"):get()),
                    tostring(get_param_handle("RDR_MODE"):get()), tostring(get_param_handle("RDR_P1_V"):get())))
            end
            local active = sd and STORE_BY_CODE[sd.code] and STORE_BY_CODE[sd.code].active
            if st.sel == 3 and P.stt:get() < 0.5 then
                if active and (get_param_handle("RDR_MODE"):get() or 0) == 4 and (get_param_handle("RDR_P1_V"):get() or 0) > 0.5 then
                    if not st.tws_shot then
                        st.tws_req = (st.tws_req or 0) + 1; get_param_handle("WPN_TWS_REQ"):set(st.tws_req)
                        st.tws_shot = 30.0                                   -- wait up to 30 s for DCS's radar lock (cursor slew onto P1 at ~2 km/s ESTIMATE from a 0 km start: ~11 s)
                    end
                else st.inhibit_t = 1.0 end
            elseif st.sel == 3 and (get_param_handle("RADAR_MODE"):get() or 0) ~= 3 then
                -- no DCS radar lock: DCS guides a Sparrow / AMRAAM only from its own radar track, so an unlocked shot
                -- flies unguided. DCS's STT is RADAR_MODE == 3 (avSimpleRadar). RADAR_STT_RANGE is not used: it keeps a stale value.
                st.inhibit_t = 1.0
            elseif launch_selected() then
                if st.sel == 3 then sarh_launched() end
                scan_stations()
                local kind = st.sel == 3 and 2 or 1
                sel_station(first_station(kind, st.station))
                st.caged = true
            end
        end
    elseif command == WPN_CMD.TRIGGER_OFF then st.trigger = false
    elseif command == WPN_CMD.RELEASE_ON then
        st.release = true
        -- (release no longer pops the stores page)
        -- CCIP / MAN: program starts on the button; AUTO: armed, the release computer starts the program at
        -- zero time to go (p 1-124). Maverick / Harpoon: launched on the button (DCS seeker / own guidance).
        local kind = SEL_KIND[st.sel]
        if st.arm and st.master == 2 and kind and AG_KINDS[kind] then
            if (kind == 3 or kind == 8) and st.auto then st.auto_armed = true
            elseif kind == 3 or kind == 8 or kind == 4 then start_program()
            elseif release_one() then end
        end
    elseif command == WPN_CMD.RELEASE_OFF then st.release = false; st.auto_armed = false
    end
end

-- ================================================================ AIM-9 seeker audio (Sounds/sdef/Aircrafts/F20A/aim9_*.sdef)
-- AIM-9 selected in A/A: search growl; seeker locked on a heat source: high steady lock tone. Stops on deselect.
local aim9 = { cur = nil }
local function aim9_audio_init()
    if not create_sound_host then return end
    local ok, host = pcall(create_sound_host, "AIM9_HEADPHONES", "HEADPHONES", 0, 0, 0)
    if not ok or not host then
        if log and log.write then pcall(log.write, "F20A.AIM9", log.INFO, "audio: no headphones host (" .. tostring(host) .. ")") end
        return
    end
    aim9.growl = host:create_sound("Aircrafts/F20A/aim9_growl")
    aim9.lock = host:create_sound("Aircrafts/F20A/aim9_lock")
    if log and log.write then pcall(log.write, "F20A.AIM9", log.INFO, "audio: host ok, growl=" .. tostring(aim9.growl ~= nil) .. " lock=" .. tostring(aim9.lock ~= nil)) end
end
AIM9_TONE = nil                                     -- offline tests: "growl" / "lock" / nil
local function aim9_audio(want)
    AIM9_TONE = want
    if want == aim9.cur then return end
    if log and log.write then pcall(log.write, "F20A.AIM9", log.INFO, "audio: " .. tostring(aim9.cur) .. " -> " .. tostring(want)) end
    for _, k in ipairs({ "growl", "lock" }) do
        local s = aim9[k]
        if s then pcall(function() if k == want then s:play_continue() else s:stop() end end) end
    end
    aim9.cur = want
end

function post_initialize()
    aim9_audio_init()
    scan_stations()
    build_priority()
    P.arm:set(0); P.master:set(0); P.cage:set(1)
end

local function ph(n) return get_param_handle(n) end
local PA = {
    auto = ph("HUD_AUTO_V"), asl_x = ph("HUD_ASL_X"), rcue_v = ph("HUD_RCUE_V"), rcue_y = ph("HUD_RCUE_Y"),
    sec = ph("HUD_AUTO_SEC"), tgt = ph("HUD_AUTO_TGT"), hdg_steer = ph("HUD_HDG_STEER"), hdg_steer_v = ph("HUD_HDG_STEER_V"),
    man_v = ph("HUD_MAN_V"), man_y = ph("HUD_MAN_Y"), man_mil = ph("HUD_MAN_MIL"), pull_v = ph("HUD_PULL_V"), pull_y = ph("HUD_PULL_Y"),
    brk_ag = ph("HUD_BRK_AG"), dil_len = ph("HUD_DIL_LEN"), dil_rot = ph("HUD_DIL_ROT"), maxr = ph("HUD_MAXR_V"),
    ccip_flash = ph("HUD_CCIP_FLASH"), ag_md = ph("WPN_AG_MD"), code = ph("WPN_CODE"), pgm = ph("WPN_PGM"),
    p_md = ph("WPN_P_MD"), p_dr = ph("WPN_P_DR"), p_fz = ph("WPN_P_FZ"), p_qty = ph("WPN_P_QTY"), p_mlt = ph("WPN_P_MLT"),
    p_int = ph("WPN_P_INT"), entry = ph("WPN_ENTRY"), hg = ph("WPN_HG"), n_sel = ph("WPN_N_SEL"), laser = ph("WPN_LASER_CODE"),
    hpn_mode = ph("WPN_HPN_MODE"), hpn_rng = ph("HUD_HPN_RNG"), hpn_inrng = ph("HUD_HPN_INRNG"), lgb = ph("WPN_LGB"),
    stores_auto = ph("WPN_STORES_AUTO"), ready = ph("WPN_READY"),
    tgt_v = ph("AG_TGT_V"), tgt_x = ph("AG_TGT_X"), tgt_y = ph("AG_TGT_Y"), tgt_z = ph("AG_TGT_Z"), agr = ph("AG_AGR_RNG"),
}
st.code = st.code or 0
st.stores_t = 0
st.flash_t = 0

local scan_t = 0
function update()
    cms_update(DT)
    scan_t = scan_t + DT
    if scan_t > 1.0 then scan_t = 0; scan_stations(); build_priority() end

    -- guns: trigger with gun selected and master arm ARM (A/A or A/G); hot guns (HG) on an A/G pass
    local gun_ok = st.arm and (st.sel == 1 or (st.master == 2 and st.hot_gun)) and st.trigger and (st.gun[1] > 0 or st.gun[2] > 0)
    set_gun(gun_ok)
    if st.firing then
        for g = 1, 2 do st.gun[g] = math.max(0, st.gun[g] - GUN_RATE * DT) end
    end

    -- AIM-9 seeker: caged = boresight, or slaved to the radar line of sight in STT; uncaged = free track
    if st.sel == 2 then
        if st.caged then
            -- caged: slave to DCS's radar lock (the one the missile is guided by) when it holds, else to our STT track
            if (P.nat_rng:get() or 0) > 1 then P.ir_des_az:set(P.nat_az:get() or 0); P.ir_des_el:set(P.nat_el:get() or 0)
            elseif P.stt:get() > 0.5 then P.ir_des_az:set(P.stt_az:get()); P.ir_des_el:set(P.stt_el:get())
            else P.ir_des_az:set(0); P.ir_des_el:set(0) end
        else
            P.ir_des_az:set(P.ir_az:get()); P.ir_des_el:set(P.ir_el:get())
        end
        P.tone:set(P.ir_lock:get())
    else
        P.tone:set(0)
    end
    -- seeker audio: growl while an AIM-9 is selected in A/A, lock tone when the seeker has a target
    local aim9_on = st.master == 1 and st.sel == 2 and st.station > 0
    aim9_audio(aim9_on and (((P.ir_lock:get() or 0) > 0.5) and "lock" or "growl") or nil)

    -- shoot cue: AIM-7 with STT inside 1..20 nm; AIM-9 with seeker lock (range from radar when available)
    local shoot = 0
    local r = P.stt_rng:get()
    if st.arm and st.sel == 3 and P.stt:get() > 0.5 and r > 1.0 and r < 20.0 then shoot = 1 end
    if st.arm and st.sel == 2 and P.ir_lock:get() > 0.5 and (P.stt:get() < 0.5 or (r > 0.3 and r < 8.0)) then shoot = 1 end
    P.shoot:set(shoot)
    -- ---- AIM-120 TWS shot: launch once DCS's radar holds the priority-1 target, then let the radar release it
    if st.tws_shot then
        st.tws_shot = st.tws_shot - DT
        -- the DCS lock may still be on an earlier shot's target (datalink): launch only once it sits on priority 1
        local lock_nm = (get_param_handle("RADAR_STT_RANGE"):get() or 0) / 1852
        local dcs_stt = (get_param_handle("RADAR_MODE"):get() or 0) == 3       -- DCS STT (RADAR_STT_RANGE keeps a stale value)
        if dcs_stt and lock_nm > 0.001 and math.abs(lock_nm - (get_param_handle("RDR_P1_RNG"):get() or 0)) < 2 then
            if st.arm and st.sel == 3 and launch_selected() then
                sarh_launched()
                scan_stations(); sel_station(first_station(2, st.station))
            end
            st.tws_shot = nil
            st.tws_done = (st.tws_done or 0) + 1; get_param_handle("WPN_TWS_DONE"):set(st.tws_done)
        elseif st.tws_shot <= 0 then
            st.tws_shot = nil; st.inhibit_t = 1.0                         -- no DCS lock in time: NO TRK
            st.tws_done = (st.tws_done or 0) + 1; get_param_handle("WPN_TWS_DONE"):set(st.tws_done)
        end
    end
    st.inhibit_t = math.max(0, st.inhibit_t - DT)
    P.inhibit:set(st.inhibit_t > 0 and 1 or 0)

    -- ---- HUD A/A symbology
    local stt = P.stt:get() > 0.5
    local missile = st.master == 1 and (st.sel == 2 or st.sel == 3)
    P.ase:set((missile and stt) and 1 or 0)
    local sxv, syv = P.td_x:get() * 0.35, P.td_y:get() * 0.35
    local sr = math.sqrt(sxv * sxv + syv * syv)
    if sr > 45 then sxv, syv = sxv * 45 / sr, syv * 45 / sr end
    P.steer_x:set(sxv); P.steer_y:set(syv)
    -- range bar: full circle = 10 nm (AIM-9) / 20 nm (AIM-7); min/max launch range carets.
    -- Launch ranges are ESTIMATES (no F-20 envelope data): AIM-9 0.4..(3 + Vc/250) nm, AIM-7 1..(10 + Vc/100) nm
    local full = st.sel == 3 and 20 or 10
    local vc_kt = P.stt_vc:get()
    local rmin = st.sel == 3 and 1.0 or 0.4
    local rmax = st.sel == 3 and math.min(19.5, math.max(3, 10 + vc_kt / 100)) or math.min(9.5, math.max(1.5, 3 + vc_kt / 250))
    P.rbar:set(r / full)
    P.rmin_rot:set(-rmin / full * 2 * math.pi); P.rmax_rot:set(-rmax / full * 2 * math.pi)
    get_param_handle("WPN_RMIN_NM"):set(rmin); get_param_handle("WPN_RMAX_NM"):set(rmax)
    if st.sel == 2 or st.sel == 3 then
        local in_rng = stt and r >= rmin and r <= rmax
        if st.sel == 3 then
            -- AIM-120 in TWS: SHOOT on the priority-1 track's range
            local sd3 = stations[st.station]
            local act = sd3 and STORE_BY_CODE[sd3.code] and STORE_BY_CODE[sd3.code].active
            if not stt and act and (get_param_handle("RDR_MODE"):get() or 0) == 4 and (get_param_handle("RDR_P1_V"):get() or 0) > 0.5 then
                local r1 = get_param_handle("RDR_P1_RNG"):get() or 0
                in_rng = r1 >= rmin and r1 <= rmax
            end
            shoot = (st.arm and in_rng) and 1 or 0
        end
        if st.sel == 2 then shoot = (st.arm and P.ir_lock:get() > 0.5 and (not stt or in_rng)) and 1 or 0 end
        P.shoot:set(shoot)
    end
    -- AIM-9 seeker cue: where the seeker is pointing (its commanded position), not only where a target is
    P.seek_x:set(P.ir_des_az:get() * 1000); P.seek_y:set(P.ir_des_el:get() * 1000)
    -- guns: lead-computing pipper (gun line +60 mrad above the HUD origin, fig 1-69)
    local gunmode = st.master == 1 and st.sel == 1
    P.gunmode:set(gunmode and 1 or 0)
    local rng_m = stt and r * 1852 or 2000 * 0.3048
    local tas = sens(sensor.getTrueAirSpeed, 200)
    local tof = rng_m / (1036 + tas)
    local q = sens(sensor.getRateOfPitch, 0)
    local rr = sens(sensor.getRateOfYaw, 0)
    local roll = sens(sensor.getRoll, 0)
    local drop = 0.5 * 9.81 * tof * tof / math.max(rng_m, 100) * 1000
    local gx = -rr * tof * 1000 + drop * math.sin(roll)
    local gy = -q * tof * 1000 - drop * math.cos(roll)
    P.gun_x:set(math.max(-150, math.min(150, gx))); P.gun_y:set(math.max(-200, math.min(120, gy)))
    local rng_ft = rng_m * 3.28084
    P.grbar:set(stt and rng_ft / 12000 or 0)
    local inside_min = (gunmode and rng_ft < 500) or ((st.sel == 2 or st.sel == 3) and r < rmin)
    P.brk:set((st.master == 1 and stt and inside_min and vc_kt > 0) and 1 or 0)
    P.tgt_kts:set(P.stt_kts:get())

    P.arm:set(st.arm and 1 or 0)
    -- keep the cockpit master arm switch (PNT_MASTER_ARM, arg 1700) on the real state when it is changed by a key /
    -- HOTAS binding. performClickableAction is ED's way for a device to move its own clickable (A-4E-C uses it the
    -- same way); devices have no set_argument_value. It re-sends MASTER_ARM_SET with the same value: harmless.
    local arm_v = st.arm and 1 or 0
    if arm_v ~= st.arm_arg then
        st.arm_arg = arm_v
        if dev.performClickableAction then pcall(function() dev:performClickableAction(WPN_CMD.MASTER_ARM_SET, arm_v, false) end) end
    end
    P.master:set(st.master)
    P.sel:set(st.sel)
    P.station:set(st.station)
    P.cage:set(st.caged and 1 or 0)
    P.n_aim9:set(count_of(1)); P.n_aim7:set(count_of(2))
    -- AIM-120 on the selected station: HUD shows "AM n" instead of "SP n"
    local sd = stations[st.station]
    local scat = sd and STORE_BY_CODE[sd.code]
    get_param_handle("WPN_SEL_120"):set((st.sel == 3 and scat and scat.active) and 1 or 0)
    P.n_ag:set(count_of(3) + count_of(4) + count_of(7) + count_of(8) + count_of(9))
    P.n_mav:set(count_of(7)); P.n_bomb:set(count_of(3) + count_of(8)); P.n_rkt:set(count_of(4))

    -- ================================================================ A/G
    local ag = st.master == 2
    local o = GEO_OWN()
    sequence_update(o)
    P.tdc:set(ag and st.tdc or 0)
    local cat = STORE_BY_CODE[st.code]
    local kind = SEL_KIND[st.sel]
    local pr, pgm = nil, 0
    if cat then pr, pgm = prog_of(st.code) end
    local tgt = PA.tgt_v:get() > 0.5 and { x = PA.tgt_x:get(), y = PA.tgt_y:get(), z = PA.tgt_z:get() } or nil

    -- HUD target designator diamond: free (slewed) when assigned to the HUD, else over the designated target
    local tdx, tdy = nil, nil
    if tgt then tdx, tdy = GEO_TO_HUD(o, tgt.x, tgt.y, tgt.z) end
    if tdx then st.td_x, st.td_y = tdx, tdy
    elseif ag and st.tdc == 1 then
        if not st.td_init then st.td_x, st.td_y = P_fpm_x(), P_fpm_y(); st.td_init = true end   -- appears in the FPV
        st.td_x = math.max(-190, math.min(190, st.td_x + st.tslew_x * 60 * DT))
        st.td_y = math.max(-200, math.min(180, st.td_y + st.tslew_y * 60 * DT))
    end
    if not (ag and st.tdc == 1) then st.td_init = false end
    P.agtd_v:set((ag and (st.tdc == 1 or tdx)) and 1 or 0)
    P.agtd_x:set(math.max(-200, math.min(200, st.td_x))); P.agtd_y:set(math.max(-210, math.min(200, st.td_y)))
    P.agtd_des:set(tgt and 1 or 0)

    -- delivery mode: MAN (program), AUTO (bombs, target designated, CCIP program), else CCIP
    local bombs = ag and (kind == 3 or kind == 8)
    local man = ag and pr and pr.md == 2 and (kind == 3 or kind == 4 or kind == 8 or st.sel == 1)
    st.auto = bombs and pr and pr.md == 1 and tgt ~= nil
    PA.ag_md:set(not ag and 0 or (man and 2 or (st.auto and 3 or 1)))

    -- ---- CCIP (bombs with drag, rockets / guns straight line): impact point projected into the HUD
    local valid, cx, cy = 0, 0, 0
    local wn, we = wind_of(o)
    local imp = nil
    if ag and not man and (kind == 3 or kind == 8 or kind == 4 or st.sel == 1) then
        if (kind == 3 or kind == 8) and cat then
            local ix, iy, iz, tf = bomb_impact(o, cat.beta or 15000, wn, we)
            if ix then imp = { x = ix, y = iy, z = iz, t = tf } end
        else
            local ix, iy, iz, tf, rr2 = line_impact(o, kind == 4 and 700 or 1036)
            if ix then imp = { x = ix, y = iy, z = iz, t = tf, r = rr2 } end
            local maxr = (kind == 4) and 6500 * 0.3048 or 5500 * 0.3048          -- p 1-118 max range cues
            PA.maxr:set((not ix or rr2 > maxr) and 1 or 0)
        end
        if imp then
            local hx, hy = GEO_TO_HUD(o, imp.x, imp.y, imp.z)
            if hx then cx, cy = hx, hy; valid = 1 end
        end
    end
    if valid == 1 and (cy < -230 or cy > 200 or math.abs(cx) > 200) then valid = 2 end   -- off the glass: clamp
    P.ccip_v:set((valid > 0 and not st.auto) and 1 or 0)
    P.ccip_x:set(math.max(-200, math.min(200, cx))); P.ccip_y:set(math.max(-215, math.min(200, cy)))
    -- displayed impact line: from the FPV to the reticle
    local fx, fy = P_fpm_x(), P_fpm_y()
    local dxl, dyl = cx - fx, cy - fy
    PA.dil_len:set((valid > 0 and not st.auto) and math.sqrt(dxl * dxl + dyl * dyl) or 0)
    PA.dil_rot:set(math.atan2(dxl, -dyl))
    st.flash_t = math.max(0, (st.flash_t or 0) - DT)
    PA.ccip_flash:set(st.flash_t > 0 and (math.floor(st.flash_t * 4) % 2) or 0)

    -- ---- AUTO (p 1-124): release when the bomb's along-track range equals the distance to the target
    local ttg = -1
    if st.auto and cat then
        local ix, iy, iz, tf = bomb_impact(o, cat.beta or 15000, wn, we)
        local gs = math.max(30, o.gs)
        local un, ue = o.vx / gs, o.vz / gs
        local dtn, dte = tgt.x - o.x, tgt.z - o.z
        local d_along = dtn * un + dte * ue
        local r_bomb = ix and ((ix - o.x) * un + (iz - o.z) * ue) or 0
        ttg = (d_along - r_bomb) / gs
        -- steering: track that puts the impact on the target (impact point lateral offset corrected)
        local aim_n, aim_e = tgt.x - (ix and (ix - o.x - un * r_bomb) or 0), tgt.z - (iz and (iz - o.z - ue * r_bomb) or 0)
        local req_trk = math.atan2(aim_e - o.z, aim_n - o.x)
        local err = GEO_WRAP(req_trk - o.trk)
        PA.asl_x:set(math.max(-180, math.min(180, fx + err * 1000)))
        PA.hdg_steer:set(math.max(-80, math.min(80, math.deg(err) * 6)))      -- heading scale 6 mrad / deg
        PA.sec:set(math.max(0, ttg)); PA.tgt:set(math.sqrt(dtn * dtn + dte * dte) / 1852)
        -- release cue: on the ASL 3 deg above the FPV at 15 s to go, moving down from 3 s to zero
        PA.rcue_v:set((ttg <= 15 and ttg > -0.5 and (not rel.done_auto)) and 1 or 0)
        PA.rcue_y:set(fy + 52.4 * math.max(0, math.min(1, ttg / 3)))
        if st.auto_armed and st.release and ttg <= 0 and not rel.done_auto and st.arm then
            start_program(); rel.done_auto = true
        end
    else
        rel.done_auto = false
        PA.rcue_v:set(0)
    end
    PA.auto:set(st.auto and 1 or 0)
    PA.hdg_steer_v:set(st.auto and 1 or 0)

    -- ---- manual depressed reticle (fig 1-80): fixed depression below the boresight (gun line), mils
    PA.man_v:set(man and 1 or 0)
    PA.man_mil:set(pr and pr.dr or 0)
    PA.man_y:set(-(pr and pr.dr or 0))

    -- ---- pullup cue / breakaway X (fig 1-75): cue 3 deg below the FPV; it rises to the FPV as the margin for a
    -- 4 g pullup after 2 s reaction shrinks. Altitude lost: 2 s at the dive rate + 4 g recovery arc
    -- V^2 / (g (n - 1)) (1 - cos gamma). Minimum clearance 500 ft (ESTIMATE).
    local gamma = math.atan2(-o.vy, math.max(o.gs, 1))
    local v = math.sqrt(o.gs * o.gs + o.vy * o.vy)
    local h_req = math.max(0, -o.vy) * 2 + (gamma > 0 and v * v / (9.81 * 3) * (1 - math.cos(gamma)) or 0) + 152
    local margin = (o.agl - h_req) / math.max(150, math.max(0, -o.vy) * 6)
    local pull_on = ag and gamma > 0.02 and (bombs or kind == 4 or st.sel == 1)
    PA.pull_v:set(pull_on and 1 or 0)
    PA.pull_y:set(fy - 52.4 * math.max(0, math.min(1, margin)))
    local brk = pull_on and margin <= 0
    st.blink = ((st.blink or 0) + DT) % 0.5
    PA.brk_ag:set((brk and st.blink < 0.25) and 1 or 0)              -- flashes

    -- ---- Harpoon (what-if): BOL = bearing-only launch on the HUD bearing; RBL = range and bearing from the
    -- radar-designated target. Max range ~67 nm (AGM-84D, public figure).
    PA.hpn_mode:set(st.hpn_rbl and 2 or 1)
    local hr = tgt and math.sqrt((tgt.x - o.x) ^ 2 + (tgt.z - o.z) ^ 2) / 1852 or 0
    PA.hpn_rng:set(hr)
    PA.hpn_inrng:set((kind == 9 and tgt and hr < 67 and hr > 3) and 1 or 0)
    PA.lgb:set((cat and cat.laser) and 1 or 0)
    PA.laser:set(1688)                                       -- DCS default LGB code (bomb code set on the ground)

    -- ---- stores display data
    PA.code:set(st.code); PA.pgm:set(pgm)
    local selpri = 0
    for k2, c in ipairs(priority) do if c == st.code then selpri = k2 end end
    get_param_handle("WPN_SELPRI"):set(selpri)
    PA.p_md:set(pr and pr.md or 0); PA.p_dr:set(pr and pr.dr or 0); PA.p_fz:set(pr and pr.fz or 0)
    PA.p_qty:set(pr and pr.qty or 0); PA.p_mlt:set(pr and pr.mlt or 0); PA.p_int:set(pr and pr.int or 0)
    PA.entry:set(st.entry and 1 or 0); PA.hg:set(st.hot_gun and 1 or 0)
    PA.n_sel:set(st.code > 0 and count_code(st.code) or 0)
    PA.ready:set((st.arm and (st.code > 0 or st.sel == 1)) and 1 or 0)
    st.stores_t = math.max(0, (st.stores_t or 0) - DT)
    PA.stores_auto:set(st.stores_t > 0 and 1 or 0)
    P.gun_l:set(math.floor(st.gun[1])); P.gun_r:set(math.floor(st.gun[2]))
end

need_to_be_closed = false
