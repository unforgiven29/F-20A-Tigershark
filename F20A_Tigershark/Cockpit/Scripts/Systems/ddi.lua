-- DDI page control (NTM 1F-20A-1 pp 1-55..1-60, 1-96, 1-108): which display each DDI shows, pushbutton routing,
-- and the data for the HSD, INS data and BIT displays.
--   * defaults: right DDI = radar ("The right DDI is normally used for the radar display", p 1-108), left DDI = HSD
--   * PB-18 IDX on any display (radar included, fig 1-63) -> index display; index PB-3 HSI, PB-4 STRS, PB-5 RDR,
--     PB-7 BIT, PB-11 INS select the display (fig 1-32)
--   * stores display appears automatically on the left DDI when an A/A or A/G mode is selected, a weapon is
--     released, the trigger is squeezed or cage/uncage is pressed in A/G; the HSD replaces it 4 s after the
--     last switch actuation / release (p 1-96) unless the pilot selected STRS from the index display
--   * pushbuttons go to the device owning the display: radar -> devices.RADAR_CTL (A/A) or devices.RADAR_AG
--     (A/G), stores -> devices.WEAPONS (as RDR_PB0 / STR_PB0 + n); HSD / BIT / INS / index handled here
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
dofile(LockOn_Options.script_path .. "Systems/power.lua")
dofile(LockOn_Options.script_path .. "Systems/geo.lua")

local dev = GetSelf()
local DT = 0.1
make_default_activity(DT)
local sensor = get_base_data()
for n = 1, 20 do dev:listen_command(DDI_L_PB0 + n); dev:listen_command(DDI_R_PB0 + n) end

local function p(n) return get_param_handle(n) end
local PAGE = { L = p("DDI_L_PAGE"), R = p("DDI_R_PAGE") }
local P_DOMAIN, P_MASTER, P_STORES_AUTO = p("RDR_DOMAIN"), p("WPN_MASTER"), p("WPN_STORES_AUTO")
local st = { page = { L = DDI_PAGE.HSD, R = DDI_PAGE.RDR }, manual_strs = { L = false, R = false },
             hsd_rng_i = 3, hm = nil, wp = 1, prev_master = 0, down = {} }
DDI_AUTO_STORES = false
local HSD_RANGES = { 10, 20, 40, 80, 160 }

local function forward(dev_id, command, value)
    if not GetDevice or not dev_id then return end
    local ok, d = pcall(GetDevice, dev_id)
    if ok and d then pcall(function() d:SetCommand(command, value or 1) end) end
end

