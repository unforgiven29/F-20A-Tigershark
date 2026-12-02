-- AN/APG-67 radar controller (F-20A).
-- Detection comes from the avSimpleRadar device (RADAR/apg67.lua), which publishes
-- RADAR_CONTACT_NN_{RANGE,AZIMUTH,ELEVATION,FRIENDLY,VX,VZ}. This device adds the
-- APG-67 behaviour documented by GE / Lockheed Martin:
--   * 90 s from power-on to full operation
--   * modes RWS (look-up/look-down), VS (velocity search), TWS (10 targets),
--     STT, ACM (HUD search, vertical acquisition, boresight)
--   * range scales 10 / 20 / 40 / 80 nm, +/-60 deg azimuth
-- and drives the left-MFD B-scope and the HUD target designator.
local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local sensor = get_base_data()

local NM = 1852.0
local MS_TO_KT = 1.943844
local MAX_CONTACTS = 15
local MAX_TWS = 10
local WARMUP_S = 90
local RANGES = { 10, 20, 40, 80 }

-- ---------------------------------------------------------------- commands (DCS iCommand ids)
local CMD = {
    POWER = 86, LEFT = 88, RIGHT = 89, UP = 90, DOWN = 91, STOP = 235,
    LOCK = 100, NEXT = 102, RANGE_DN = 103, RANGE_UP = 104,
    NAV = 105, BVR = 106, VS = 107, BORE = 108, HELMET = 109, MODE_CYCLE = 285,
}
for _, c in pairs(CMD) do dev:listen_command(c) end

-- ---------------------------------------------------------------- state
local st = {
    power = false, warm = 0.0,           -- warm-up seconds since power-on
    mode = "RWS",                        -- RWS, VS, TWS, ACM_HUD, ACM_VA, ACM_BORE
    range_i = 2,
    tdc_x = 0.0, tdc_y = 0.35,           -- cursor: x = azimuth (-1..1 of 60 deg), y = range fraction
    slew_x = 0.0, slew_y = 0.0,
    lock = nil,                          -- { az, el, range, t_seen, prev_range, closure }
    acm_timer = 0.0,
    t = 0.0,
}

-- ---------------------------------------------------------------- parameters
local function p(n) return get_param_handle(n) end
local P = {
    power = p("APG67_POWER"),
    mode = p("RDR_MODE"),           -- 0 off, 1 warm, 2 RWS, 3 VS, 4 TWS, 5 STT, 6 ACM HUD, 7 ACM VA, 8 ACM BORE
    range = p("RDR_RANGE"),
    warm = p("RDR_WARM"),
    tdc_x = p("RDR_TDC_X"), tdc_y = p("RDR_TDC_Y"),
    scan = p("RDR_SCAN_X"),
    stt_v = p("RDR_STT_V"), stt_rng = p("RDR_STT_RNG"), stt_vc = p("RDR_STT_VC"),
    stt_asp = p("RDR_STT_ASP"), stt_alt = p("RDR_STT_ALT"), stt_hdg = p("RDR_STT_HDG"),
    stt_x = p("RDR_STT_X"), stt_y = p("RDR_STT_Y"),
    hud_td_v = p("HUD_TD_V"), hud_td_x = p("HUD_TD_X"), hud_td_y = p("HUD_TD_Y"),
    hud_rng = p("HUD_TGT_RNG"), hud_vc = p("HUD_TGT_VC"), hud_acm = p("HUD_ACM"),
    -- avSimpleRadar inputs
    tdc_azi = p("RADAR_TDC_AZIMUTH"), tdc_range = p("RADAR_TDC_RANGE"),
    sz_el = p("SCAN_ZONE_ORIGIN_ELEVATION"), sz_az = p("SCAN_ZONE_ORIGIN_AZIMUTH"),
}
local C, OUT = {}, {}
for i = 1, MAX_CONTACTS do
    local k = string.format("_%02d_", i)
    C[i] = { rng = p("RADAR_CONTACT" .. k .. "RANGE"), az = p("RADAR_CONTACT" .. k .. "AZIMUTH"),
             el = p("RADAR_CONTACT" .. k .. "ELEVATION"), fr = p("RADAR_CONTACT" .. k .. "FRIENDLY"),
             vx = p("RADAR_CONTACT" .. k .. "VX"), vz = p("RADAR_CONTACT" .. k .. "VZ"), prev = 0 }
    local o = string.format("RDR_C%02d_", i)
    OUT[i] = { x = p(o .. "X"), y = p(o .. "Y"), v = p(o .. "V"), trend = p(o .. "TREND"), tv = p(o .. "TV") }
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local MODE_ID = { RWS = 2, VS = 3, TWS = 4, ACM_HUD = 6, ACM_VA = 7, ACM_BORE = 8 }
local function scale_m() return RANGES[st.range_i] * NM end

