-- F-20A HUD symbology. Units: milliradians (SetScale).
-- If symbols move the wrong distance or direction in game, adjust MOVE_GAIN / ROLL_GAIN.
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(MILLYRADIANS)

local MOVE_GAIN = 1.0
local ROLL_GAIN = 1.0
local COLOR = "HUD_GREEN"
local DEG = 17.4533   -- mrad per degree

local LINE_W = 1.2   -- stroke width, mrad

-- verts is a list of segment end points {a1, b1, a2, b2, ...}; each segment is drawn
-- as a thin filled quad (two triangles), which every DCS HUD renderer supports.
local function lines(name, verts, parent, params, ctrls, pos)
    local e = CreateElement "ceMeshPoly"
    e.name = name
    e.primitivetype = "triangles"
    local v, idx = {}, {}
    for i = 1, #verts - 1, 2 do
        local a, b = verts[i], verts[i + 1]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0 then
            local nx, ny = -dy / len * LINE_W / 2, dx / len * LINE_W / 2
            local base = #v
            v[#v + 1] = { a[1] + nx, a[2] + ny }
            v[#v + 1] = { b[1] + nx, b[2] + ny }
            v[#v + 1] = { b[1] - nx, b[2] - ny }
            v[#v + 1] = { a[1] - nx, a[2] - ny }
            for _, k in ipairs({ 0, 1, 2, 0, 2, 3 }) do idx[#idx + 1] = base + k end
        end
    end
    e.vertices = v
    e.indices = idx
    e.material = COLOR
    e.init_pos = pos or { 0, 0, 0 }
    e.collimated = true
    e.isvisible = true
    e.use_mipfilter = true
    e.additive_alpha = true
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
    Add(e)
    return e
end

local function group(name, parent, params, ctrls)
    local e = CreateElement "ceSimple"
    e.name = name
    e.init_pos = { 0, 0, 0 }
    e.collimated = true
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
    Add(e)
    return e
end

-- boresight / gun cross
lines("boresight", { { -12, 0 }, { -4, 0 }, { 4, 0 }, { 12, 0 }, { 0, -12 }, { 0, -4 }, { 0, 4 }, { 0, 12 } },
      nil, nil, nil, { 0, 60 })

-- pitch ladder: rotates with roll, slides with pitch
group("roll_grp", nil, { "HUD_ROLL" }, { { "rotate_using_parameter", 0, ROLL_GAIN } })
group("pitch_grp", "roll_grp", { "HUD_PITCH" }, { { "move_up_down_using_parameter", 0, MOVE_GAIN } })
lines("horizon", { { -260, 0 }, { -40, 0 }, { 40, 0 }, { 260, 0 } }, "pitch_grp")
for d = -60, 60, 5 do
    if d ~= 0 then
        local y = d * DEG
        local tick = (d > 0) and -10 or 10
        local v
        if d > 0 then
            v = { { -110, y }, { -35, y }, { 35, y }, { 110, y },
                  { -110, y }, { -110, y + tick }, { 110, y }, { 110, y + tick } }
        else  -- dashed negative bars
            v = { { -110, y }, { -85, y }, { -65, y }, { -35, y }, { 35, y }, { 65, y }, { 85, y }, { 110, y },
                  { -110, y }, { -110, y + tick }, { 110, y }, { 110, y + tick } }
        end
        lines("ladder_" .. d, v, "pitch_grp")
    end
end

-- flight path marker (follows AoA / sideslip)
group("fpm_y", nil, { "HUD_FPM_Y" }, { { "move_up_down_using_parameter", 0, MOVE_GAIN } })
group("fpm_x", "fpm_y", { "HUD_FPM_X" }, { { "move_left_right_using_parameter", 0, MOVE_GAIN } })
local circ = {}
for i = 0, 15 do
    local a1, a2 = i / 16 * 2 * math.pi, (i + 1) / 16 * 2 * math.pi
    circ[#circ + 1] = { 8 * math.cos(a1), 8 * math.sin(a1) }
    circ[#circ + 1] = { 8 * math.cos(a2), 8 * math.sin(a2) }
end
for _, s in ipairs({ { -8, 0, -22, 0 }, { 8, 0, 22, 0 }, { 0, 8, 0, 18 } }) do
    circ[#circ + 1] = { s[1], s[2] }
    circ[#circ + 1] = { s[3], s[4] }
end
lines("fpm", circ, "fpm_x")

-- numeric readouts (only if the font helper is available in this DCS version)
if MakeFont then
    local FONT = MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 40, 255, 110, 255 }, 50, "f20_hud_font")
    local function text(name, param, fmt, pos, align)
        local t = CreateElement "ceStringPoly"
        t.name = name
        t.material = FONT
        t.init_pos = pos
        t.alignment = align or "CenterCenter"
        t.stringdefs = { 0.0075, 0.0075 * 0.75, 0, 0 }
        t.formats = { fmt }
        t.element_params = { param }
        t.controllers = { { "text_using_parameter", 0, 0 } }
        t.collimated = true
        t.use_mipfilter = true
        t.additive_alpha = true
        Add(t)
    end
    text("ias_txt", "HUD_IAS", "%3.0f", { -150, 0 }, "RightCenter")
    text("alt_txt", "HUD_ALT", "%5.0f", { 150, 0 }, "LeftCenter")
    text("hdg_txt", "HUD_HDG", "%03.0f", { 0, 160 })
    text("g_txt", "HUD_G", "G %3.1f", { -150, -70 }, "RightCenter")
    text("mach_txt", "HUD_MACH", "M %4.2f", { -150, -110 }, "RightCenter")
    text("aoa_txt", "HUD_AOA", "AOA %4.1f", { 150, -70 }, "LeftCenter")
    lines("ias_box", { { -195, -12 }, { -140, -12 }, { -140, -12 }, { -140, 12 },
                       { -140, 12 }, { -195, 12 }, { -195, 12 }, { -195, -12 } })
    lines("alt_box", { { 140, -12 }, { 215, -12 }, { 215, -12 }, { 215, 12 },
                       { 215, 12 }, { 140, 12 }, { 140, 12 }, { 140, -12 } })
end

-- heading tape across the top of the field of view (4 mrad per degree, clipped to a window)
do
    local TAPE_Y, HALF_W = 175, 70
    local mask = CreateElement "ceMeshPoly"
    mask.name = "hdg_tape_mask"
    mask.primitivetype = "triangles"
    mask.vertices = { { -HALF_W, TAPE_Y - 8 }, { HALF_W, TAPE_Y - 8 }, { HALF_W, TAPE_Y + 28 }, { -HALF_W, TAPE_Y + 28 } }
    mask.indices = { 0, 1, 2, 0, 2, 3 }
    mask.material = "HUD_CLEAR"
    mask.h_clip_relation = h_clip_relations.REWRITE_LEVEL
    mask.level = 9
    mask.collimated = true
    Add(mask)
    group("hdg_tape", nil, { "HUD_HDG_TAPE" }, { { "move_left_right_using_parameter", 0, MOVE_GAIN } })
    local segs = {}
    for deg = -40, 400, 5 do
        local x = deg * 4
        local h = (deg % 10 == 0) and 10 or 5
        segs[#segs + 1] = { x, TAPE_Y }; segs[#segs + 1] = { x, TAPE_Y + h }
    end
    do  -- ticks as thin quads, clipped to the tape window
        local v, idx = {}, {}
        for i = 1, #segs - 1, 2 do
            local a, b = segs[i], segs[i + 1]
            local base = #v
            v[#v + 1] = { a[1] - LINE_W / 2, a[2] }; v[#v + 1] = { b[1] - LINE_W / 2, b[2] }
            v[#v + 1] = { b[1] + LINE_W / 2, b[2] }; v[#v + 1] = { a[1] + LINE_W / 2, a[2] }
            for _, k in ipairs({ 0, 1, 2, 0, 2, 3 }) do idx[#idx + 1] = base + k end
        end
        local e = CreateElement "ceMeshPoly"
        e.name = "hdg_tape_ticks"
        e.primitivetype = "triangles"
        e.vertices = v
        e.indices = idx
        e.material = COLOR
        e.init_pos = { 0, 0, 0 }
        e.collimated = true
        e.parent_element = "hdg_tape"
        e.h_clip_relation = h_clip_relations.COMPARE
        e.level = 9
        Add(e)
    end
    lines("hdg_tape_caret", { { 0, TAPE_Y - 2 }, { -5, TAPE_Y - 10 }, { 0, TAPE_Y - 2 }, { 5, TAPE_Y - 10 } })
    if MakeFont then
        local FONT2 = MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 40, 255, 110, 255 }, 50, "f20_hud_font2")
        for deg = -30, 390, 30 do
            local t = CreateElement "ceStringPoly"
            t.name = "hdg_tape_lbl_" .. deg
            t.material = FONT2
            t.alignment = "CenterCenter"
            t.stringdefs = { 0.006, 0.0045, 0, 0 }
            t.value = string.format("%02d", (deg % 360) / 10)
            t.init_pos = { deg * 4, TAPE_Y + 20 }
            t.parent_element = "hdg_tape"
            t.collimated = true
            t.h_clip_relation = h_clip_relations.COMPARE
            t.level = 9
            Add(t)
        end
    end
end

-- ================================================================ radar (AN/APG-67) symbology
-- target designator diamond on the locked target's line of sight (HUD_TD_X/Y in mrad)
group("td_grp", nil, { "HUD_TD_X", "HUD_TD_Y", "HUD_TD_V" },
      { { "move_left_right_using_parameter", 0, MOVE_GAIN }, { "move_up_down_using_parameter", 1, MOVE_GAIN },
        { "parameter_in_range", 2, 0.5, 1.5 } })
lines("td_diamond", { { 0, 14 }, { 14, 0 }, { 14, 0 }, { 0, -14 }, { 0, -14 }, { -14, 0 }, { -14, 0 }, { 0, 14 } }, "td_grp")
-- ACM search patterns (HUD_ACM: 1 = HUD search 20x20 deg, 2 = vertical acquisition, 3 = boresight)
group("acm_hud", nil, { "HUD_ACM" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
do
    local h = 10 * DEG
    local segs = {}
    for _, e in ipairs({ { -h, -h, h, -h }, { h, -h, h, h }, { h, h, -h, h }, { -h, h, -h, -h } }) do
        local n = 6                                     -- dashed box
        for k = 0, n - 1, 2 do
            local t0, t1 = k / n, (k + 1) / n
            segs[#segs + 1] = { e[1] + (e[3] - e[1]) * t0, e[2] + (e[4] - e[2]) * t0 }
            segs[#segs + 1] = { e[1] + (e[3] - e[1]) * t1, e[2] + (e[4] - e[2]) * t1 }
        end
    end
    lines("acm_hud_box", segs, "acm_hud")
end
group("acm_va", nil, { "HUD_ACM" }, { { "parameter_in_range", 0, 1.5, 2.5 } })
lines("acm_va_lines", { { -5 * DEG, -5 * DEG }, { -5 * DEG, 30 * DEG }, { 5 * DEG, -5 * DEG }, { 5 * DEG, 30 * DEG } }, "acm_va")
group("acm_bore", nil, { "HUD_ACM" }, { { "parameter_in_range", 0, 2.5, 3.5 } })
do
    local segs, r = {}, 3 * DEG
    for k = 0, 23 do
        local a1, a2 = k / 24 * 2 * math.pi, (k + 1) / 24 * 2 * math.pi
        segs[#segs + 1] = { r * math.cos(a1), r * math.sin(a1) }; segs[#segs + 1] = { r * math.cos(a2), r * math.sin(a2) }
    end
    lines("acm_bore_circle", segs, "acm_bore")
end
-- target range / closure readouts (shown while locked)
if MakeFont then
    local FONT3 = MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 40, 255, 110, 255 }, 50, "f20_hud_font3")
    group("td_data", nil, { "HUD_TD_V" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
    for _, d in ipairs({ { "td_rng", "HUD_TGT_RNG", "R %4.1f", -40 }, { "td_vc", "HUD_TGT_VC", "VC %4.0f", -60 } }) do
        local t = CreateElement "ceStringPoly"
        t.name = d[1]
        t.material = FONT3
        t.alignment = "LeftCenter"
        t.stringdefs = { 0.0075, 0.0075 * 0.75, 0, 0 }
        t.formats = { d[3] }
        t.element_params = { d[2] }
        t.controllers = { { "text_using_parameter", 0, 0 } }
        t.init_pos = { 150, d[4] }
        t.parent_element = "td_data"
        t.collimated = true
        Add(t)
    end
end