-- ---------------------------------------------------------------- mission route (INS waypoints)
local route = nil
local function load_route()
    if route then return end
    route = {}
    if get_mission_route then
        local ok, r = pcall(get_mission_route)
        if ok and type(r) == "table" then
            for _, w in ipairs(r) do
                if w.x and (w.z or w.y) then route[#route + 1] = { x = w.x, z = w.z or w.y } end
            end
        end
    end
end

local function hsd_pb(n)
    if n == 2 then                                         -- HDG: marker to own heading (no scratchpad / DEP)
        if st.hm then st.hm = nil else st.hm = math.deg(GEO_HDG()) end   -- ("x and nil or y" never yields nil)
    elseif n == 11 then st.hsd_rng_i = math.min(#HSD_RANGES, st.hsd_rng_i + 1)
    elseif n == 12 then st.hsd_rng_i = math.max(1, st.hsd_rng_i - 1)
    elseif n == 14 then
        load_route()
        if #route > 0 then st.wp = (st.wp % #route) + 1 end
    end
end
local function index_pb(side, n)
    local sel = ({ [3] = DDI_PAGE.HSD, [4] = DDI_PAGE.STRS, [5] = DDI_PAGE.RDR, [7] = DDI_PAGE.BIT, [11] = DDI_PAGE.INS })[n]
    if sel then
        st.page[side] = sel
        st.manual_strs[side] = sel == DDI_PAGE.STRS
    end
end

function SetCommand(command, value)
    local side, n
    if command > DDI_L_PB0 and command <= DDI_L_PB0 + 20 then side, n = "L", command - DDI_L_PB0
    elseif command > DDI_R_PB0 and command <= DDI_R_PB0 + 20 then side, n = "R", command - DDI_R_PB0
    else return end
    -- The clickable sends one message on press and one on release, and the release does not reliably carry value 0, so
    -- the second message was handled as another press. Track the button state: first message = press, next = release.
    -- Press / release by VALUE: ~0 = release, anything else = press (keyboard / HOTAS bindings send only presses, with
    -- odd values; the old "every 2nd message is a release" rule ignored every other key press). A second press within
    -- 0.25 s with no release in between is taken as a mouse click's release that came without a 0 value.
    local now = get_model_time and get_model_time() or st.clock or 0
    local v = tonumber(value)
    if v ~= nil and math.abs(v) < 0.01 then st.down[command] = nil; value = 0
    elseif st.down[command] and now - st.down[command] < 0.25 then st.down[command] = nil; value = 0
    else st.down[command] = now; value = 1 end
    local pg = st.page[side]
    -- the automatic stores display counts as the stores page while it is up
    if side == "L" and st.auto_strs then pg = DDI_PAGE.STRS end
    if value ~= nil and value < 0.5 then
        -- releases go to the owning device too (radar gain arrows are push-and-hold)
        if pg == DDI_PAGE.RDR then forward((P_DOMAIN:get() or 0) > 0.5 and devices.RADAR_AG or devices.RADAR_CTL, RDR_PB0 + n, value) end
        return
    end
    if n == 18 and pg ~= DDI_PAGE.IDX then                 -- IDX
        st.page[side] = DDI_PAGE.IDX; st.manual_strs[side] = false
        if side == "L" then st.auto_strs = false end
        return
    end
    if pg == DDI_PAGE.IDX then index_pb(side, n)
    elseif pg == DDI_PAGE.RDR then
        forward((P_DOMAIN:get() or 0) > 0.5 and devices.RADAR_AG or devices.RADAR_CTL, RDR_PB0 + n, 1)
    elseif pg == DDI_PAGE.STRS then
        -- PB-14 MAV (Maverick selected, not in data entry): MAV display on this DDI
        if n == 14 and (get_param_handle("WPN_SEL"):get() or 0) == 6 and (get_param_handle("WPN_ENTRY"):get() or 0) < 0.5 then
            st.page[side] = DDI_PAGE.MAV; if side == "L" then st.auto_strs = false end
        else forward(devices.WEAPONS, STR_PB0 + n, 1) end
    elseif pg == DDI_PAGE.MAV then forward(devices.MAV, MAV_PB0 + n, 1)
    elseif pg == DDI_PAGE.HSD then hsd_pb(n) end
end

-- ---------------------------------------------------------------- BIT (continuous) status
-- 0 go (blank), 1 NO RSPNS (unpowered), 2 NO GO (failed), 3 DEGD
local BIT_SYS = {
    { "BIT_CNIIU", { "DC_MAIN" } }, { "BIT_ACP", { "DC_MAIN" } }, { "BIT_CL", { "DC_MAIN" } }, { "BIT_IFF", { "AC2" } },
    { "BIT_TCN", { "AC2" } }, { "BIT_LWT", { "DC_MAIN" } }, { "BIT_LOB", { "DC_MAIN" } }, { "BIT_LIB", { "DC_MAIN" } },
    { "BIT_INS", { "ESS_AC", "ESS_DC" } }, { "BIT_RDR", { "AC1", "DC_MAIN" }, "RADAR_FAIL" }, { "BIT_MC", { "ESS_DC" } },
    { "BIT_DADU", { "ESS_DC" } }, { "BIT_DP", { "ESS_DC" } }, { "BIT_RWT", { "DC_MAIN" } }, { "BIT_ROB", { "DC_MAIN" } },
    { "BIT_RIB", { "DC_MAIN" } },
}
local BITP = {}
for i, b in ipairs(BIT_SYS) do BITP[i] = p(b[1]) end
local P_BIT_FAULT, P_RDR_UNIT = p("BIT_FAULT"), p("BIT_RDR_UNIT")

local P_HSD = {
    rng = p("HSD_RNG"), hm_rot = p("HSD_HM_ROT"), hm_v = p("HSD_HM_V"), wp_brg = p("HSD_WP_BRG"), wp_v = p("HSD_WP_V"),
    wp_x = p("HSD_WP_X"), wp_y = p("HSD_WP_Y"), wp_in = p("HSD_WP_IN"), wp_n = p("HSD_WP_N"), wp_magb = p("HSD_WP_MAGB"),
    ttg_m = p("HSD_WP_TTG_M"), ttg_s = p("HSD_WP_TTG_S"), home = p("HSD_HOME"), dist = p("MFD_HOME_DIST"), gs = p("MFD_GS"),
}
local P_INS = { lat_d = p("INS_LAT_D"), lat_m = p("INS_LAT_M"), lat_h = p("INS_LAT_H"), lon_d = p("INS_LON_D"),
                lon_m = p("INS_LON_M"), lon_h = p("INS_LON_H"), thdg = p("INS_THDG"), tk = p("INS_TK"), wd = p("INS_WD"), ws = p("INS_WS") }
local home = nil

function update()
    st.clock = (st.clock or 0) + DT
    -- ---- automatic stores display on the left DDI (p 1-96)
    local master = P_MASTER:get() or 0
    -- Maverick selected in A/G: the left DDI's display becomes MAV (as the F/A-18A); deselected -> HSD
    local mav = (get_param_handle("WPN_SEL"):get() or 0) == 6 and master > 1.5
    -- (from whatever page the left DDI shows, except the index menu: it used to switch only from HSD, so with the radar,
    -- stores or INS page up the MAV display never appeared)
    if mav and not st.mav_was and st.page.L ~= DDI_PAGE.IDX then st.page.L = DDI_PAGE.MAV; st.auto_strs = false end
    if not mav and st.page.L == DDI_PAGE.MAV then st.page.L = DDI_PAGE.HSD end
    if not mav and st.page.R == DDI_PAGE.MAV then st.page.R = DDI_PAGE.RDR end
    st.mav_was = mav
    -- WPN_STORES_AUTO is held by weapons.lua for 4 s after the last mode select / switch actuation / release
    -- automatic stores display (p 1-96) DISABLED: it took over the left DDI for 4 s on every weapon select / step /
    -- trigger / release. Set DDI_AUTO_STORES = true to restore the manual's behaviour.
    st.auto_strs = DDI_AUTO_STORES and (P_STORES_AUTO:get() or 0) > 0.5 and st.page.L ~= DDI_PAGE.STRS and st.page.L ~= DDI_PAGE.IDX
    PAGE.L:set(st.auto_strs and DDI_PAGE.STRS or st.page.L)
    PAGE.R:set(st.page.R)

    -- ---- navigation: waypoint (mission route) or HOME (spawn point)
    local o = GEO_OWN()
    if not home then home = { x = o.x, z = o.z } end
    load_route()
    local wp, n = home, 0
    if route and #route > 0 then
        if st.wp > #route then st.wp = 1 end
        wp, n = route[st.wp], st.wp
    end
    local dn, de = wp.x - o.x, wp.z - o.z
    local dist = math.sqrt(dn * dn + de * de)
    local brg = math.atan2(de, dn)
    local rel = GEO_WRAP(brg - o.hdg)
    local rng_nm = HSD_RANGES[st.hsd_rng_i]
    P_HSD.rng:set(rng_nm)
    P_HSD.wp_brg:set(rel); P_HSD.wp_v:set(1); P_HSD.wp_n:set(n); P_HSD.home:set(n == 0 and 1 or 0)
    P_HSD.wp_magb:set(math.deg(brg) % 360)
    P_HSD.dist:set(dist / 1852)
    local fr = dist / 1852 / rng_nm
    P_HSD.wp_x:set(fr * math.sin(rel)); P_HSD.wp_y:set(fr * math.cos(rel)); P_HSD.wp_in:set(fr <= 1 and 1 or 0)
    local ttg = (o.gs > 10) and dist / o.gs or 0
    P_HSD.ttg_m:set(math.floor(ttg / 60)); P_HSD.ttg_s:set(math.floor(ttg % 60))
    P_HSD.gs:set(o.gs * 1.943844)
    P_HSD.hm_v:set(st.hm and 1 or 0)
    if st.hm then P_HSD.hm_rot:set(math.rad(st.hm)) end

    -- ---- INS data
    local lat, lon = nil, nil
    if lo_to_geo_coords then
        local ok, a, b = pcall(lo_to_geo_coords, o.x, o.z)
        if ok and type(a) == "table" then lat, lon = a.lat or a[1], a.lon or a[2]     -- { lat, lon } table
        elseif ok and type(a) == "number" then lat, lon = a, b end
    end
    lat, lon = tonumber(lat) or 0, tonumber(lon) or 0
    P_INS.lat_h:set(lat >= 0 and 1 or -1); P_INS.lon_h:set(lon >= 0 and 1 or -1)
    local alat, alon = math.abs(lat), math.abs(lon)
    P_INS.lat_d:set(math.floor(alat)); P_INS.lat_m:set((alat % 1) * 60)
    P_INS.lon_d:set(math.floor(alon)); P_INS.lon_m:set((alon % 1) * 60)
    P_INS.thdg:set(math.deg(o.hdg) % 360); P_INS.tk:set(math.deg(o.trk) % 360)
    local an, ae = o.tas * math.cos(o.hdg), o.tas * math.sin(o.hdg)
    local wn, we = o.vx - an, o.vz - ae
    P_INS.ws:set(math.sqrt(wn * wn + we * we) * 1.943844)
    P_INS.wd:set((math.deg(math.atan2(-we, -wn))) % 360)           -- direction the wind blows FROM

    -- ---- continuous BIT
    local fault = false
    for i, b in ipairs(BIT_SYS) do
        local s = 0
        if not POWER_OK(b[2]) then s = 1 elseif b[3] and SYS_FAILED(b[3]) then s = 2 end
        BITP[i]:set(s)
        if s > 0 then fault = true end
    end
    P_RDR_UNIT:set(SYS_FAILED("RADAR_FAIL") and 4 or 0)              -- transmitter
    P_BIT_FAULT:set(fault and 1 or 0)
end

need_to_be_closed = false
