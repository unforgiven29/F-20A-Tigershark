-- F-20A HUD symbology, laid out from NTM 1F-20A-1 figure 1-30 (navigation mode), figure 1-69 (A/A mode:
-- AIM-9 and gun) and pp 1-116/1-117 (AUTO ACQ coverage symbols).
-- Units: milliradians (SetScale). Origin = aircraft boresight (pitch ladder 0 = horizon when level).
-- Positions were scaled from the manual figures (glass outline ~430 x 440 mrad); everything is drawn inside
-- a glass clip mask so moving symbols (ladder, heading scale, target box) never leave the combiner.
-- Check with Tools/sim/render_hud.sh (offline renderer) after any change.
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(MILLYRADIANS)

-- ---- sizing (calibrated against DCS, 2026-12 screenshot):
-- TEXT_CAL: DCS draws ceStringPoly text ~5x larger than stringdefs suggest -> all text sizes x 0.2.
-- PERIPH: the native model's combiner (PNT_HUD_* half width 0.05 m at 0.68 m from the eye) covers only about
--   +/-75 mrad, while this layout was drawn for a +/-212 mrad glass. Conformal symbols (pitch ladder, FPV,
--   target / designator boxes, CCIP, pipper, ACM coverage, seeker / Maverick cues, ASL) stay at true angle so they
--   overlay the world; everything else (data boxes, heading tape, legends, glass outline) is drawn at PERIPH scale.
local TEXT_CAL = 0.2
local PERIPH = 0.43
local CONF = { roll_grp = true, fpm_y = true, td_grp = true, seek_g = true, gun_ret = true, acm_ss = true, acm_va = true,
               acm_bst = true, ccip_g = true, agtd_g = true, man_g = true, pull_g = true, asl_g = true, mav_los_g = true,
               aim9_fov_g = true }
local IS_CONF = {}
local function conformal(name, parent) local c = CONF[name] or (parent and IS_CONF[parent]) or false; IS_CONF[name] = c; return c end
-- DCS moves collimated MILLYRADIANS elements in RADIANS (vertices are in mrad): every HUD parameter here is in mrad,
-- so each move_* gain is multiplied by MOVE_UNIT. Without it every moving symbol (pitch ladder, FPV, target box, pipper,
-- CCIP ...) moved 1000x too far. Evidence: the F-104 / A-4E community HUDs feed radian params with gain 1.
local MOVE_UNIT = 0.001
local function move_units(ctrls)
    if type(ctrls) ~= "table" then return end
    for _, c in ipairs(ctrls) do
        if c[1] == "move_left_right_using_parameter" or c[1] == "move_up_down_using_parameter" then c[3] = c[3] * MOVE_UNIT end
    end
end
-- Works on the values handed in (position, vertex list, controller list) and returns the scaled pos / vertices.
-- Never read e.controllers / e.vertices back from an engine element: in DCS the getter returns a string / a copy.
local function periph_scale(e, pos, verts, ctrls)
    move_units(ctrls)
    if conformal(e.name, e.parent_element) then return pos, verts end
    if pos then pos = { pos[1] * PERIPH, pos[2] * PERIPH, pos[3] or 0 } end
    if verts then
        local nv = {}
        for i, v in ipairs(verts) do nv[i] = { v[1] * PERIPH, v[2] * PERIPH } end
        verts = nv
    end
    if type(ctrls) == "table" then
        for _, c in ipairs(ctrls) do
            if c[1] == "move_left_right_using_parameter" or c[1] == "move_up_down_using_parameter" then c[3] = c[3] * PERIPH end
        end
    end
    return pos, verts
end

local MOVE_GAIN = 1.0
local ROLL_GAIN = 1.0
local COLOR = "HUD_GREEN"
local DEG = 17.4533      -- mrad per degree
local LINE_W = 1.6       -- stroke width, mrad
local LEVEL = 9          -- clip level of the glass mask
local TXT = 0.0085       -- text height (stringdefs, ~8.5 mrad glyphs)

