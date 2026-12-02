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
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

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
for n = 1, 20 do dev:listen_command(DDI_R_PB0 + n) end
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
        stations[i] = { type = t, count = (ok and info and info.count) or 0, clsid = ok and clsid_of(info) or "" }
        P.st_type[i]:set(t); P.st_count[i]:set(stations[i].count)
    end
end

-- station priority orders (left/right alternating, outboard first for AIM-9, inboard first for AIM-7)
local ORDER = {
    [1] = { 1, 7, 2, 6, 3, 5 },          -- AIM-9
    [2] = { 3, 5, 2, 6, 4 },             -- AIM-7
    [3] = { 2, 6, 3, 5, 4 },             -- bombs
    [4] = { 2, 6, 3, 5, 4 },             -- rockets
    [7] = { 3, 5, 2, 6 },                -- AGM-65 Maverick (wing pylons)
}
-- WPN_SEL code <-> store kind
local SEL_KIND = { [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 7 }
local KIND_SEL = { [1] = 2, [2] = 3, [3] = 4, [4] = 5, [7] = 6 }
local AG_KINDS = { 3, 4, 7 }
local function first_station(kind, after)
    local order = ORDER[kind]; if not order then return 0 end
    local start = 1
    if after and after > 0 then
        for k, s in ipairs(order) do if s == after then start = k + 1 end end
    end
    for n = 0, #order - 1 do
        local s = order[((start - 1 + n) % #order) + 1]
        local d = stations[s]
        if d and d.type == kind and d.count > 0 then
            -- A/G step: same weapon model only
            local prev = after and stations[after]
            if not prev or kind <= 2 or prev.count == 0 or prev.clsid == d.clsid then
                return s
            end
        end
    end
    return 0
end
local function count_of(kind)
    local n = 0
    for i = 1, N_STATIONS do if stations[i] and stations[i].type == kind then n = n + stations[i].count end end
    return n
end

local function request_radar(mode)
    st.rdr_req_n = st.rdr_req_n + 1
    P.rdr_req:set(mode); P.rdr_req_n:set(st.rdr_req_n)
end

local function select_aa(kind)
    st.master = 1
    if kind == 1 then st.sel = 1; st.station = 0; request_radar(1)
    else
        local want = kind == 3 and 2 or 1
        if want == 2 and count_of(2) == 0 then want = 1 end   -- FORWARD with no AIM-7: AIM-9 (manual)
        st.sel = want == 2 and 3 or 2
        st.station = first_station(want)
        request_radar(kind == 3 and 3 or 2)
    end
    if st.station > 0 then dev:select_station(st.station - 1) end
    st.caged = true
end

-- A/G mode select switch (p 1-92): first press = A/G master mode, first-priority weapon; further presses
-- step to the next station carrying the same weapon model.
local function select_ag()
    local kind = SEL_KIND[st.sel]
    if st.master == 2 and kind and kind >= 3 then
        local nxt = first_station(kind, st.station)
        if nxt > 0 then st.station = nxt end
    else
        st.master = 2; st.sel = 1; st.station = 0      -- A/G guns if nothing else
        for _, k in ipairs(AG_KINDS) do
            if count_of(k) > 0 then st.sel = KIND_SEL[k]; st.station = first_station(k); break end
        end
        st.tdc = 3                                     -- designator assigned to the right DDI on A/G entry
    end
    if st.station > 0 then dev:select_station(st.station - 1) end
end
-- stores display weapon select (priority 1/2/3 weapon PBs, fig 1-61): next A/G weapon type
local function next_ag_weapon()
    local cur = SEL_KIND[st.sel]
    local start = 0
    for i, k in ipairs(AG_KINDS) do if k == cur then start = i end end
    for n = 1, #AG_KINDS do
        local k = AG_KINDS[((start + n - 1) % #AG_KINDS) + 1]
        if count_of(k) > 0 then st.sel = KIND_SEL[k]; st.station = first_station(k); dev:select_station(st.station - 1); return end
    end
end

local function set_gun(on)
    if on == st.firing then return end
    st.firing = on
    dispatch_action(nil, on and iCommandPlaneFire or iCommandPlaneFireOff)
end

local function launch_selected()
    if st.station <= 0 then return false end
    local d = stations[st.station]
    if not d or d.count <= 0 then return false end
    dev:launch_station(st.station - 1)
    return true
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

function SetCommand(command, value)
    if command == CMS_CMD.CHAFF then cms_schedule("chaff"); return
    elseif command == CMS_CMD.FLARE then cms_schedule("flare"); return
    elseif command == CMS_CMD.BOTH then cms_schedule("chaff"); cms_schedule("flare"); return
    elseif command == CMS_CMD.STOP then cms.queue = {}; return
    elseif command == CMS_CMD.PROG then cms.prog = (cms.prog % #CMS_PROGS) + 1; return
    elseif command == CMS_CMD.SINGLE_CHAFF then cms_drop("chaff"); return
    elseif command == CMS_CMD.SINGLE_FLARE then cms_drop("flare"); return end
    -- right DDI stores-display pushbuttons (fig 1-61): PB-6/7/8 priority 1/2/3 weapon select, PB-10 gun
    -- select, PB-12 weapons step (STP)
    if command > DDI_R_PB0 and command <= DDI_R_PB0 + 20 then
        if value ~= nil and value < 0.5 then return end      -- clickable release (default_button sends 1 then 0)
        local pb = command - DDI_R_PB0
        if pb >= 6 and pb <= 8 and st.master == 2 then
            local k = AG_KINDS[pb - 5]
            if count_of(k) > 0 then st.sel = KIND_SEL[k]; st.station = first_station(k); dev:select_station(st.station - 1) end
        elseif pb == 10 then st.sel = 1; st.station = 0
        elseif pb == 12 then command = WPN_CMD.WPN_STEP
        else return end
    end
    if command == WPN_CMD.MASTER_ARM_TOGGLE then st.arm = not st.arm
    elseif command == WPN_CMD.AA_GUN then select_aa(1)
    elseif command == WPN_CMD.AA_SRM then select_aa(2)
    elseif command == WPN_CMD.AA_MRM then select_aa(3)
    elseif command == WPN_CMD.AG_MODE then select_ag()
    elseif command == WPN_CMD.NAV_MODE then st.master = 0; st.sel = 0; st.station = 0
    elseif command == WPN_CMD.WPN_STEP then
        if st.master == 2 then next_ag_weapon()
        else
            local kind = SEL_KIND[st.sel]
            if kind then local n = first_station(kind, st.station); if n > 0 then st.station = n; dev:select_station(n - 1) end end
        end
    -- sensor control switch, A/G: assign the target designator (p 1-93). A/A functions are in the radar.
    elseif command == WPN_CMD.SCS_FWD and st.master == 2 then st.tdc = 1
    elseif command == WPN_CMD.SCS_LEFT and st.master == 2 then st.tdc = 2
    elseif command == WPN_CMD.SCS_RIGHT and st.master == 2 then st.tdc = 3
    elseif command == WPN_CMD.TDC_LEFT then st.tslew_x = -1
    elseif command == WPN_CMD.TDC_RIGHT then st.tslew_x = 1
    elseif command == WPN_CMD.TDC_UP then st.tslew_y = 1
    elseif command == WPN_CMD.TDC_DOWN then st.tslew_y = -1
    elseif command == WPN_CMD.TDC_STOP then st.tslew_x, st.tslew_y = 0, 0
    elseif command == WPN_CMD.TDC_DEPRESS and st.master == 2 and st.tdc == 1 then
        -- HUD designation: the diamond position becomes an inertially stabilised target (p 1-92)
        local hdg, pitch = sens(sensor.getHeading, 0), sens(sensor.getPitch, 0)
        st.agt = { az = hdg - st.td_x / 1000, el = pitch + st.td_y / 1000 }
    elseif command == RDR_CMD.UNDESIGNATE and st.master == 2 then st.agt = nil
    elseif command == WPN_CMD.CAGE_TOGGLE then st.caged = not st.caged
    elseif command == WPN_CMD.EMER_JETTISON then dev:emergency_jettison()
    elseif command == WPN_CMD.TRIGGER_ON then
        st.trigger = true
        if st.arm and st.master == 1 and (st.sel == 2 or st.sel == 3) then
            -- AIM-7 (semi-active) needs a radar track; AIM-9 launches caged or uncaged
            if st.sel == 3 and P.stt:get() < 0.5 then st.inhibit_t = 1.0
            elseif launch_selected() then
                scan_stations()
                local kind = st.sel == 3 and 2 or 1
                st.station = first_station(kind, st.station)
                if st.station > 0 then dev:select_station(st.station - 1) end
                st.caged = true
            end
        end
    elseif command == WPN_CMD.TRIGGER_OFF then st.trigger = false
    elseif command == WPN_CMD.RELEASE_ON then
        st.release = true
        -- CCIP / manual delivery: released when the button is pressed (p 1-92). Maverick: launched on the
        -- button; the DCS seeker picks its own target near the launch line of sight.
        local kind = SEL_KIND[st.sel]
        if st.arm and st.master == 2 and kind and kind >= 3 and launch_selected() then
            scan_stations()
            local nxt = first_station(kind, st.station)
            if nxt > 0 then st.station = nxt; dev:select_station(nxt - 1) end
        end
    elseif command == WPN_CMD.RELEASE_OFF then st.release = false
    end
end

function post_initialize()
    scan_stations()
    P.arm:set(0); P.master:set(0); P.cage:set(1)
end

local scan_t = 0
function update()
    cms_update(DT)
    scan_t = scan_t + DT
    if scan_t > 1.0 then scan_t = 0; scan_stations() end

    -- guns: trigger with gun selected and master arm ARM (A/A or A/G)
    local gun_ok = st.arm and st.sel == 1 and st.trigger and (st.gun[1] > 0 or st.gun[2] > 0)
    set_gun(gun_ok)
    if st.firing then
        for g = 1, 2 do st.gun[g] = math.max(0, st.gun[g] - GUN_RATE * DT) end
    end

    -- AIM-9 seeker: caged = boresight, or slaved to the radar line of sight in STT; uncaged = free track
    if st.sel == 2 then
        if st.caged then
            if P.stt:get() > 0.5 then P.ir_des_az:set(P.stt_az:get()); P.ir_des_el:set(P.stt_el:get())
            else P.ir_des_az:set(0); P.ir_des_el:set(0) end
        else
            P.ir_des_az:set(P.ir_az:get()); P.ir_des_el:set(P.ir_el:get())
        end
        P.tone:set(P.ir_lock:get())
    else
        P.tone:set(0)
    end

    -- shoot cue: AIM-7 with STT inside 1..20 nm; AIM-9 with seeker lock (range from radar when available)
    local shoot = 0
    local r = P.stt_rng:get()
    if st.arm and st.sel == 3 and P.stt:get() > 0.5 and r > 1.0 and r < 20.0 then shoot = 1 end
    if st.arm and st.sel == 2 and P.ir_lock:get() > 0.5 and (P.stt:get() < 0.5 or (r > 0.3 and r < 8.0)) then shoot = 1 end
    P.shoot:set(shoot)
    st.inhibit_t = math.max(0, st.inhibit_t - DT)
    P.inhibit:set(st.inhibit_t > 0 and 1 or 0)

    -- ---- HUD A/A symbology
    local stt = P.stt:get() > 0.5
    local missile = st.master == 1 and (st.sel == 2 or st.sel == 3)
    P.ase:set((missile and stt) and 1 or 0)
    -- steering dot: target line of sight scaled into the 49 mrad ASE circle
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
        if st.sel == 3 then shoot = (st.arm and in_rng) and 1 or 0 end
        if st.sel == 2 then shoot = (st.arm and P.ir_lock:get() > 0.5 and (not stt or in_rng)) and 1 or 0 end
        P.shoot:set(shoot)
    end
    P.seek_x:set(P.ir_az:get() * 1000); P.seek_y:set(P.ir_el:get() * 1000)
    -- guns: lead-computing pipper (gun line +60 mrad above the HUD origin, fig 1-69). Bullets lag the
    -- line of sight by the body rotation during the time of flight, plus gravity drop.
    local gunmode = st.master == 1 and st.sel == 1
    P.gunmode:set(gunmode and 1 or 0)
    local rng_m = stt and r * 1852 or 2000 * 0.3048          -- 2,000 ft default without radar range
    local tas = sens(sensor.getTrueAirSpeed, 200)
    local tof = rng_m / (1036 + tas)                          -- M39 muzzle velocity 1,036 m/s (+ own speed)
    local q = sens(sensor.getRateOfPitch, 0)
    local rr = sens(sensor.getRateOfYaw, 0)
    local roll = sens(sensor.getRoll, 0)
    local drop = 0.5 * 9.81 * tof * tof / math.max(rng_m, 100) * 1000   -- mrad, earth vertical
    local gx = -rr * tof * 1000 + drop * math.sin(roll)
    local gy = -q * tof * 1000 - drop * math.cos(roll)
    P.gun_x:set(math.max(-150, math.min(150, gx))); P.gun_y:set(math.max(-200, math.min(120, gy)))
    local rng_ft = rng_m * 3.28084
    P.grbar:set(stt and rng_ft / 12000 or 0)                       -- 12 tics x 1,000 ft (fig 1-67)
    -- breakaway X "inside minimum firing range" (fig 1-67); gun minimum range 500 ft is an ESTIMATE,
    -- missiles use their minimum launch range
    local inside_min = (gunmode and rng_ft < 500) or ((st.sel == 2 or st.sel == 3) and r < rmin)
    P.brk:set((st.master == 1 and stt and inside_min and vc_kt > 0) and 1 or 0)
    P.tgt_kts:set(P.stt_kts:get())

    P.arm:set(st.arm and 1 or 0)
    P.master:set(st.master)
    P.sel:set(st.sel)
    P.station:set(st.station)
    P.cage:set(st.caged and 1 or 0)
    P.n_aim9:set(count_of(1)); P.n_aim7:set(count_of(2)); P.n_ag:set(count_of(3) + count_of(4) + count_of(7))
    P.n_mav:set(count_of(7)); P.n_bomb:set(count_of(3)); P.n_rkt:set(count_of(4))

    -- ---- A/G: HUD target designator diamond and CCIP
    local ag = st.master == 2
    P.tdc:set(ag and st.tdc or 0)
    local hdg, pitch, roll = sens(sensor.getHeading, 0), sens(sensor.getPitch, 0), sens(sensor.getRoll, 0)
    if st.agt then        -- designated: project the stabilised line of sight back into the HUD
        st.td_x = (hdg - st.agt.az) * 1000; st.td_y = (st.agt.el - pitch) * 1000
        -- (heading wrap)
        if st.td_x > 3141 then st.td_x = st.td_x - 6283 elseif st.td_x < -3141 then st.td_x = st.td_x + 6283 end
    elseif ag and st.tdc == 1 then
        st.td_x = math.max(-190, math.min(190, st.td_x + st.tslew_x * 60 * DT))
        st.td_y = math.max(-200, math.min(180, st.td_y + st.tslew_y * 60 * DT))
    end
    P.agtd_v:set((ag and (st.tdc == 1 or st.agt)) and 1 or 0)
    P.agtd_x:set(math.max(-200, math.min(200, st.td_x))); P.agtd_y:set(math.max(-210, math.min(200, st.td_y)))
    P.agtd_des:set(st.agt and 1 or 0)
    -- CCIP (bombs, rockets, A/G guns): impact point of the selected store, drag-free (low-drag bombs) with
    -- fall time from height above ground; rockets/guns fly a short straight-line trajectory (ESTIMATE).
    local kind = SEL_KIND[st.sel]
    local valid = 0
    if ag and (kind == 3 or kind == 4 or st.sel == 1) then
        local agl = sens(sensor.getRadarAltitude, 0)
        if agl <= 1 then agl = sens(sensor.getBarometricAltitude, 0) end
        local vx, vy, vz = 0, 0, 0
        local ok, a, b, c = pcall(function() return sensor.getSelfVelocity() end)
        if ok and a then vx, vy, vz = a, b, c end
        local vh = math.sqrt(vx * vx + vz * vz)
        local g = 9.81
        local t
        if kind == 3 then
            -- h = -vy t + g t^2 / 2  (vy positive up)
            local disc = vy * vy + 2 * g * agl
            t = (vy + math.sqrt(math.max(0, disc))) / g
        else
            local vm = (kind == 4) and (math.sqrt(vh * vh + vy * vy) + 600) or (math.sqrt(vh * vh + vy * vy) + 1036)
            local gamma = math.atan2(vy, math.max(vh, 1))
            t = agl / math.max(30, vm * math.max(0.05, -math.sin(gamma - 0.02)))
            vh = vm * math.cos(gamma); vy = vm * math.sin(gamma)
        end
        if t and t > 0 and t < 60 then
            local dx = vh * t
            local dz = agl                       -- impact is agl below
            local dep = math.atan2(dz, math.max(dx, 1))          -- depression below the horizon
            local beta = sens(sensor.getAngleOfSlide, 0)
            -- elevation relative to boresight in level-wings frame, then rotate by bank
            local ey = (-dep - pitch) * 1000
            local ex = -beta * 1000
            local cr, sr = math.cos(-roll), math.sin(-roll)
            local hx, hy = ex * cr - ey * sr, ex * sr + ey * cr
            if hy > -230 and hy < 200 and math.abs(hx) < 200 then valid = 1 end
            P.ccip_x:set(math.max(-200, math.min(200, hx))); P.ccip_y:set(math.max(-215, math.min(200, hy)))
        end
    end
    P.ccip_v:set(valid)
    P.gun_l:set(math.floor(st.gun[1])); P.gun_r:set(math.floor(st.gun[2]))
end

need_to_be_closed = false
