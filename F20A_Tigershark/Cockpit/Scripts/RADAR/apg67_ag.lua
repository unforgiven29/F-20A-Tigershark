-- AN/APG-67 air-to-ground modes (F-20A), from NTM 1F-20A-1 pp 1-101..1-103, 1-128..1-133, figs 1-65, 1-66, 1-76,
-- 1-79, 1-81..1-84:
--   MAP   real-beam ground map, PPI with radials at 30/60 deg and range arcs; range 5..80 nm; scan 20/60/120 deg;
--         receiver video gain PB-1 / PB-2; EXP (PB-6) 4:1 expansion centred on the stabilised target marker
--         (up to 30 deg x 1/4 range, 10..80 nm scales, 2-8 s delay); DBS (PB-7) Doppler beam sharpening, 40:1
--         azimuth resolution more than 15 deg off track, real beam inside 15 deg, 5 / 2.5 / 1.25 nm patch
--         (scale > 15 / 8..16 / < 8 nm), 10 or 20 nm scales; FRZ (PB-9) freeze with own-aircraft symbol, ERS (PB-8)
--   SEA   as MAP with sea-state motion filtered out (sea clutter suppressed, land and ships)
--   GMTI  ground moving targets >= 5 kt, all returns the same size; TRK (PB-10) boxed automatically; INTL
--         (PB-16) interleave: MAP video under the movers; scan 20/60/90 deg; channel PB-5
--   SEA2  sea moving targets >= 5 kt (as GMTI over water)
--   MTT   moving target track: entered by designating a mover with TRK boxed; B-sweep centred on the target;
--         lost track -> 4 s memory, re-acquisition search, then back to GMTI / SEA2
--   AGR   air-to-ground ranging: slant range along the HUD target designator line of sight (TD on the HUD),
--         RNG / AZ / ELV readouts and the A/G ranging target box
--   designation: DDI cursor (TDC press) -> inertially stabilised target marker; or HUD diamond (weapons.lua
--   forwards AG_CMD.HUD_DESIGNATE). The designated point (AG_TGT_*) drives AUTO delivery and the HUD diamond.
-- Radar video is computed from the DCS terrain (height, surface type, line of sight): reflectivity from
-- the incidence angle on the local slope, surface type, shadowing, receiver gain and noise, smeared over the
-- real beam width (3.4 deg, ESTIMATE for the APG-67 ~0.7 m antenna at X band). Ground vehicles / ships come
-- from the Export feed (Scripts/F20A_RadarExport.lua, commands 4650-4669). Reflectivity numbers are ESTIMATES.
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
dofile(LockOn_Options.script_path .. "Systems/geo.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)
local sensor = get_base_data()

local NM, DEG = 1852.0, math.pi / 180
local RANGES = { 5, 10, 20, 40, 80 }
local AZ_MAP = { 20, 60, 120 }
local AZ_MTI = { 20, 60, 90 }
local BEAM = 3.4 * DEG
local SCAN_RATE = 50                       -- deg/s (ESTIMATE)
NR, NA = AGV_NR, AGV_NA                    -- video cells: range bins x azimuth bins (PPI covers +/-60 deg), soft dots
local MOVERS = 16
local MDV_KT = 5                           -- minimum detectable velocity (p 1-130)

-- commands
local CMD = { LEFT = 88, RIGHT = 89, UP = 90, DOWN = 91, STOP = 235, LOCK = 100, RANGE_UP = 104, RANGE_DN = 103 }   -- radar cursor iCommands (as apg67_ctl.lua)
for _, c in pairs(CMD) do dev:listen_command(c) end
for _, c in pairs(AG_CMD) do dev:listen_command(c) end
for n = 1, 20 do dev:listen_command(RDR_PB0 + n) end
for _, c in ipairs({ WPN_CMD.TDC_LEFT, WPN_CMD.TDC_RIGHT, WPN_CMD.TDC_UP, WPN_CMD.TDC_DOWN, WPN_CMD.TDC_STOP,
                     WPN_CMD.TDC_DEPRESS, RDR_CMD.UNDESIGNATE, RDR_CMD.DECLUTTER }) do dev:listen_command(c) end
local AGF_BEGIN, AGF_OBJ, AGF_F0, AGF_END = 4650, 4651, 4652, 4669
for c = AGF_BEGIN, AGF_END do dev:listen_command(c) end
local AGF_FIELDS = { "x", "y", "z", "vx", "vz", "id", "kind", "rcs" }

local function p(n) return get_param_handle(n) end
local P = {
    domain = p("RDR_DOMAIN"), mode = p("AGR_MODE"), range = p("AGR_RANGE"), azw = p("AGR_AZW"), gain = p("AGR_GAIN"),
    chan = p("AGR_CHAN"), exp = p("AGR_EXP"), dbs = p("AGR_DBS"), frz = p("AGR_FRZ"), trk = p("AGR_TRK"), intl = p("AGR_INTL"),
    dcl = p("AGR_DCL"), view = p("AGR_VIEW"), cur_x = p("AGR_CUR_X"), cur_y = p("AGR_CUR_Y"), cur_v = p("AGR_CUR_V"),
    cur_hair = p("AGR_CUR_HAIR"), mk_v = p("AGR_MK_V"), mk_x = p("AGR_MK_X"), mk_y = p("AGR_MK_Y"),
    sweep = p("AGR_SWEEP"), scan_l = p("AGR_SCAN_L"), scan_r = p("AGR_SCAN_R"), opt_el = p("AGR_OPT_EL"),
    ac_v = p("AGR_AC_V"), ac_x = p("AGR_AC_X"), ac_y = p("AGR_AC_Y"), brg = p("AGR_TGT_BRG"), brg_v = p("AGR_TGT_BRG_V"),
    mtt = p("AGR_MTT"), mtt_x = p("AGR_MTT_X"), mtt_y = p("AGR_MTT_Y"), mtt_mem = p("AGR_MTT_MEM"),
    agr = p("AGR_AGR"), agr_rng = p("AGR_RNG_FT"), agr_az = p("AGR_AZ"), agr_el = p("AGR_ELV"),
    ready = p("AGR_READY"), tdc_here = p("AGR_TDC_HERE"),
    tgt_v = p("AG_TGT_V"), tgt_x = p("AG_TGT_X"), tgt_y = p("AG_TGT_Y"), tgt_z = p("AG_TGT_Z"), agr_m = p("AG_AGR_RNG"),
    exp_pend = p("AGR_EXP_PEND"),
}
local VID = {}
for i = 1, NR do VID[i] = {}; for j = 1, NA do VID[i][j] = p(AGV_KEY(i, j)) end end
-- (cells are published 0..1 as the dot opacity)
local MV = {}
for k = 1, MOVERS do MV[k] = { x = p(string.format("AGM%02d_X", k)), y = p(string.format("AGM%02d_Y", k)), v = p(string.format("AGM%02d_V", k)) } end
local P_WPN_MASTER, P_WPN_TDC = p("WPN_MASTER"), p("WPN_TDC")
local P_AGTD_X, P_AGTD_Y = p("HUD_AGTD_X"), p("HUD_AGTD_Y")
local P_READY = p("APG67_POWER")
local P_ELEV = p("RDR_ELEV")

local st = {
    domain = 0, mode = "MAP", range_i = 3, az_i = 3, gain = 5, chan = 1, exp = false, dbs = false, frz = false,
    trk = true, intl = false, dcl = false, cur_x = 0.0, cur_y = 0.5, slew_x = 0, slew_y = 0, hair = false,
    tgt = nil, view_t = 0, sweep = 0, sweep_dir = 1, scan_n = 0, frz_ref = nil,
    mtt = nil, prev_master = 0, t = 0,
}
local raw = {}                                -- [i][j] = point reflectivity (before the beam)
local video = {}                              -- [i][j] = displayed intensity 0..1 (beam-smeared, log video)
local pub = {}                             -- last value published per cell (only changes are sent)
for i = 1, NR do raw[i] = {}; video[i] = {}; pub[i] = {}; for j = 1, NA do raw[i][j] = 0; video[i][j] = 0; pub[i][j] = -1 end end
local feed = { building = {}, objs = {}, cur = nil, t = -1e9 }

-- ---------------------------------------------------------------- helpers
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function scale_m() return RANGES[st.range_i] * NM end
local function mti() return st.mode == "GMTI" or st.mode == "SEA2" end
local function az_list() return mti() and AZ_MTI or AZ_MAP end
local function az_width() return az_list()[st.az_i] end
-- display view: 0 PPI, 1 EXP, 2 DBS, 3 MTT, 4 AGR
local function view()
    if st.mtt then return 3 end
    if st.agr then return 4 end
    if st.tgt and st.view_t <= 0 then
        if st.dbs then return 2 elseif st.exp then return 1 end
    end
    return 0
end
-- area mapped by the video cells: returns function(i, j) -> az (rad, relative to the aircraft track), ground range
local function cell_geometry(o)
    local v = view()
    if (v == 1 or v == 2) and st.tgt then
        local dn, de = st.tgt.x - o.x, st.tgt.z - o.z
        local tr = math.sqrt(dn * dn + de * de)
        local taz = GEO_WRAP(math.atan2(de, dn) - o.trk)
        if v == 1 then                                   -- EXP: 4:1, <= 30 deg x 1/4 of the range
            local half_r = scale_m() / 8
            local half_a = math.min(15 * DEG, math.atan(scale_m() / 8 / math.max(tr, 100)) * 1.5)
            return function(i, j)
                return taz + ((j - 0.5) / NA * 2 - 1) * half_a, tr + ((i - 0.5) / NR * 2 - 1) * half_r
            end, half_a, half_r, taz, tr
        else                                             -- DBS patch: square, side by range scale (p 1-130)
            local nmi = RANGES[st.range_i]
            local side = (nmi > 15 and 5 or (nmi >= 8 and 2.5 or 1.25)) * NM
            return function(i, j)
                local cx = ((j - 0.5) / NA - 0.5) * side         -- cross-range
                local cy = ((i - 0.5) / NR - 0.5) * side         -- down-range
                local r = tr + cy
                return taz + math.atan(cx / math.max(r, 100)), r
            end, side, side, taz, tr
        end
    end
    local rmax = scale_m()
    return function(i, j) return ((j - 0.5) / NA * 2 - 1) * 60 * DEG, (i - 0.5) / NR * rmax end
end

-- reflectivity of a ground cell (0..1+) seen from o; az relative to track
local SURF = { land = 0.55, road = 0.35, runway = 0.08, lake = 0.04, sea = 0.30 }
-- 4/3-earth radius (standard radio refraction) for the earth-curvature drop and the radar horizon
local RE43 = 6371000 * 4 / 3
local BEAM_EL = 5.4 * DEG                                   -- elevation beamwidth (APG-67 public figure, as apg67_ctl.lua)
local function point_return(o, az, gr, res_az)
    local brg = o.trk + az
    local cb, sb = math.cos(brg), math.sin(brg)
    local x, z = o.x + cb * gr, o.z + sb * gr
    local h = GEO_HEIGHT(x, z) - gr * gr / (2 * RE43)        -- earth curvature: the ground falls away with range
    local slant = math.sqrt(gr * gr + (o.y - h) ^ 2)
    if slant > scale_m() * 1.5 + 1000 then return 0 end
    -- local slope along the line of sight (100 m baseline) -> incidence
    local hb = GEO_HEIGHT(x - cb * 100, z - sb * 100) - (gr - 100) ^ 2 / (2 * RE43)
    local slope = (h - hb) / 100                                -- rising away from the radar = facing it
    local graze = math.atan2(o.y - h, math.max(gr, 1))
    if graze <= 0 then return 0 end                             -- beyond the radar horizon
    -- elevation beam. Above the beam centre (farther ranges) a two-way gaussian, 5.4 deg: the far edge of the map fades
    -- as the beam leaves the ground. Below it (nearer, steeper) the ground-map beam is shaped cosecant-squared, so the
    -- return falls only as (sin dep0 / sin graze)^2, floored at 0.5 (shaped / spoiled beam, ESTIMATE). Sidelobes 0.03.
    local dep0 = st.ant_dep or graze
    local off = graze - dep0
    local beam_g
    if off <= 0 then beam_g = math.max(0.03, math.exp(-5.55 * (off / BEAM_EL) ^ 2))
    else beam_g = math.max(0.5, math.min(1, (math.sin(math.max(dep0, 0.005)) / math.sin(graze)) ^ 2 * 4)) end
    local inc = graze + math.atan(slope)                       -- angle between the beam and the local surface
    local surf = GEO_SURFACE(x, z)
    local refl = SURF[surf] or 0.5
    if surf == "sea" and (st.mode == "SEA" or st.mode == "SEA2") then refl = 0.015 end   -- sea-state filtered
    -- clutter ~ sin(incidence); sensitivity-time control normalises flat ground with range (divide by the
    -- flat-ground value sin(grazing)), so slopes facing the radar stand out and back slopes go dark
    local r = 0.5 * refl * (math.max(0, math.sin(inc)) / math.max(math.sin(math.max(graze, 0.005)), 0.02)) ^ 0.8
    r = r * beam_g
    if not GEO_VISIBLE(o.x, o.y, o.z, x, GEO_HEIGHT(x, z) + 3, z) then r = 0 end     -- radar shadow (terrain)
    -- discretes (vehicles, ships) inside the resolution cell
    local cell_r = math.max(res_az * gr, 150)
    for _, ob in pairs(feed.objs) do
        local dx, dz = ob.x - x, ob.z - z
        if math.abs(dx) < cell_r and math.abs(dz) < cell_r then
            r = r + (ob.kind == 3 and 2.0 or 0.6) * math.min(1, (ob.rcs or 20) / 20)
        end
    end
    return r
end
-- a display cell spans several range bins: peak-detected video shows the stronger of 2 samples across it
local function cell_return(o, az, gr, res_az, dr)
    if not dr or dr < 300 then return point_return(o, az, gr, res_az) end
    return math.max(point_return(o, az, gr - dr / 4, res_az), point_return(o, az, gr + dr / 4, res_az))
end
-- log video with receiver gain (PB-1/2, ~3 dB steps) and Rayleigh-like speckle
local function log_video(r)
    if r <= 0 then return 0 end
    local g = 2 ^ ((st.gain - 5) / 2)
    local sp = math.sqrt(-math.log(math.max(1e-3, math.random()))) * 0.8      -- speckle, mean ~0.7
    local v = math.log10(1 + 12 * r * g * sp) / math.log10(1 + 12 * 1.6)
    return math.max(0, math.min(1, v))
end

-- ---------------------------------------------------------------- feed (ground / sea objects)
local function feed_command(command, value)
    if command == AGF_BEGIN then feed.building = {}; return true
    elseif command == AGF_OBJ then feed.cur = {}; feed.building[math.floor(value + 0.5)] = feed.cur; return true
    elseif command >= AGF_F0 and command < AGF_F0 + #AGF_FIELDS then
        if feed.cur then feed.cur[AGF_FIELDS[command - AGF_F0 + 1]] = value end; return true
    elseif command == AGF_END then feed.objs = feed.building; feed.t = st.t; return true end
    return false
end

-- ---------------------------------------------------------------- designation
local function designate_ground(x, z)
    st.tgt = { x = x, y = GEO_HEIGHT(x, z), z = z }
    st.view_t = 2 + 6 * math.random()                            -- EXP / DBS: 2..8 s before the display expands
end
local function designate_cursor(o)
    local v = view()
    local geo = cell_geometry(o)
    local az, gr
    if v == 0 then az, gr = st.cur_x * 60 * DEG, st.cur_y * scale_m()
    else az, gr = geo((st.cur_y * NR) + 0.5, ((st.cur_x + 1) / 2 * NA) + 0.5) end
    local brg = o.trk + az
    local x, z = o.x + math.cos(brg) * gr, o.z + math.sin(brg) * gr
    -- GMTI / SEA2 with TRK: lock the nearest mover inside the cursor gate -> MTT
    if mti() and st.trk then
        local best, bd = nil, 1500
        for _, ob in pairs(feed.objs) do
            local spd = math.sqrt((ob.vx or 0) ^ 2 + (ob.vz or 0) ^ 2) * 1.943844
            local d = math.sqrt((ob.x - x) ^ 2 + (ob.z - z) ^ 2)
            if spd >= MDV_KT and d < bd then best, bd = ob, d end
        end
        if best then st.mtt = { id = best.id, x = best.x, z = best.z, vx = best.vx or 0, vz = best.vz or 0, mem = 0, reacq = 0 }; designate_ground(best.x, best.z); return end
    end
    designate_ground(x, z)
end
local function designate_hud(o)
    local dn, du, de = GEO_HUD_DIR(o, P_AGTD_X:get() or 0, P_AGTD_Y:get() or 0)
    local x, y, z = GEO_RAYCAST(o, dn, du, de, 60000)
    if x then st.tgt = { x = x, y = y, z = z }; st.agr = true; st.view_t = 0 end
end
local function undesignate()
    if st.mtt then st.mtt = nil; return end                     -- reject MTT -> previous GMTI / SEA2
    st.tgt = nil; st.agr = false
end

-- ---------------------------------------------------------------- commands
-- A/G radar DDI pushbuttons (fig 1-65)
local function pb(n, o)
    if n == 1 and not mti() then st.gain = math.max(1, st.gain - 1)
    elseif n == 2 and not mti() then st.gain = math.min(9, st.gain + 1)
    elseif n == 3 then                                          -- MAP -> GMTI -> SEA -> SEA2 (boxed)
        st.mode = ({ MAP = "GMTI", GMTI = "SEA", SEA = "SEA2", SEA2 = "MAP" })[st.mode]
        st.mtt = nil; st.trk = mti(); st.exp = false; st.dbs = false; st.intl = false
        st.az_i = math.min(st.az_i, 3)
    elseif n == 4 and (P_WPN_MASTER:get() or 0) < 0.5 then st.domain = 0             -- A/A search (NAV only)
    elseif n == 5 and mti() then st.chan = (st.chan % 4) + 1
    elseif n == 6 and not mti() then
        if st.dbs and RANGES[st.range_i] == 5 then return end
        if RANGES[st.range_i] >= 10 then st.exp = not st.exp; st.dbs = false; st.view_t = st.tgt and 2 + 6 * math.random() or 0 end
    elseif n == 7 and not mti() then
        if RANGES[st.range_i] == 10 or RANGES[st.range_i] == 20 or st.dbs then
            st.dbs = not st.dbs; st.exp = false; st.view_t = st.tgt and 2 + 6 * math.random() or 0
        end
    elseif n == 8 and st.frz then for i = 1, NR do for j = 1, NA do video[i][j] = 0 end end; st.erased = true
    elseif n == 9 and not st.mtt then
        st.frz = not st.frz
        if st.frz then st.frz_ref = { x = o.x, z = o.z, trk = o.trk } else st.frz_ref = nil; st.erased = false end
    elseif n == 10 and mti() then st.trk = not st.trk
    elseif n == 11 and not st.exp and not st.dbs then st.range_i = (st.range_i % #RANGES) + 1
    elseif n == 12 and not st.exp and not st.dbs then st.range_i = ((st.range_i - 2) % #RANGES) + 1
    elseif n == 16 and st.mode == "GMTI" then st.intl = not st.intl
    elseif n == 17 then st.dcl = not st.dcl
    elseif n == 19 and not st.exp and not st.dbs then st.az_i = (st.az_i % 3) + 1
    end
end

function SetCommand(command, value)
    if command == WPN_CMD.TDC_AXIS_X then st.slew_x = TDC_SHAPE(value); return
    elseif command == WPN_CMD.TDC_AXIS_Y then st.slew_y = TDC_SHAPE(value); return end
    if feed_command(command, value) then return end
    local o = GEO_OWN()
    if command > RDR_PB0 and command <= RDR_PB0 + 20 then
        if value ~= nil and value < 0.5 then return end
        pb(command - RDR_PB0, o); return
    end
    if command == AG_CMD.DOMAIN_AG then st.domain = 1
    elseif command == AG_CMD.DOMAIN_AA then st.domain = 0
    elseif command == AG_CMD.HUD_DESIGNATE then designate_hud(o)
    elseif command == AG_CMD.UNDESIGNATE or command == RDR_CMD.UNDESIGNATE then undesignate()
    elseif st.domain ~= 1 then return
    elseif command == CMD.LEFT or command == WPN_CMD.TDC_LEFT then st.slew_x = -1
    elseif command == CMD.RIGHT or command == WPN_CMD.TDC_RIGHT then st.slew_x = 1
    elseif command == CMD.UP or command == WPN_CMD.TDC_UP then st.slew_y = 1
    elseif command == CMD.DOWN or command == WPN_CMD.TDC_DOWN then st.slew_y = -1
    elseif command == CMD.STOP or command == WPN_CMD.TDC_STOP then st.slew_x, st.slew_y = 0, 0
    elseif command == CMD.LOCK or command == WPN_CMD.TDC_DEPRESS then
        if (P_WPN_TDC:get() or 0) == 1 then designate_hud(o) else designate_cursor(o) end
    elseif command == CMD.RANGE_UP then pb(11, o)
    elseif command == CMD.RANGE_DN then pb(12, o)
    elseif command == RDR_CMD.DECLUTTER then st.dcl = not st.dcl
    end
end

-- ---------------------------------------------------------------- update
-- PPI on the DDI face: apex at the bottom centre, radius = range scale (fig 1-81); EXP / DBS use a rectangle
APEX_Y, PPI_R, RECT_H = -0.70, 1.40, 0.70
local function face(x, y) return x * PPI_R, APEX_Y + y * PPI_R end
local function on_face(fx, fy) return math.abs(fx) <= 0.68 and fy <= 0.72 and fy >= APEX_Y - 0.01 end
local function to_ppi(o, x, z, ref)
    -- world point -> PPI display (apex 0,0; radius 1 = range scale; x = sin az, y = cos az)
    local r = ref or o
    local dn, de = x - r.x, z - r.z
    local az = GEO_WRAP(math.atan2(de, dn) - r.trk)
    local gr = math.sqrt(dn * dn + de * de) / scale_m()
    return gr * math.sin(az), gr * math.cos(az), az, gr
end

function update()
    st.t = st.t + DT
    local o = GEO_OWN()
    local master = P_WPN_MASTER:get() or 0
    -- domain follows the master mode (A/G -> A/G radar, A/A -> A/A); NAV keeps the pilot's choice
    if master ~= st.prev_master then
        if master > 1.5 then st.domain = 1; st.mode = (st.mode == "SEA" or st.mode == "SEA2") and st.mode or "MAP"
        elseif master > 0.5 then st.domain = 0 end
        st.prev_master = master
    end
    P.domain:set(st.domain)
    local ready = (P_READY:get() or 0) > 0.5
    P.ready:set(ready and 1 or 0)

    -- cursor (PPI: x = azimuth -1..1 of +/-60 deg, y = range fraction 0..1)
    st.cur_x = clamp(st.cur_x + st.slew_x * DT * 0.6, -1, 1)
    st.cur_y = clamp(st.cur_y + st.slew_y * DT * 0.5, 0, 1)
    local tdc = P_WPN_TDC:get() or 0
    P.tdc_here:set((st.domain == 1 and (master < 1.5 or tdc >= 2)) and 1 or 0)

    -- ---- MTT: follow the tracked mover; lost -> 4 s memory -> re-acquisition -> previous search mode
    if st.mtt then
        local m = st.mtt
        local ob = nil
        for _, x in pairs(feed.objs) do if x.id == m.id then ob = x end end
        local spd = 0                                          -- MTT keeps the track while the RADIAL speed is above the MDV
        if ob then
            local dn, de = ob.x - o.x, ob.z - o.z
            local dd = math.max(1, math.sqrt(dn * dn + de * de))
            spd = math.abs(((ob.vx or 0) * dn + (ob.vz or 0) * de) / dd) * 1.943844
        end
        if ob and spd >= MDV_KT and ready then m.x, m.z, m.vx, m.vz, m.mem = ob.x, ob.z, ob.vx or 0, ob.vz or 0, 0
        else
            m.mem = m.mem + DT
            m.x, m.z = m.x + m.vx * DT, m.z + m.vz * DT                -- predicted position
            if m.mem > 4 then
                m.reacq = m.reacq + DT
                local best = nil
                for _, x in pairs(feed.objs) do
                    local s = math.sqrt((x.vx or 0) ^ 2 + (x.vz or 0) ^ 2) * 1.943844
                    if s >= MDV_KT and math.sqrt((x.x - m.x) ^ 2 + (x.z - m.z) ^ 2) < 600 then best = x end
                end
                if best then m.id = best.id; m.mem = 0; m.reacq = 0
                elseif m.reacq > 4 then st.mtt = nil end
            end
        end
        if st.mtt then st.tgt = { x = m.x, y = GEO_HEIGHT(m.x, m.z), z = m.z } end
    end
    -- HUD-designated / AGR: the TD on the HUD keeps ranging (p 1-124)
    if st.agr and tdc ~= 1 then st.agr = false end
    st.view_t = math.max(0, st.view_t - DT)

    -- ---- antenna elevation: the pilot's tilt (RDR_ELEV, shared with the A/A radar) or, while it is left at 0, automatic
    -- tilt to the optimum (beam centre on the middle of the displayed range, p 1-102). Depression angle, + = down.
    local opt_dep = math.atan2(math.max(o.agl, 0), 0.5 * scale_m())
    local tilt = P_ELEV:get() or 0
    st.ant_dep = (math.abs(tilt) < 0.5) and opt_dep or (-tilt * DEG + o.pitch)
    -- ---- antenna sweep and video
    local half = az_width() / 2
    local scan_c = 0
    if az_width() <= 60 then scan_c = clamp(st.cur_x * 60, -60 + half, 60 - half) end
    if st.tgt then
        local _, _, taz = to_ppi(o, st.tgt.x, st.tgt.z); scan_c = clamp(taz / DEG, -60 + half, 60 - half)
        if view() ~= 0 then half = 15 end
    end
    if not st.frz and ready and st.domain == 1 then
        local a0 = scan_c + st.sweep
        st.sweep = st.sweep + st.sweep_dir * SCAN_RATE * DT
        if st.sweep > half or st.sweep < -half then
            st.sweep = clamp(st.sweep, -half, half); st.sweep_dir = -st.sweep_dir; st.scan_n = st.scan_n + 1
        end
        local a1 = scan_c + st.sweep
        local lo, hi = math.min(a0, a1) - 1, math.max(a0, a1) + 1
        local geo = cell_geometry(o)
        local v = view()
        if st.last_mode ~= st.mode or st.last_view ~= v then               -- new picture
            for i = 1, NR do for j = 1, NA do video[i][j] = 0; raw[i][j] = 0 end end
            st.last_mode, st.last_view = st.mode, v
        end
        if v == 0 then                                                      -- nothing outside the scan sector
            for j = 1, NA do
                local azj = ((j - 0.5) / NA * 2 - 1) * 60
                if azj < scan_c - half - 3 or azj > scan_c + half + 3 then for i = 1, NR do video[i][j] = 0; raw[i][j] = 0 end end
            end
        end
        local show_map = not mti() or (st.mode == "GMTI" and st.intl)
        local dirty = {}
        for j = 1, NA do
            local az_mid = select(1, geo(NR / 2, j)) / DEG
            if az_mid >= lo and az_mid <= hi then
                dirty[j] = true
                for i = 1, NR do
                    local az, gr = geo(i, j)
                    local r = 0
                    if show_map and gr > 0 then
                        local dr = (v == 0) and scale_m() / NR or 0
                        r = cell_return(o, az, gr, BEAM, dr)
                    end
                    raw[i][j] = r
                end
            end
        end
        -- beam: real-beam azimuth smear (gaussian, 3.4 deg between half-power points); DBS 40:1 sharper more
        -- than 15 deg off track. Range resolution is fine (pulse compression): no smear in range.
        for j in pairs(dirty) do
            for jj = math.max(1, j - 3), math.min(NA, j + 3) do dirty[jj] = true end
        end
        for j in pairs(dirty) do
            local az_j = select(1, geo(NR / 2, j))
            local cw = math.abs(select(1, geo(NR / 2, math.min(NA, j + 1))) - select(1, geo(NR / 2, math.max(1, j - 1)))) / 2 + 1e-6
            local res = BEAM
            if v == 2 and math.abs(az_j) > 15 * DEG then res = BEAM / 40 end
            local sig = res / 2.355 / cw                                   -- sigma in cells
            local span = math.min(6, math.ceil(2.5 * sig))
            for i = 1, NR do
                local acc, wsum = 0, 0
                for k = -span, span do
                    local jj = j + k
                    if jj >= 1 and jj <= NA then
                        local w = (sig < 0.3) and (k == 0 and 1 or 0) or math.exp(-0.5 * (k / sig) ^ 2)
                        acc = acc + w * raw[i][jj]; wsum = wsum + w
                    end
                end
                video[i][j] = log_video(acc / math.max(wsum, 1e-6))
            end
        end
    elseif not ready then
        for i = 1, NR do for j = 1, NA do video[i][j] = 0 end end
    end
    -- AGV_GAIN: the 3x-overlapped dots add up brighter than the old 2.2x ones; scale so the picture keeps its brightness
    -- only cells whose value changed are sent to DCS (the beam repaints a few columns per frame; 6912 parameter calls
    -- every frame were most of the cost)
    local on = st.domain == 1 and not st.erased
    for i = 1, NR do
        local pr, vr, VR = pub[i], video[i], VID[i]
        for j = 1, NA do
            local v = on and vr[j] * AGV_GAIN or 0
            if v ~= pr[j] then pr[j] = v; VR[j]:set(v) end
        end
    end

    -- ---- moving targets (GMTI / SEA2): same-size symbols; MTT shows only the tracked target
    local k = 0
    if ready and st.domain == 1 and mti() and not st.frz then
        local want_sea = st.mode == "SEA2"
        for _, ob in pairs(feed.objs) do
            -- GMTI sees only the RADIAL (line-of-sight) ground speed: a target crossing the beam sits in the clutter notch.
            -- Detection range ~ RCS^(1/4): 25 nm for a 15 m^2 vehicle (ESTIMATE), much further for ships.
            local dn, de = ob.x - o.x, ob.z - o.z
            local dist = math.max(1, math.sqrt(dn * dn + de * de))
            local spd = math.abs(((ob.vx or 0) * dn + (ob.vz or 0) * de) / dist) * 1.943844
            local r50 = 25 * NM * ((ob.rcs or 15) / 15) ^ 0.25
            if spd >= MDV_KT and dist <= r50 and ((ob.kind == 3) == want_sea) and k < MOVERS then
                local x, y, az, gr = to_ppi(o, ob.x, ob.z)
                local in_scan = math.abs(az / DEG - scan_c) <= az_width() / 2 + 2 and gr <= 1
                local los = GEO_VISIBLE(o.x, o.y, o.z, ob.x, (ob.y or GEO_HEIGHT(ob.x, ob.z)) + 3, ob.z)
                local fx, fy = face(x, y)
                if in_scan and los and on_face(fx, fy) and (not st.mtt or st.mtt.id == ob.id) then
                    k = k + 1
                    MV[k].x:set(fx); MV[k].y:set(fy); MV[k].v:set(1)
                end
            end
        end
    end
    for n = k + 1, MOVERS do MV[n].v:set(0) end

    -- ---- AGR: slant range along the HUD TD line of sight
    if st.agr and st.tgt and ready then
        local f, r, u = GEO_TO_BODY(o, st.tgt.x, st.tgt.y, st.tgt.z)
        local rng = math.sqrt(f * f + r * r + u * u)
        P.agr_rng:set(rng * 3.28084); P.agr_m:set(rng)
        local dn, de = st.tgt.x - o.x, st.tgt.z - o.z
        P.agr_az:set(math.deg(GEO_WRAP(math.atan2(de, dn) - o.trk)))
        P.agr_el:set(math.deg(math.atan2(u, math.max(f, 1))))
    else
        P.agr_m:set(0)
    end

    -- ---- outputs
    P.mode:set(({ MAP = 1, GMTI = 2, SEA = 3, SEA2 = 4 })[st.mode])
    P.range:set(RANGES[st.range_i]); P.azw:set(az_width()); P.gain:set(st.gain); P.chan:set(st.chan)
    P.exp:set(st.exp and 1 or 0); P.dbs:set(st.dbs and 1 or 0); P.frz:set(st.frz and 1 or 0)
    P.trk:set(st.trk and 1 or 0); P.intl:set(st.intl and 1 or 0); P.dcl:set(st.dcl and 1 or 0)
    P.exp_pend:set(((st.exp or st.dbs) and (not st.tgt or st.view_t > 0)) and 1 or 0)
    local v = view()
    P.view:set(v)
    P.cur_x:set(st.cur_x); P.cur_y:set(st.cur_y); P.cur_v:set((v == 0 or v == 1 or v == 2) and 1 or 0)
    local cdx, cdy
    if v == 0 then cdx, cdy = face(st.cur_y * math.sin(st.cur_x * 60 * DEG), st.cur_y * math.cos(st.cur_x * 60 * DEG))
    else cdx, cdy = st.cur_x * RECT_H, -RECT_H + st.cur_y * 2 * RECT_H end
    get_param_handle("AGR_CUR_DX"):set(math.max(-0.72, math.min(0.72, cdx)))
    get_param_handle("AGR_CUR_DY"):set(math.max(-0.72, math.min(0.72, cdy)))
    P.sweep:set(clamp((scan_c + st.sweep) * DEG, -60 * DEG, 60 * DEG))
    P.scan_l:set((scan_c - half) * DEG); P.scan_r:set((scan_c + half) * DEG)
    -- optimum antenna elevation: beam centre on the middle of the displayed range (p 1-102)
    P.opt_el:set(-math.deg(math.atan2(math.max(o.agl, 0), 0.5 * scale_m())))
    -- target marker (stabilised) on the PPI and bearing to it from the track under FRZ (EXP / DBS)
    if st.tgt then
        local x, y, az = to_ppi(o, st.tgt.x, st.tgt.z)
        local fx, fy = face(x, y)
        if v == 1 or v == 2 then fx, fy = 0, 0 end                       -- centre of the expanded display
        P.mk_v:set(on_face(fx, fy) and 1 or 0); P.mk_x:set(fx); P.mk_y:set(fy)
        P.brg:set(math.abs(math.deg(az))); P.brg_v:set((az < 0) and -1 or 1)
        P.tgt_v:set(1); P.tgt_x:set(st.tgt.x); P.tgt_y:set(st.tgt.y); P.tgt_z:set(st.tgt.z)
    else
        P.mk_v:set(0); P.brg_v:set(0); P.tgt_v:set(0)
    end
    -- freeze: own aircraft symbol moves across the frozen picture
    if st.frz and st.frz_ref then
        local fx, fy = face(to_ppi(o, o.x, o.z, st.frz_ref))
        P.ac_v:set(on_face(fx, fy) and 1 or 0); P.ac_x:set(fx); P.ac_y:set(fy)
    else P.ac_v:set(0) end
    if st.mtt then
        local fx, fy = face(to_ppi(o, st.mtt.x, st.mtt.z))
        P.mtt:set(1); P.mtt_x:set(fx); P.mtt_y:set(fy); P.mtt_mem:set(st.mtt.mem > 0 and 1 or 0)
    else P.mtt:set(0) end
    P.agr:set(st.agr and 1 or 0)
end

need_to_be_closed = false