-- glass: x +/-212, y -215..+215 with a rounded top (fig 1-30 outline)
local GX, GY0, GY1 = 212, -215, 215
do
    local v = { { -GX, GY0 }, { GX, GY0 }, { GX, GY1 - 40 } }
    for k = 0, 8 do                      -- rounded top edge
        local a = k / 8 * math.pi
        v[#v + 1] = { GX * math.cos(a), GY1 - 40 + 40 * math.sin(a) }
    end
    v[#v + 1] = { -GX, GY1 - 40 }
    local idx = {}
    for i = 1, #v - 2 do idx[#idx + 1] = 0; idx[#idx + 1] = i; idx[#idx + 1] = i + 1 end
    local m = CreateElement "ceMeshPoly"
    m.name = "hud_glass_mask"
    m.primitivetype = "triangles"
    m.vertices = v
    m.indices = idx
    m.material = "HUD_CLEAR"
    m.h_clip_relation = h_clip_relations.REWRITE_LEVEL
    m.level = LEVEL
    m.collimated = true
    m.isvisible = true
    local _, sv = periph_scale(m, nil, v, nil)
    m.vertices = sv
    Add(m)
end

local function finish(e, parent, params, ctrls, pos, verts)
    e.collimated = true
    e.isvisible = true
    e.use_mipfilter = true
    e.additive_alpha = true
    e.h_clip_relation = h_clip_relations.COMPARE
    e.level = LEVEL
    if parent then e.parent_element = parent end
    local p, v = periph_scale(e, pos or { 0, 0, 0 }, verts, ctrls)
    e.init_pos = p
    if v then e.vertices = v end
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
    Add(e)
    return e
end

-- verts: segment end points {a1, b1, a2, b2, ...}, drawn as thin quads
local function lines(name, verts, parent, params, ctrls, pos, width)
    local w = (width or LINE_W) / 2
    local e = CreateElement "ceMeshPoly"
    e.name = name
    e.primitivetype = "triangles"
    local v, idx = {}, {}
    for i = 1, #verts - 1, 2 do
        local a, b = verts[i], verts[i + 1]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0 then
            local nx, ny = -dy / len * w, dx / len * w
            local base = #v
            v[#v + 1] = { a[1] + nx, a[2] + ny }; v[#v + 1] = { b[1] + nx, b[2] + ny }
            v[#v + 1] = { b[1] - nx, b[2] - ny }; v[#v + 1] = { a[1] - nx, a[2] - ny }
            for _, k in ipairs({ 0, 1, 2, 0, 2, 3 }) do idx[#idx + 1] = base + k end
        end
    end
    e.vertices = v
    e.indices = idx
    e.material = COLOR
    return finish(e, parent, params, ctrls, pos, v)
end

local function group(name, parent, params, ctrls, pos)
    local e = CreateElement "ceSimple"
    e.name = name
    e.collimated = true
    if parent then e.parent_element = parent end
    e.init_pos = (periph_scale(e, pos or { 0, 0, 0 }, nil, ctrls))
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
    Add(e)
    return e
end

local function circle_segs(r, n, a0, a1, dashed, cx, cy)
    local segs = {}
    a0, a1 = a0 or 0, a1 or 2 * math.pi
    cx, cy = cx or 0, cy or 0
    for i = 0, n - 1 do
        if not dashed or i % 2 == 0 then
            local t1, t2 = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
            segs[#segs + 1] = { cx + r * math.cos(t1), cy + r * math.sin(t1) }
            segs[#segs + 1] = { cx + r * math.cos(t2), cy + r * math.sin(t2) }
        end
    end
    return segs
end
local function box(cx, cy, hw, hh)
    return { { cx - hw, cy - hh }, { cx + hw, cy - hh }, { cx + hw, cy - hh }, { cx + hw, cy + hh },
             { cx + hw, cy + hh }, { cx - hw, cy + hh }, { cx - hw, cy + hh }, { cx - hw, cy - hh } }
end
local function vis(lo, hi) return { "parameter_in_range", 0, lo, hi } end

local FONT = MakeFont and MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 40, 255, 110, 255 }, 50, "f20_hud_font")
local function text(name, fmt, param, pos, align, parent, size)
    if not FONT then return end
    local t = CreateElement "ceStringPoly"
    t.name = name
    t.material = FONT
    t.alignment = align or "CenterCenter"
    local s = (size or TXT) * TEXT_CAL * ((parent and IS_CONF[parent]) and 1 or 0.72)
    t.stringdefs = { s, s * 0.75, 0, 0 }
    if param then
        t.formats = { fmt }
        t.element_params = { param }
        t.controllers = { { "text_using_parameter", 0, 0 } }
    else
        t.value = fmt
    end
    finish(t, parent, nil, nil, pos)
    if param then t.element_params = { param }; t.controllers = { { "text_using_parameter", 0, 0 } } end
    return t
end

-- ================================================================ pitch ladder (5 deg bars, dashed below)
group("roll_grp", nil, { "HUD_ROLL" }, { { "rotate_using_parameter", 0, ROLL_GAIN } })
group("pitch_grp", "roll_grp", { "HUD_PITCH" }, { { "move_up_down_using_parameter", 0, MOVE_GAIN } })
lines("horizon", { { -190, 0 }, { -30, 0 }, { 30, 0 }, { 190, 0 } }, "pitch_grp")   -- horizon bar (fig 1-30 item 7)
-- The combiner (PNT_HUD_* plane) only shows about +/-73 mrad, so the bars, their end brackets and the
-- numbers must all sit inside +/-68 mrad or DCS clips the brackets and labels off (they used to be at
-- +/-75 / +/-82 mrad). Bars: gap +/-LG, ends +/-LE, brackets LT long toward the horizon, labels at +/-LX.
local LG, LE, LT, LX = 10, 34, 5, 37
for d = -85, 85, 5 do
    if d ~= 0 then
        local y = d * DEG
        local tick = (d > 0) and -LT or LT
        local v = { { -LE, y }, { -LE, y + tick }, { LE, y }, { LE, y + tick } }      -- end brackets
        if d > 0 then
            v[#v + 1] = { -LE, y }; v[#v + 1] = { -LG, y }; v[#v + 1] = { LG, y }; v[#v + 1] = { LE, y }
        else                                                                       -- dashed below the horizon
            local n, seg = 3, (LE - LG) / 5
            for k = 0, n - 1 do
                local a, b = LG + 2 * k * seg, LG + (2 * k + 1) * seg
                v[#v + 1] = { -b, y }; v[#v + 1] = { -a, y }; v[#v + 1] = { a, y }; v[#v + 1] = { b, y }
            end
        end
        lines("ladder_" .. d, v, "pitch_grp")
        local ly = y + (d > 0 and -LT / 2 or LT / 2)
        text("ladder_l_" .. d, tostring(math.abs(d)), nil, { -LX, ly }, "RightCenter", "pitch_grp")
        text("ladder_r_" .. d, tostring(math.abs(d)), nil, { LX, ly }, "LeftCenter", "pitch_grp")
    end
end

-- ================================================================ flight path vector (fig 1-30 item 11)
group("fpm_y", nil, { "HUD_FPM_Y" }, { { "move_up_down_using_parameter", 0, MOVE_GAIN } })
group("fpm_x", "fpm_y", { "HUD_FPM_X" }, { { "move_left_right_using_parameter", 0, MOVE_GAIN } })
do
    local s = circle_segs(4.5, 16)
    for _, q in ipairs({ { -4.5, 0, -12, 0 }, { 4.5, 0, 12, 0 }, { 0, 4.5, 0, 9.5 } }) do
        s[#s + 1] = { q[1], q[2] }; s[#s + 1] = { q[3], q[4] }
    end
    lines("fpm", s, "fpm_x")
end

-- ================================================================ heading scale (fig 1-30 item 1, 10 deg per 60 mrad)
do
    local TAPE_Y, HALF_W = 188, 85
    local mask = CreateElement "ceMeshPoly"
    mask.name = "hdg_tape_mask"
    mask.primitivetype = "triangles"
    mask.vertices = { { -HALF_W, TAPE_Y - 1 }, { HALF_W, TAPE_Y - 1 }, { HALF_W, TAPE_Y + 22 }, { -HALF_W, TAPE_Y + 22 } }
    local _, mask_v = periph_scale(mask, nil, mask.vertices, nil)
    mask.indices = { 0, 1, 2, 0, 2, 3 }
    mask.material = "HUD_CLEAR"
    mask.h_clip_relation = h_clip_relations.INCREASE_IF_LEVEL
    mask.level = LEVEL
    mask.collimated = true
    mask.vertices = mask_v
    Add(mask)
    -- HUD_HDG_TAPE = -heading * 4 (instruments.lua); gain 1.5 -> 6 mrad per degree
    -- hidden at declutter level 2 (instruments.lua: "boxes / heading scale removed")
    group("hdg_tape", nil, { "HUD_HDG_TAPE", "HUD_DCL" }, { { "move_left_right_using_parameter", 0, 1.5 }, { "parameter_in_range", 1, -0.5, 1.5 } })
    local segs = {}
    for deg = -30, 390, 5 do
        local x = deg * 6
        local h = (deg % 10 == 0) and 7 or 3.5
        segs[#segs + 1] = { x, TAPE_Y }; segs[#segs + 1] = { x, TAPE_Y + h }
    end
    local e = lines("hdg_tape_ticks", segs, "hdg_tape")
    e.level = LEVEL + 1
    for deg = -30, 390, 10 do
        local t = text("hdg_lbl_" .. deg, string.format("%03d", deg % 360), nil, { deg * 6, TAPE_Y + 15 }, "CenterCenter", "hdg_tape", 0.007)
        if t then t.level = LEVEL + 1 end
    end
    -- heading pointer (fig 1-30 item 15) under the scale
    group("dcl_hdg", nil, { "HUD_DCL" }, { vis(-0.5, 1.5) })
    lines("hdg_ptr", { { 0, TAPE_Y - 2 }, { -5, TAPE_Y - 11 }, { 0, TAPE_Y - 2 }, { 5, TAPE_Y - 11 } }, "dcl_hdg")
end

-- ================================================================ airspeed / altitude boxes (fig 1-30 items 13, 3)
group("dcl_boxes", nil, { "HUD_DCL" }, { vis(-0.5, 1.5) })
lines("ias_box", box(-172, 96, 26, 10), "dcl_boxes")
lines("alt_box", box(170, 96, 32, 10), "dcl_boxes")
text("ias_txt", "%3.0f", "HUD_IAS", { -172, 96 }, "CenterCenter", nil, 0.0095)
text("alt_k", "%2.0f", "HUD_ALT_K", { 168, 96 }, "RightCenter", nil, 0.0095)    -- thousands, large
text("alt_h", "%03.0f", "HUD_ALT_H", { 169, 95 }, "LeftCenter", nil, 0.0068)     -- hundreds, small

-- ================================================================ alpha / Mach / G column (fig 1-30 items 10, 9, 8)
text("aoa_l", "a", nil, { -186, -11 }, "LeftCenter")
text("aoa_txt", "%4.1f", "HUD_AOA", { -168, -11 }, "LeftCenter")
group("dcl_mg", nil, { "HUD_DCL" }, { vis(-0.5, 0.5) })
text("m_l", "M", nil, { -186, -26 }, "LeftCenter", "dcl_mg")
text("m_txt", "%4.2f", "HUD_MACH", { -168, -26 }, "LeftCenter", "dcl_mg")
text("g_l", "G", nil, { -186, -41 }, "LeftCenter", "dcl_mg")
text("g_txt", "%3.1f", "HUD_G", { -168, -41 }, "LeftCenter", "dcl_mg")
group("gmax_g", nil, { "WPN_MASTER" }, { vis(0.5, 1.5) })                   -- boxed max G in A/A (fig 1-69)
lines("gmax_box", box(-182, -57, 6, 6), "gmax_g")
text("gmax_l", "G", nil, { -182, -57 }, "CenterCenter", "gmax_g")
text("gmax_txt", "%3.1f", "HUD_GMAX", { -168, -57 }, "LeftCenter", "gmax_g")

-- ================================================================ navigation: waypoint range + bank scale (fig 1-30 items 4, 6, 5)
group("nav_grp", nil, { "WPN_MASTER" }, { vis(-0.5, 0.5) })
text("wpt_txt", "WPT %4.1f", "MFD_HOME_DIST", { 120, -40 }, "LeftCenter", "nav_grp")
do
    local cy, r = -100, 60                      -- bank scale arc centre / radius (marks 0, 10, 20, 30 deg)
    local s = {}
    for _, a in ipairs({ -30, -20, -10, 0, 10, 20, 30 }) do
        local t = math.rad(-90 + a)
        local l = (a % 30 == 0) and 7 or 4.5
        s[#s + 1] = { r * math.cos(t), cy + r * math.sin(t) }
        s[#s + 1] = { (r + l) * math.cos(t), cy + (r + l) * math.sin(t) }
    end
    lines("bank_scale", s, "nav_grp")
    group("bank_ptr_g", "nav_grp", { "HUD_ROLL" }, { { "rotate_using_parameter", 0, ROLL_GAIN } }, { 0, cy, 0 })   -- ground pointer: turns with the horizon
    lines("bank_ptr", { { 0, -r + 1.5 }, { -3.5, -r + 7 }, { -3.5, -r + 7 }, { 3.5, -r + 7 }, { 3.5, -r + 7 }, { 0, -r + 1.5 } }, "bank_ptr_g")
end

-- ================================================================ A/A: target locator box, ASE circle, steering dot, range bar
-- (fig 1-69). Target locator box on the radar line of sight (HUD_TD_X/Y, mrad), 28 mrad square.
group("td_grp", nil, { "HUD_TD_X", "HUD_TD_Y", "HUD_TD_V" },
      { { "move_left_right_using_parameter", 0, MOVE_GAIN }, { "move_up_down_using_parameter", 1, MOVE_GAIN },
        { "parameter_in_range", 2, 0.5, 1.5 } })
-- closed box in STT only (RDR_MODE 5); open corners in TWS (RDR_MODE 4): a TWS track is not a locked target
group("tdclosed_g", "td_grp", { "RDR_MODE" }, { { "parameter_in_range", 0, 4.5, 5.5 } })
lines("td_box", box(0, 0, 14, 14), "tdclosed_g")
group("tdopen_g", "td_grp", { "RDR_MODE" }, { { "parameter_in_range", 0, 3.5, 4.5 } })
lines("tdopen_corners", { { -16, 16 }, { -9, 16 }, { -16, 16 }, { -16, 9 }, { 16, 16 }, { 9, 16 }, { 16, 16 }, { 16, 9 },
                          { -16, -16 }, { -9, -16 }, { -16, -16 }, { -16, -9 }, { 16, -16 }, { 9, -16 }, { 16, -16 }, { 16, -9 } }, "tdopen_g")
-- missile ASE circle with steering dot (AIM-7 / AIM-9 selected and STT)
group("ase_g", nil, { "WPN_ASE" }, { vis(0.5, 1.5) }, { 0, 56, 0 })
lines("ase_circle", circle_segs(49, 40), "ase_g")
group("steer_g", "ase_g", { "HUD_STEER_X", "HUD_STEER_Y" },
      { { "move_left_right_using_parameter", 0, 1.0 }, { "move_up_down_using_parameter", 1, 1.0 } })
lines("steer_dot", circle_segs(2.5, 8), "steer_g", nil, nil, nil, 3.0)
-- range bar: 30 arc segments clockwise from 12 o'clock, segment k shown when HUD_RBAR > k/30
for k = 0, 29 do
    local t0, t1 = math.pi / 2 - k / 30 * 2 * math.pi, math.pi / 2 - (k + 1) / 30 * 2 * math.pi
    group("rbar_g" .. k, "ase_g", { "HUD_RBAR" }, { vis((k + 0.5) / 30, 2.0) })
    lines("rbar_" .. k, { { 52 * math.cos(t0), 52 * math.sin(t0) }, { 52 * math.cos(t1), 52 * math.sin(t1) } }, "rbar_g" .. k, nil, nil, nil, 3.0)
end
-- min / max range carets on the outside of the circle (rotated to their range)
for _, c in ipairs({ { "rmin", "HUD_RMIN_ROT" }, { "rmax", "HUD_RMAX_ROT" } }) do
    group(c[1] .. "_g", "ase_g", { c[2] }, { { "rotate_using_parameter", 0, 1.0 } })
    lines(c[1] .. "_tri", { { 0, 54 }, { -4, 61 }, { -4, 61 }, { 4, 61 }, { 4, 61 }, { 0, 54 } }, c[1] .. "_g")
end
group("shoot_g", nil, { "WPN_SHOOT" }, { vis(0.5, 1.5) })
text("shoot_txt", "SHOOT", nil, { 0, -19 }, "CenterCenter", "shoot_g")
-- target data (STT): closing velocity and range (fig 1-69 right side)
group("td_data", nil, { "HUD_TD_V", "WPN_GUNMODE" }, { vis(0.5, 1.5), { "parameter_in_range", 1, -0.5, 0.5 } })
text("vc_l", "VC", nil, { 120, -11 }, "LeftCenter", "td_data")
text("vc_txt", "%4.0f", "HUD_TGT_VC", { 145, -11 }, "LeftCenter", "td_data")
text("rng_l", "RNG", nil, { 120, -26 }, "LeftCenter", "td_data")
text("rng_txt", "%4.1f", "HUD_TGT_RNG", { 145, -26 }, "LeftCenter", "td_data")
-- selected missile and quantity (fig 1-69 "SW2"); SP = Sparrow
group("sw_g", nil, { "WPN_SEL" }, { vis(1.5, 2.5) })
text("sw_txt", "SW%1.0f", "WPN_N_AIM9", { -6, -99 }, "CenterCenter", "sw_g")
group("sp_g", nil, { "WPN_SEL", "WPN_SEL_120" }, { vis(2.5, 3.5), { "parameter_in_range", 1, -0.5, 0.5 } })
text("sp_txt", "SP%1.0f", "WPN_N_AIM7", { -6, -99 }, "CenterCenter", "sp_g")
group("am_g", nil, { "WPN_SEL", "WPN_SEL_120" }, { vis(2.5, 3.5), { "parameter_in_range", 1, 0.5, 1.5 } })   -- AIM-120
text("am_txt", "AM%1.0f", "WPN_N_AIM7", { -6, -99 }, "CenterCenter", "am_g")
-- AIM-9 seeker cue: small diamond where the seeker is pointing (boresight, radar slew, or uncaged); shown whenever
-- an AIM-9 is selected in A/A, locked or not
group("seek_g", nil, { "WPN_SEL", "HUD_SEEK_X", "HUD_SEEK_Y", "WPN_MASTER" },
      { vis(1.5, 2.5), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 },
        { "parameter_in_range", 3, 0.5, 1.5 } })
lines("seek_diamond", { { 0, 7 }, { 7, 0 }, { 7, 0 }, { 0, -7 }, { 0, -7 }, { -7, 0 }, { -7, 0 }, { 0, 7 } }, "seek_g")

-- ================================================================ A/A guns (fig 1-69 lower): reticle, pipper, range bar, breakaway X
group("gun_g", nil, { "WPN_GUNMODE" }, { vis(0.5, 1.5) })
group("gun_ret", "gun_g", { "HUD_GUN_X", "HUD_GUN_Y" },
      { { "move_left_right_using_parameter", 0, 1.0 }, { "move_up_down_using_parameter", 1, 1.0 } }, { 0, 60, 0 })
do
    -- 17 mil gun reticle (fig 1-67): a 25 ft wingspan fits inside at 1,500 ft
    local s = circle_segs(17, 32)
    lines("gun_reticle_ring", s, "gun_ret")
    s = {}
    group("gun_tics_g", "gun_ret", { "HUD_TD_V" }, { vis(0.5, 1.5) })   -- tracking: 12 tics, each = 1,000 ft
    for a = 0, 330, 30 do
        local t = math.rad(a)
        s[#s + 1] = { 17 * math.cos(t), 17 * math.sin(t) }; s[#s + 1] = { 23 * math.cos(t), 23 * math.sin(t) }
    end
    lines("gun_tics", s, "gun_tics_g")
    s = {}
    if #s > 0 then lines("gun_reticle", s, "gun_ret") end
    lines("gun_pipper", circle_segs(1.8, 8), "gun_ret", nil, nil, nil, 3.6)
end
for k = 0, 23 do           -- gun range bar on the reticle, full circle = 12,000 ft (12 tics x 1,000 ft)
    local t0, t1 = math.pi / 2 - k / 24 * 2 * math.pi, math.pi / 2 - (k + 1) / 24 * 2 * math.pi
    group("grbar_g" .. k, "gun_ret", { "HUD_GRBAR" }, { vis((k + 0.5) / 24, 2.0) })
    lines("grbar_" .. k, { { 19 * math.cos(t0), 19 * math.sin(t0) }, { 19 * math.cos(t1), 19 * math.sin(t1) } }, "grbar_g" .. k, nil, nil, nil, 3.0)
end
-- gun maximum firing range cue (5,500 ft, p 1-118): caret outside the reticle at 5.5/12 of the circle
do
    local t = math.pi / 2 - 5.5 / 12 * 2 * math.pi
    local cx, cy = 25 * math.cos(t), 25 * math.sin(t)
    group("gmax_cue_g", "gun_ret", { "HUD_TD_V" }, { vis(0.5, 1.5) })
    lines("gun_max_cue", { { cx, cy }, { cx + 4 * math.cos(t + 2.6), cy + 4 * math.sin(t + 2.6) },
                           { cx, cy }, { cx + 4 * math.cos(t - 2.6), cy + 4 * math.sin(t - 2.6) } }, "gmax_cue_g")
end
group("brk_g", nil, { "HUD_BREAKAWAY" }, { vis(0.5, 1.5) })
lines("breakaway_x", { { -40, 100 }, { 40, 20 }, { -40, 20 }, { 40, 100 } }, "brk_g", nil, nil, nil, 1.8)
group("gun_rounds", nil, { "WPN_SEL" }, { vis(0.5, 1.5) })
text("gun_l_txt", "%3.0f", "WPN_GUN_L", { -53, -125 }, "CenterCenter", "gun_rounds")
text("gun_txt", "GUN", nil, { 0, -125 }, "CenterCenter", "gun_rounds")
text("gun_r_txt", "%3.0f", "WPN_GUN_R", { 53, -125 }, "CenterCenter", "gun_rounds")
group("kts_g", nil, { "WPN_GUNMODE", "HUD_TD_V" }, { vis(0.5, 1.5), { "parameter_in_range", 1, 0.5, 1.5 } })
text("kts_l", "KTS", nil, { 120, -14 }, "LeftCenter", "kts_g")
text("kts_txt", "%3.0f", "HUD_TGT_KTS", { 150, -14 }, "LeftCenter", "kts_g")

-- ================================================================ master arm / mode legends
group("arm_g", nil, { "WPN_ARM", "WPN_MASTER" }, { vis(-0.5, 0.5), { "parameter_in_range", 1, 0.5, 2.5 } })
text("safe_txt", "SAFE", nil, { 0, -145 }, "CenterCenter", "arm_g")
group("inh_g", nil, { "WPN_INHIBIT" }, { vis(0.5, 1.5) })
text("inh_txt", "NO TRK", nil, { 0, -160 }, "CenterCenter", "inh_g")

-- ================================================================ AUTO ACQ coverage (pp 1-116, 1-117)
-- super search: dashed 20 deg circle; vertical acquisition: two dashed lines +/-4 deg, 0..+60 deg;
-- boresight: dashed ellipse 7 deg (vertical) x 4.5 deg (horizontal) centred at -2 deg elevation.
group("acm_ss", nil, { "HUD_ACM" }, { vis(0.5, 1.5) })
lines("acm_ss_circle", circle_segs(10 * DEG, 48, 0, 2 * math.pi, true), "acm_ss")
group("acm_va", nil, { "HUD_ACM" }, { vis(1.5, 2.5) })
do
    local s = {}
    for k = 0, 23, 2 do
        local y0, y1 = k / 24 * 60 * DEG, (k + 1) / 24 * 60 * DEG
        for _, x in ipairs({ -4 * DEG, 4 * DEG }) do s[#s + 1] = { x, y0 }; s[#s + 1] = { x, y1 } end
    end
    lines("acm_va_lines", s, "acm_va")
end
group("acm_bst", nil, { "HUD_ACM" }, { vis(2.5, 3.5) })
do
    local s = {}
    local rx, ry, cy, n = 2.25 * DEG, 3.5 * DEG, -2 * DEG, 32
    for k = 0, n - 1, 2 do
        local t1, t2 = k / n * 2 * math.pi, (k + 1) / n * 2 * math.pi
        s[#s + 1] = { rx * math.cos(t1), cy + ry * math.sin(t1) }; s[#s + 1] = { rx * math.cos(t2), cy + ry * math.sin(t2) }
    end
    lines("acm_bst_ellipse", s, "acm_bst")
end

-- ================================================================ A/G (NTM 1F-20A-1 figs 1-75..1-80, pp 1-92, 1-122)
-- CCIP pipper: circle with centre dot on the computed impact point (bombs, rockets, A/G guns)
group("ccip_g", nil, { "HUD_CCIP_V", "HUD_CCIP_X", "HUD_CCIP_Y", "HUD_CCIP_FLASH" },
      { vis(0.5, 1.5), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 },
        { "parameter_in_range", 3, -0.5, 0.5 } })     -- flashes after the last weapon of the program
lines("ccip_circle", circle_segs(9, 20), "ccip_g")
lines("ccip_dot", circle_segs(1.5, 8), "ccip_g", nil, nil, nil, 3.0)
-- delivery mode legend (fig 1-77 / 1-78 / 1-80): CCIP, AUTO, MAN + mils depression
for _, m in ipairs({ { 1, "CCIP" }, { 3, "AUTO" } }) do
    group("agmd_" .. m[1], nil, { "WPN_AG_MD" }, { vis(m[1] - 0.5, m[1] + 0.5) })
    text("agmd_t" .. m[1], m[2], nil, { 92, -150 }, "LeftCenter", "agmd_" .. m[1])
end
group("agmd_2", nil, { "WPN_AG_MD" }, { vis(1.5, 2.5) })
text("agmd_t2", "MAN %3.0f", "HUD_MAN_MIL", { 92, -150 }, "LeftCenter", "agmd_2")
-- displayed impact line (DIL): CCIP reticle to the FPV, drawn as 10 mrad segments up to the computed length
group("dil_g", "ccip_g", { "HUD_DIL_ROT" }, { { "rotate_using_parameter", 0, 1.0 } })
for k = 1, 40 do
    group("dil_s" .. k, "dil_g", { "HUD_DIL_LEN" }, { vis(9 + k * 10, 1e6) })
    lines("dil_l" .. k, { { 0, 9 + (k - 1) * 10 }, { 0, 9 + k * 10 } }, "dil_s" .. k)
end
-- gun / rocket maximum range cues (p 1-118): ticks at 3 and 9 o'clock while inside maximum range
group("maxr_g", "ccip_g", { "HUD_MAXR_V", "WPN_SEL" }, { vis(-0.5, 0.5), { "parameter_in_range", 1, 0.5, 5.5 } })
lines("maxr_l", { { -9, 0 }, { -15, 0 }, { 9, 0 }, { 15, 0 } }, "maxr_g")
-- AUTO (fig 1-78): azimuth steering line through the release point, release cue (3 deg above the FPV at 15 s,
-- moving down to the FPV from 3 s), steering diamond under the heading scale, SEC time to release, TGT range nm
group("auto_g", nil, { "HUD_AUTO_V" }, { vis(0.5, 1.5) })
group("asl_g", "auto_g", { "HUD_ASL_X" }, { { "move_left_right_using_parameter", 0, 1.0 } })
lines("asl_l", { { 0, -170 }, { 0, 150 } }, "asl_g", nil, nil, nil, 1.0)
group("rcue_g", "asl_g", { "HUD_RCUE_V", "HUD_RCUE_Y" }, { vis(0.5, 1.5), { "move_up_down_using_parameter", 1, 1.0 } })
lines("rcue_l", { { -14, 0 }, { 14, 0 } }, "rcue_g", nil, nil, nil, 2.0)
group("hsteer_g", "auto_g", { "HUD_HDG_STEER" }, { { "move_left_right_using_parameter", 0, 1.0 } })
lines("hsteer_d", { { 0, 182 }, { 5, 177 }, { 5, 177 }, { 0, 172 }, { 0, 172 }, { -5, 177 }, { -5, 177 }, { 0, 182 } }, "hsteer_g")
text("auto_sec", "SEC %2.0f", "HUD_AUTO_SEC", { 92, -165 }, "LeftCenter", "auto_g")
text("auto_tgt", "TGT %4.1f", "HUD_AUTO_TGT", { 92, -180 }, "LeftCenter", "auto_g")
-- manual depressed reticle (fig 1-80): circle with centre dot at the program depression below the gun line
group("man_g", nil, { "HUD_MAN_V", "HUD_MAN_Y" }, { vis(0.5, 1.5), { "move_up_down_using_parameter", 1, 1.0 } })
lines("man_c", circle_segs(12, 24), "man_g")
lines("man_d", circle_segs(1.5, 8), "man_g", nil, nil, nil, 3.0)
lines("man_t", { { -20, 0 }, { -12, 0 }, { 12, 0 }, { 20, 0 } }, "man_g")
-- pullup cue (3 deg below the FPV, rises toward it as the 4 g / 2 s recovery margin shrinks) and breakaway X
group("pull_g", nil, { "HUD_PULL_V", "HUD_FPM_X", "HUD_PULL_Y" },
      { vis(0.5, 1.5), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 } })
lines("pull_l", { { -24, 0 }, { -10, 0 }, { 10, 0 }, { 24, 0 }, { -24, 0 }, { -24, 5 }, { 24, 0 }, { 24, 5 } }, "pull_g")
group("brk_ag_g", nil, { "HUD_BRK_AG" }, { vis(0.5, 1.5) })
lines("brk_ag_x", { { -60, -60 }, { 60, 60 }, { -60, 60 }, { 60, -60 } }, "brk_ag_g", nil, nil, nil, 2.2)
-- Harpoon (what-if store): launch mode and range to the designated target
group("hpn_g", nil, { "WPN_SEL", "WPN_MASTER" }, { vis(7.5, 8.5), { "parameter_in_range", 1, 1.5, 2.5 } })
for _, m in ipairs({ { 1, "BOL" }, { 2, "RBL" } }) do
    group("hpn_m" .. m[1], "hpn_g", { "WPN_HPN_MODE" }, { vis(m[1] - 0.5, m[1] + 0.5) })
    text("hpn_mt" .. m[1], m[2], nil, { 92, -150 }, "LeftCenter", "hpn_m" .. m[1])
end
group("hpn_r", "hpn_g", { "AG_TGT_V" }, { vis(0.5, 1.5) })
text("hpn_rng", "R %3.0f", "HUD_HPN_RNG", { 92, -165 }, "LeftCenter", "hpn_r")
group("hpn_in", "hpn_g", { "HUD_HPN_INRNG" }, { vis(0.5, 1.5) })
text("hpn_in_t", "IN RNG", nil, { 0, -60 }, "CenterCenter", "hpn_in")
-- target designator diamond (TDC assigned to the HUD) / designated target (inertially stabilised, filled centre)
group("agtd_g", nil, { "HUD_AGTD_V", "HUD_AGTD_X", "HUD_AGTD_Y" },
      { vis(0.5, 1.5), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 } })
lines("agtd_diamond", { { 0, 10 }, { 10, 0 }, { 10, 0 }, { 0, -10 }, { 0, -10 }, { -10, 0 }, { -10, 0 }, { 0, 10 } }, "agtd_g")
group("agtd_des_g", "agtd_g", { "HUD_AGTD_DES" }, { vis(0.5, 1.5) })
lines("agtd_des_dot", circle_segs(2, 8), "agtd_des_g", nil, nil, nil, 3.5)
-- selected A/G weapon and quantity (bottom centre, as SW2 in A/A)
for _, w in ipairs({ { 4, "GP%1.0f", "WPN_N_SEL" }, { 5, "RKT%1.0f", "WPN_N_SEL" }, { 6, "MAV%1.0f", "WPN_N_SEL" },
                     { 7, "LGB%1.0f", "WPN_N_SEL" }, { 8, "HPN%1.0f", "WPN_N_SEL" } }) do
    group("agw_" .. w[1], nil, { "WPN_SEL", "WPN_MASTER" }, { vis(w[1] - 0.5, w[1] + 0.5), { "parameter_in_range", 1, 1.5, 2.5 } })
    text("agw_t" .. w[1], w[2], w[3], { -6, -99 }, "CenterCenter", "agw_" .. w[1])
end

-- ================================================================ fig 1-67 additions
-- (AIM-9 search field-of-view circle removed: the seeker cue above shows the pointing position instead)
-- ghost target locator: target locator box drawn as corners when tracking data are unreliable (STT memory)
group("ghost_g", "td_grp", { "RDR_STT_MEM" }, { vis(0.5, 1.5) })
lines("ghost_corners", { { -16, 16 }, { -9, 16 }, { -16, 16 }, { -16, 9 }, { 16, 16 }, { 9, 16 }, { 16, 16 }, { 16, 9 },
                         { -16, -16 }, { -9, -16 }, { -16, -16 }, { -16, -9 }, { 16, -16 }, { 9, -16 }, { 16, -16 }, { 16, -9 } }, "ghost_g")
-- weapon-not-ready X superimposed on the missiles / guns remaining legend (master arm SAFE)
group("wnr_aam", nil, { "WPN_ARM", "WPN_SEL" }, { vis(-0.5, 0.5), { "parameter_in_range", 1, 1.5, 3.5 } })
lines("wnr_aam_x", { { -22, -92 }, { 10, -106 }, { -22, -106 }, { 10, -92 } }, "wnr_aam")
group("wnr_gun", nil, { "WPN_ARM", "WPN_SEL" }, { vis(-0.5, 0.5), { "parameter_in_range", 1, 0.5, 1.5 } })
lines("wnr_gun_x", { { -16, -118 }, { 16, -132 }, { -16, -132 }, { 16, -118 } }, "wnr_gun")

-- Maverick seeker line of sight (Systems/maverick.lua): circle where the seeker looks
group("mav_los_g", nil, { "HUD_MAV_V", "HUD_MAV_DX", "HUD_MAV_DY" },    -- DX / DY = the angles pinned to the glass
      { vis(0.5, 1.5), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 } })
lines("mav_los_c", circle_segs(14, 20), "mav_los_g")
-- MAV seeker marker: circle with four ticks and a centre dot, so it reads as a seeker pointer, not a generic circle
lines("mav_los_t", { { -24, 0 }, { -14, 0 }, { 14, 0 }, { 24, 0 }, { 0, 24 }, { 0, 14 }, { 0, -14 }, { 0, -24 },
                     { -2, 0 }, { 2, 0 } }, "mav_los_g")