-- ---------------------------------------------------------------- commands
function SetCommand(command, value)
    if command == CMD.POWER then
        st.power = not st.power
        if st.power then st.warm = 0 else st.lock = nil end
    elseif command == CMD.LEFT then st.slew_x = -1
    elseif command == CMD.RIGHT then st.slew_x = 1
    elseif command == CMD.UP then st.slew_y = 1
    elseif command == CMD.DOWN then st.slew_y = -1
    elseif command == CMD.STOP then st.slew_x, st.slew_y = 0, 0
    elseif command == CMD.RANGE_DN then st.range_i = math.max(1, st.range_i - 1)
    elseif command == CMD.RANGE_UP then st.range_i = math.min(#RANGES, st.range_i + 1)
    elseif command == CMD.BVR or command == CMD.NAV then st.mode = "RWS"; st.lock = nil
    elseif command == CMD.MODE_CYCLE then
        st.mode = (st.mode == "RWS") and "TWS" or ((st.mode == "TWS") and "VS" or "RWS")
        st.lock = nil
    elseif command == CMD.VS then st.mode = "ACM_VA"; st.lock = nil; st.range_i = 1
    elseif command == CMD.BORE then st.mode = "ACM_BORE"; st.lock = nil; st.range_i = 1
    elseif command == CMD.HELMET then st.mode = "ACM_HUD"; st.lock = nil; st.range_i = 1
    elseif command == CMD.LOCK then
        if st.lock then st.lock = nil else st.want_lock = true end
    elseif command == CMD.NEXT then
        st.next_target = true
    end
end

-- ---------------------------------------------------------------- helpers
local function contacts_now()
    local list = {}
    for i = 1, MAX_CONTACTS do
        local r = C[i].rng:get()
        if r and r > 1 then
            list[#list + 1] = { i = i, r = r, az = C[i].az:get(), el = C[i].el:get(), fr = C[i].fr:get(),
                                vx = C[i].vx:get(), vz = C[i].vz:get() }
        end
    end
    return list
end

local function closure_of(i, r)
    local prev = C[i].prev
    C[i].prev = r
    if prev and prev > 0 then return (prev - r) / DT end
    return 0
end

local function acquire(c)
    st.lock = { az = c.az, el = c.el, range = c.r, t_seen = st.t, prev_range = c.r, closure = 0, vx = c.vx, vz = c.vz }
end

-- ACM acquisition volumes (azimuth/elevation relative to the boresight, radians) and 10 nm range
local ACM_VOL = {
    ACM_HUD = { az = math.rad(10), el_lo = math.rad(-10), el_hi = math.rad(10) },     -- HUD field of view
    ACM_VA = { az = math.rad(5), el_lo = math.rad(-5), el_hi = math.rad(55) },        -- vertical acquisition
    ACM_BORE = { az = math.rad(3), el_lo = math.rad(-3), el_hi = math.rad(3) },       -- boresight
}

-- ---------------------------------------------------------------- update
function update()
    st.t = st.t + DT
    if st.power then st.warm = math.min(WARMUP_S, st.warm + DT) end
    local ready = st.power and st.warm >= WARMUP_S
    P.power:set(ready and 1 or 0)
    P.warm:set(st.power and (WARMUP_S - st.warm) or 0)
    P.range:set(RANGES[st.range_i])

    -- cursor slew (about 1 screen per 2 s)
    st.tdc_x = clamp(st.tdc_x + st.slew_x * 0.5 * DT * 2, -1, 1)
    st.tdc_y = clamp(st.tdc_y + st.slew_y * 0.5 * DT * 2, 0, 1)
    P.tdc_x:set(st.tdc_x); P.tdc_y:set(st.tdc_y)
    P.tdc_azi:set(st.tdc_x * math.rad(60)); P.tdc_range:set(st.tdc_y * scale_m())
    -- antenna scan position marker (+/-60 deg bar, ~2 s per frame)
    local ph = (st.t % 4.0) / 4.0
    P.scan:set(ph < 0.5 and (-1 + 4 * ph) or (3 - 4 * ph))

    local list = ready and contacts_now() or {}
    local pitch = sensor.getPitch and sensor.getPitch() or 0
    local own_alt_ft = (sensor.getBarometricAltitude and sensor.getBarometricAltitude() or 0) * 3.28084
    local own_hdg = sensor.getHeading and sensor.getHeading() or 0

    -- ---- designation / lock (STT)
    if ready and st.want_lock and not st.lock then
        local best, bd = nil, 0.15
        for _, c in ipairs(list) do
            local x = clamp(c.az / math.rad(60), -1, 1)
            local y = c.r / scale_m()
            local d = math.sqrt((x - st.tdc_x) ^ 2 + (y - st.tdc_y) ^ 2)
            if d < bd then best, bd = c, d end
        end
        if best then acquire(best) end
    end
    st.want_lock = false
    -- ACM: automatic acquisition of the first target inside the volume within 10 nm
    if ready and not st.lock and ACM_VOL[st.mode] then
        local v = ACM_VOL[st.mode]
        for _, c in ipairs(list) do
            if c.r < 10 * NM and math.abs(c.az) < v.az and c.el > v.el_lo and c.el < v.el_hi then acquire(c); break end
        end
    end
    -- track the locked target: nearest contact to the last known position
    if st.lock then
        local best, bd = nil, 1e9
        for _, c in ipairs(list) do
            local d = math.abs(c.r - st.lock.range) / 500 + math.abs(c.az - st.lock.az) / math.rad(3) + math.abs(c.el - st.lock.el) / math.rad(3)
            if d < bd then best, bd = c, d end
        end
        if best and bd < 6 then
            local vc = (st.lock.range - best.r) / DT
            st.lock.closure = st.lock.closure + (vc - st.lock.closure) * 0.1
            st.lock.az, st.lock.el, st.lock.range, st.lock.t_seen = best.az, best.el, best.r, st.t
            st.lock.vx, st.lock.vz = best.vx, best.vz
        elseif st.t - st.lock.t_seen > 2.0 then
            st.lock = nil                                -- track lost
        end
        if st.next_target and #list > 1 then            -- step to the next contact
            table.sort(list, function(a, b) return a.r < b.r end)
            for _, c in ipairs(list) do if c.r > st.lock.range + 200 then acquire(c); break end end
        end
    end
    st.next_target = false
    if not ready then st.lock = nil end

    -- ---- mode parameter
    local mode_id = 0
    if st.power and not ready then mode_id = 1
    elseif ready then mode_id = st.lock and 5 or MODE_ID[st.mode] end
    P.mode:set(mode_id)
    P.hud_acm:set((ready and not st.lock and ACM_VOL[st.mode]) and (mode_id - 5) or 0)

    -- ---- B-scope contacts
    local shown = 0
    for i = 1, MAX_CONTACTS do OUT[i].v:set(0); OUT[i].tv:set(0) end
    if ready and not ACM_VOL[st.mode] or (ready and st.lock) then
        for _, c in ipairs(list) do
            local vc = closure_of(c.i, c.r)
            local show = c.r <= scale_m()
            if st.mode == "VS" and not st.lock then show = show and vc > 0 end   -- velocity search: closing targets only
            if st.mode == "TWS" and shown >= MAX_TWS then show = false end
            if show then
                shown = shown + 1
                local o = OUT[c.i]
                o.x:set(clamp(c.az / math.rad(60), -1, 1))
                o.y:set(clamp(c.r / scale_m(), 0, 1))
                o.v:set(1)
                if st.mode == "TWS" then
                    local tgt_hdg = math.atan2(c.vz, c.vx)
                    o.trend:set(-(tgt_hdg - own_hdg))
                    o.tv:set(1)
                end
            end
        end
    end

    -- ---- STT data
    if st.lock then
        local L = st.lock
        local tgt_hdg = math.atan2(L.vz or 0, L.vx or 0)
        local asp = math.deg((tgt_hdg - (own_hdg + L.az) + math.pi) % (2 * math.pi) - math.pi)   -- 0 = hot
        P.stt_v:set(1)
        P.stt_rng:set(L.range / NM)
        P.stt_vc:set(L.closure * MS_TO_KT)
        P.stt_asp:set(math.abs(180 - math.abs(asp)))
        P.stt_alt:set((own_alt_ft + L.range * math.sin(L.el + pitch) * 3.28084) / 1000)
        P.stt_hdg:set(math.deg(tgt_hdg) % 360)
        P.stt_x:set(clamp(L.az / math.rad(60), -1, 1))
        P.stt_y:set(clamp(L.range / scale_m(), 0, 1))
        -- HUD target designator diamond (milliradians from the boresight, clamped to the HUD field)
        P.hud_td_v:set(1)
        P.hud_td_x:set(clamp(L.az * 1000, -140, 140))
        P.hud_td_y:set(clamp(L.el * 1000, -120, 140))
        P.hud_rng:set(L.range / NM)
        P.hud_vc:set(L.closure * MS_TO_KT)
    else
        P.stt_v:set(0); P.hud_td_v:set(0)
    end
end

need_to_be_closed = false
