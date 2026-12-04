-- AGM-65 Maverick seeker and the DDI MAV display.
-- SOURCE STATUS: the F-20A flight manual (NTM 1F-20A-1, 1984) has no Maverick integration; the Maverick is a
-- Northrop secondary-source store. The F-20's DDIs, HOTAS and stores logic derive from the F/A-18A, so this
-- follows the F/A-18A MAV display and HOTAS logic as the most probable F-20 implementation (ESTIMATE):
--   * MAV display (Maverick selected): seeker video, fixed crosshairs with a centre gap, seeker LOS position
--     cue against the gimbal limits, track gates when tracking, BORE / SLAVE / TRACK legends, FOV
--   * cage/uncage switch: caged = seeker on the boresight, or slaved to the designated target (radar / HUD
--     designation, AG_TGT_*); uncaged = TDC slews the seeker when the designator is assigned to this DDI
--   * TDC depress: contrast lock - the seeker tracks the strongest contrast inside the track gate (a vehicle /
--     ship from the Export feed), else it stabilises on the ground point (area track); undesignate breaks track
--   * HUD: seeker LOS circle (where the seeker looks), launch only with the master arm on
-- Seeker video: no game camera is available to a cockpit script, so the picture is SYNTHESISED from the DCS
-- terrain (height, slope lighting, surface type) and the ground objects of the Export feed (commands
-- 4650-4669): TV (A/B) = visible contrast, vehicles dark; IIR (D) = thermal, vehicles / ships hot (white-hot,
-- PB-8 toggles black-hot). Gimbal / FOV / gyro numbers are ESTIMATES from public AGM-65 data.
-- Launch guidance is DCS's own AGM-65: point the seeker and the aircraft so the track is near the launch
-- line of sight (DCS's seeker acquires near the aircraft boresight; it cannot be handed our track).
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
dofile(LockOn_Options.script_path .. "Systems/geo.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local DEG = math.pi / 180
MAV_N = MAV_VIDEO_N                                  -- synthetic video: MAV_N x MAV_N soft dots
local GIMBAL_AZ, GIMBAL_UP, GIMBAL_DN = 30 * DEG, 5 * DEG, 45 * DEG
local SLEW = 4 * DEG                        -- seeker slew rate, rad/s
local GYRO_S = 3.0                          -- seeker ready after selection (gyro run-up), s
local FOV = { A = { 5.0 }, B = { 2.5 }, D = { 6.0, 2.5 } }   -- degrees: A wide, B scene-magnified, D wide / narrow

for c = MAV_PB0 + 1, MAV_PB0 + 20 do dev:listen_command(c) end
for _, c in pairs(MAV_CMD) do dev:listen_command(c) end
for _, c in ipairs({ WPN_CMD.TDC_LEFT, WPN_CMD.TDC_RIGHT, WPN_CMD.TDC_UP, WPN_CMD.TDC_DOWN, WPN_CMD.TDC_STOP, WPN_CMD.TDC_DEPRESS }) do
    dev:listen_command(c)
end
local AGF_BEGIN, AGF_OBJ, AGF_F0, AGF_END = 4650, 4651, 4652, 4669
for c = AGF_BEGIN, AGF_END do dev:listen_command(c) end
local AGF_FIELDS = { "x", "y", "z", "vx", "vz", "id", "kind", "rcs" }
local feed = { building = {}, objs = {}, cur = nil }

local function p(n) return get_param_handle(n) end
local P = {
    sel = p("WPN_SEL"), code = p("WPN_CODE"), arm = p("WPN_ARM"), master = p("WPN_MASTER"),
    tgt_v = p("AG_TGT_V"), tgt_x = p("AG_TGT_X"), tgt_y = p("AG_TGT_Y"), tgt_z = p("AG_TGT_Z"),
    v = p("MAV_V"), ready = p("MAV_READY"), mode = p("MAV_MODE"), track = p("MAV_TRACK"), fov = p("MAV_FOV"),
    narrow = p("MAV_NARROW"), iir = p("MAV_IIR"), bhot = p("MAV_BHOT"), los_x = p("MAV_LOS_X"), los_y = p("MAV_LOS_Y"),
    rng = p("MAV_RNG"), rng_v = p("MAV_RNG_V"), inrng = p("MAV_INRNG"), gate = p("MAV_GATE"),
    hud_v = p("HUD_MAV_V"), hud_x = p("HUD_MAV_X"), hud_y = p("HUD_MAV_Y"),
    cam_x = p("MAV_CAM_X"), cam_y = p("MAV_CAM_Y"),
    hud_dx = p("HUD_MAV_DX"), hud_dy = p("HUD_MAV_DY"), timer = p("MAV_TIMER"),
}
local PX = {}
for i = 1, MAV_N do PX[i] = {}; for j = 1, MAV_N do PX[i][j] = p(string.format("MAVV_%02d_%02d", i, j)) end end

local st = { caged = true, az = 0, el = -2.5 * DEG, sx = 0, sy = 0, track = nil, narrow = false, bhot = false,
             on_t = 0, row = 1 }

local function variant()
    local c = P.code:get() or 0
    if c == 18 then return "D" end
    return "B"                                  -- LAU-117 AGM-65A/B (TV); 65A scene = 5 deg (not distinguished in DCS ids)
end
local function fov_deg()
    local f = FOV[variant()]
    return (st.narrow and f[2]) or f[1]
end

local function feed_command(command, value)
    if command == AGF_BEGIN then feed.building = {}; return true
    elseif command == AGF_OBJ then feed.cur = {}; feed.building[math.floor(value + 0.5)] = feed.cur; return true
    elseif command >= AGF_F0 and command < AGF_F0 + #AGF_FIELDS then
        if feed.cur then feed.cur[AGF_FIELDS[command - AGF_F0 + 1]] = value end; return true
    elseif command == AGF_END then feed.objs = feed.building; return true end
    return false
end

-- seeker az / el in the same projection as the HUD (atan(right / fwd), atan(up / fwd)), radians
local function body_angles(o, x, y, z)
    local f, r, u = GEO_TO_BODY(o, x, y, z)
    f = math.max(f, 1)
    return math.atan(r / f), math.atan(u / f)
end
-- contrast lock: strongest object inside the track gate (1/4 of the FOV), else area track on the ground
local function try_lock(o)
    local gate = fov_deg() * DEG / 4
    local best, bd = nil, gate
    for _, ob in pairs(feed.objs) do
        local oy = (ob.y and ob.y ~= 0) and ob.y or GEO_HEIGHT(ob.x, ob.z)
        local a, e = body_angles(o, ob.x, oy + 1.5, ob.z)
        local d = math.sqrt((a - st.az) ^ 2 + (e - st.el) ^ 2)
        if d < bd and GEO_VISIBLE(o.x, o.y, o.z, ob.x, oy + 2, ob.z) then best, bd = ob, d end
    end
    if best then st.track = { id = best.id, kind = "point" }; return end
    local dn, du, de = GEO_HUD_DIR(o, st.az * 1000, st.el * 1000)
    local x, y, z = GEO_RAYCAST(o, dn, du, de, 30000)
    if x then st.track = { x = x, y = y, z = z, kind = "area" } end
end

function SetCommand(command, value)
    if command == WPN_CMD.TDC_AXIS_X then st.sx = TDC_SHAPE(value); return
    elseif command == WPN_CMD.TDC_AXIS_Y then st.sy = TDC_SHAPE(value); return end
    if feed_command(command, value) then return end
    local o = GEO_OWN()
    if command > MAV_PB0 and command <= MAV_PB0 + 20 then
        if value ~= nil and value < 0.5 then return end
        local pb = command - MAV_PB0
        if pb == 6 and variant() == "D" then st.narrow = not st.narrow          -- FOV WIDE / NARR (IIR)
        elseif pb == 8 and variant() == "D" then st.bhot = not st.bhot          -- WHOT / BHOT polarity
        elseif pb == 10 then st.caged = not st.caged; if st.caged then st.track = nil end end
        return
    end
    if command == MAV_CMD.CAGE then st.caged = not st.caged; if st.caged then st.track = nil end
    elseif command == MAV_CMD.UNDESIGNATE then st.track = nil
    elseif command == WPN_CMD.TDC_LEFT then st.sx = -1
    elseif command == WPN_CMD.TDC_RIGHT then st.sx = 1
    elseif command == WPN_CMD.TDC_UP then st.sy = 1
    elseif command == WPN_CMD.TDC_DOWN then st.sy = -1
    elseif command == WPN_CMD.TDC_STOP then st.sx, st.sy = 0, 0
    elseif command == WPN_CMD.TDC_DEPRESS then
        if st.on_t >= GYRO_S then st.caged = false; try_lock(o) end
    end
end

-- synthetic seeker video, a few rows per frame
local function render_rows(o, n_rows)
    local f = fov_deg() * DEG
    local iir = variant() == "D"
    -- objects in view, as angular blobs
    local blobs = {}
    for _, ob in pairs(feed.objs) do
        local oy = (ob.y and ob.y ~= 0) and ob.y or GEO_HEIGHT(ob.x, ob.z)
        local a, e = body_angles(o, ob.x, oy + 1.5, ob.z)
        if math.abs(a - st.az) < f and math.abs(e - st.el) < f then
            local dist = math.sqrt((ob.x - o.x) ^ 2 + (oy - o.y) ^ 2 + (ob.z - o.z) ^ 2)
            local size = (ob.kind == 3 and 60 or 6) / math.max(dist, 50)                 -- angular half size
            blobs[#blobs + 1] = { a = a, e = e, s = math.max(size, f / MAV_N * 1.0), ship = ob.kind == 3,
                                  vis = GEO_VISIBLE(o.x, o.y, o.z, ob.x, oy + 2, ob.z) }
        end
    end
    for _ = 1, n_rows do
        local i = st.row
        for j = 1, MAV_N do
            local a = st.az + ((j - 0.5) / MAV_N - 0.5) * f
            local e = st.el + (0.5 - (i - 0.5) / MAV_N) * f
            local v
            local dn, du, de = GEO_HUD_DIR(o, a * 1000, e * 1000)
            if du > -0.002 then v = iir and 0.15 or 0.55                                 -- sky
            else
                -- ground point (flat approximation at local height, refined once)
                local h0 = GEO_HEIGHT(o.x, o.z)
                local r = (o.y - h0) / -du
                local x, z = o.x + dn * r, o.z + de * r
                local h = GEO_HEIGHT(x, z)
                r = (o.y - h) / -du; x, z = o.x + dn * r, o.z + de * r
                local surf = GEO_SURFACE(x, z)
                local hx = GEO_HEIGHT(x + 30, z) - GEO_HEIGHT(x - 30, z)
                local hz = GEO_HEIGHT(x, z + 30) - GEO_HEIGHT(x, z - 30)
                local shade = 0.5 + (-hx * 0.6 + -hz * 0.4) / 60                     -- light from the north-west
                local tex = 0.08 * (math.sin(x * 0.013) * math.cos(z * 0.011) + math.sin(x * 0.0041 + z * 0.0037))
                if iir then
                    v = (surf == "sea" or surf == "lake") and 0.15 or (surf == "road" or surf == "runway") and 0.55 or 0.38 + 0.15 * shade
                else
                    v = (surf == "sea" or surf == "lake") and 0.22 or (surf == "road" or surf == "runway") and 0.75 or 0.45 * shade + 0.2
                end
                v = v + tex
            end
            for _, b in ipairs(blobs) do
                if b.vis then
                    local d2 = ((a - b.a) ^ 2 + (e - b.e) ^ 2) / (b.s * b.s)
                    if d2 < 4 then
                        local w = math.exp(-d2)
                        if iir then v = v + (b.ship and 0.5 or 0.9) * w else v = v - 0.45 * w end
                    end
                end
            end
            v = (v - 0.12) / 0.62                                                        -- contrast stretch: use the full grey range
            if iir and st.bhot then v = 1 - v end
            v = v + (math.random() - 0.5) * 0.05                                         -- sensor noise
            PX[i][j]:set(math.max(0, math.min(1, v)))
        end
        st.row = (st.row % MAV_N) + 1
    end
end

function update()
    local o = GEO_OWN()
    local selected = (P.sel:get() or 0) == 6 and (P.master:get() or 0) > 1.5
    st.on_t = selected and math.min(GYRO_S, st.on_t + DT) or 0
    local ready = st.on_t >= GYRO_S
    -- seeker pointing
    local mode = 1                                                  -- 1 BORE, 2 SLAVE, 3 TRACK
    if st.track then
        local x, y, z
        if st.track.kind == "point" then
            local ob = nil
            for _, q in pairs(feed.objs) do if q.id == st.track.id then ob = q end end
            if ob then x, z = ob.x, ob.z; y = ((ob.y and ob.y ~= 0) and ob.y or GEO_HEIGHT(ob.x, ob.z)) + 1.5
            else st.track = nil end                                -- target gone (destroyed / despawned)
        else x, y, z = st.track.x, st.track.y, st.track.z end
        if st.track then
            local a, e = body_angles(o, x, y, z)
            if math.abs(a) > GIMBAL_AZ or e > GIMBAL_UP or e < -GIMBAL_DN or not GEO_VISIBLE(o.x, o.y, o.z, x, y + 1, z) then
                st.track = nil                                      -- gimbal limit / masked: break track
            else st.az, st.el = a, e; mode = 3; st.trk_pos = { x = x, y = y, z = z } end
        end
    end
    if not st.track then
        if st.caged then
            if (P.tgt_v:get() or 0) > 0.5 then
                st.az, st.el = body_angles(o, P.tgt_x:get(), P.tgt_y:get(), P.tgt_z:get()); mode = 2
            else st.az, st.el = 0, -2.5 * DEG end
        else
            st.az = st.az + st.sx * SLEW * DT * (fov_deg() / 5)
            st.el = st.el + st.sy * SLEW * DT * (fov_deg() / 5)
        end
        st.az = math.max(-GIMBAL_AZ, math.min(GIMBAL_AZ, st.az))
        st.el = math.max(-GIMBAL_DN, math.min(GIMBAL_UP, st.el))
    end
    if selected and ready then render_rows(o, 4) end
    -- outputs
    P.v:set(selected and 1 or 0); P.ready:set(ready and 1 or 0); P.timer:set(GYRO_S - st.on_t)
    P.mode:set(mode); P.track:set(mode == 3 and 1 or 0); P.fov:set(fov_deg())
    P.narrow:set(st.narrow and 1 or 0); P.iir:set(variant() == "D" and 1 or 0); P.bhot:set(st.bhot and 1 or 0)
    P.los_x:set(st.az / GIMBAL_AZ); P.los_y:set(st.el >= 0 and st.el / GIMBAL_UP * 0.15 or st.el / GIMBAL_DN)
    -- range to the tracked point / designated target; in range 0.5..12 nm (AGM-65B/D low-altitude ESTIMATE)
    local tp = (mode == 3 and st.trk_pos) or ((P.tgt_v:get() or 0) > 0.5 and { x = P.tgt_x:get(), y = P.tgt_y:get(), z = P.tgt_z:get() })
    if tp then
        local d = math.sqrt((tp.x - o.x) ^ 2 + (tp.y - o.y) ^ 2 + (tp.z - o.z) ^ 2) / 1852
        P.rng:set(d); P.rng_v:set(1); P.inrng:set((mode == 3 and d > 0.5 and d < 12) and 1 or 0)
    else P.rng_v:set(0); P.inrng:set(0) end
    P.gate:set(mode == 3 and 1 or 0)
    -- camera picture window (MFD/pg_mav.lua): shift = seeker direction relative to the body-fixed camera, in video-frame
    -- units (frame half size 0.72 = seeker fov / 2); the camera looks along MAV_CAM.el
    local view = fov_deg() * DEG
    P.cam_x:set(-(st.az) / view * 2 * 0.72); P.cam_y:set(-(st.el - MAV_CAM.el) / view * 2 * 0.72)
    st.diag_t = (st.diag_t or 0) + DT
    if st.diag_t >= 3 and selected and log and log.write then
        st.diag_t = 0
        pcall(log.write, "F20A.MAV", log.INFO, string.format("selected=%s ready=%s ddi_L_page=%s mode=%d fov=%.1f az=%.1f el=%.1f cam_x=%.2f cam_y=%.2f",
            tostring(selected), tostring(ready), tostring(get_param_handle("DDI_L_PAGE"):get()), mode, fov_deg(), st.az / DEG, st.el / DEG,
            P.cam_x:get() or 0, P.cam_y:get() or 0))
    end
    -- HUD seeker LOS cue
    P.hud_v:set(selected and 1 or 0)   -- marker shows as soon as MAV is selected
    -- the combiner only shows about +/-73 mrad: pin the cue to the glass edge when the seeker looks further off
    -- (it used to be clamped to +/-200 mrad, so a slaved / slewed seeker drew the cue outside the glass = invisible)
    P.hud_x:set(math.max(-200, math.min(200, st.az * 1000))); P.hud_y:set(math.max(-210, math.min(200, st.el * 1000)))
    -- the combiner only shows about +/-73 mrad: the drawn cue (HUD_MAV_DX/DY) is pinned to the glass edge, so a seeker
    -- slewed / slaved far off boresight still shows a cue (HUD_MAV_X/Y stay the true angles)
    P.hud_dx:set(math.max(-62, math.min(62, st.az * 1000))); P.hud_dy:set(math.max(-62, math.min(62, st.el * 1000)))
end

need_to_be_closed = false
