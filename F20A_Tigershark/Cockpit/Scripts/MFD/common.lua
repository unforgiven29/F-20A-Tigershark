-- Shared drawing helpers for the F-20A MFD pages.
-- Units: SetScale(FOV) -> the display face spans -1..+1 in x and y
-- (PNT_MFD_x_CENTER / _DOWN / _RIGHT connectors in Cockpit_F20A.edm).
if MFD_COMMON_LOADED then return end           -- loaded once per indicator (every page script dofiles it)
MFD_COMMON_LOADED = true
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)
-- DCS draws ceStringPoly text much larger than stringdefs suggest: ~5x on the HUD (0.2), but on the FOV-scaled DDI
-- faces ~12x (measured in game 2026-12-02: size 0.046 rendered 0.116 display units tall with 0.2 -> 0.2/2.5).
-- Every DDI / RWR text size is scaled by this. Sizes in the page scripts stay in display units.
MFD_TEXT_CAL = 0.08
MFD_ROOT = nil                                   -- page root: elements created without a parent attach here

MFD_LEVEL = 8
-- DCS moves non-collimated elements in METRES on the display plane, while SetScale(FOV) vertices are in display
-- half-widths. A move gain written in display units must be multiplied by the display's half-width in metres, or the
-- symbol is thrown ~10x off the screen (why the radar cursor and target squares never appeared).
-- Half-widths: PNT_MFD_L/R_* 0.068 m, PNT_RWR_* 0.035 m (Shapes/source/build_native_cockpit.py plane()).
MFD_M_PER_UNIT = MFD_M_PER_UNIT or 0.068
local function move_units(ctrls)
    if type(ctrls) ~= "table" then return ctrls end
    local out = {}
    for i, c in ipairs(ctrls) do
        if c[1] == "move_left_right_using_parameter" or c[1] == "move_up_down_using_parameter" then
            out[i] = { c[1], c[2], c[3] * MFD_M_PER_UNIT }
        else out[i] = c end
    end
    return out
end
local LINE_W = 0.012

-- full-screen background; also defines the clip area for everything else
function mfd_background(name)
    if MFD_BG_DONE then return end               -- one clip mask per DDI, shared by all pages
    MFD_BG_DONE = true
    local e = CreateElement "ceMeshPoly"
    e.name = name
    e.primitivetype = "triangles"
    e.vertices = { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }
    e.indices = { 0, 1, 2, 0, 2, 3 }
    e.init_pos = { 0, 0, 0 }
    e.material = "MFD_BG"
    e.h_clip_relation = h_clip_relations.REWRITE_LEVEL
    e.level = MFD_LEVEL
    e.collimated = false
    e.isvisible = true
    Add(e)
    return e
end

local function finish(e, parent, params, ctrls, pos)
    e.init_pos = pos or { 0, 0, 0 }
    e.h_clip_relation = h_clip_relations.COMPARE
    e.level = MFD_LEVEL
    e.collimated = false
    e.isvisible = true
    parent = parent or MFD_ROOT
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = move_units(ctrls) end
    Add(e)
    return e
end

function finish_tex(e, parent, params, ctrls, pos) return finish(e, parent, params, ctrls, pos) end

-- segments {a1, b1, a2, b2, ...} drawn as thin quads
function mfd_lines(name, segs, material, parent, params, ctrls, pos, width)
    local w = (width or LINE_W) / 2
    local v, idx = {}, {}
    for i = 1, #segs - 1, 2 do
        local a, b = segs[i], segs[i + 1]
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
    local e = CreateElement "ceMeshPoly"
    e.name = name
    e.primitivetype = "triangles"
    e.vertices = v
    e.indices = idx
    e.material = material or "MFD_GREEN"
    return finish(e, parent, params, ctrls, pos)
end

-- filled polygon (convex), e.g. sky / ground halves
function mfd_fill(name, verts, material, parent, params, ctrls, pos)
    local idx = {}
    for i = 1, #verts - 2 do idx[#idx + 1] = 0; idx[#idx + 1] = i; idx[#idx + 1] = i + 1 end
    local e = CreateElement "ceMeshPoly"
    e.name = name
    e.primitivetype = "triangles"
    e.vertices = verts
    e.indices = idx
    e.material = material
    return finish(e, parent, params, ctrls, pos)
end

function mfd_circle(name, r, n, material, parent, params, ctrls, pos)
    local segs = {}
    for i = 0, n - 1 do
        local a1, a2 = i / n * 2 * math.pi, (i + 1) / n * 2 * math.pi
        segs[#segs + 1] = { r * math.cos(a1), r * math.sin(a1) }
        segs[#segs + 1] = { r * math.cos(a2), r * math.sin(a2) }
    end
    return mfd_lines(name, segs, material, parent, params, ctrls, pos)
end

function mfd_group(name, parent, params, ctrls, pos)
    local e = CreateElement "ceSimple"
    e.name = name
    e.init_pos = pos or { 0, 0, 0 }
    e.collimated = false
    parent = parent or MFD_ROOT
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = move_units(ctrls) end
    Add(e)
    return e
end

local FONT = nil
if MakeFont then
    FONT = MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 60, 255, 120, 255 }, 50, "f20_mfd_font")
end

-- numeric/static text; params: parameter name (or nil for static), fmt: printf format
function mfd_text(name, text_or_fmt, param, pos, align, size, parent)
    if not FONT then return end
    local t = CreateElement "ceStringPoly"
    t.name = name
    t.material = FONT
    t.alignment = align or "CenterCenter"
    local s = (size or 0.075) * MFD_TEXT_CAL
    t.stringdefs = { s, s * 0.75, 0, 0 }
    if param then
        t.formats = { text_or_fmt }
        t.element_params = { param }
        t.controllers = { { "text_using_parameter", 0, 0 } }
    else
        t.value = text_or_fmt
    end
    t.init_pos = pos
    t.h_clip_relation = h_clip_relations.COMPARE
    t.level = MFD_LEVEL
    t.collimated = false
    t.use_mipfilter = true
    parent = parent or MFD_ROOT
    if parent then t.parent_element = parent end
    Add(t)
end

-- ---------------------------------------------------------------- DDI pages
-- Every page script starts with mfd_page(): a root group shown only while this DDI (DDI_SIDE, set by
-- MFD/ddi_left.lua / ddi_right.lua) shows that page (param DDI_<side>_PAGE, codes in weapon_commands.lua).
-- extra = optional { param, lo, hi } condition (e.g. the radar A/A or A/G domain).
function mfd_page(name, code, extra)
    MFD_ROOT = nil
    local pp = "DDI_" .. (DDI_SIDE or "L") .. "_PAGE"
    local params, ctrls = { pp }, { { "parameter_in_range", 0, code - 0.5, code + 0.5 } }
    if extra then params[2] = extra[1]; ctrls[2] = { "parameter_in_range", 1, extra[2], extra[3] } end
    mfd_group(name, nil, params, ctrls)
    MFD_ROOT = name
    return name
end
-- pushbutton label position (NTM fig 1-63: PB-1..5 left column bottom-to-top, PB-6..10 top row left-to-right,
-- PB-11..15 right column top-to-bottom, PB-16..20 bottom row right-to-left)
local PB_STEP = { -0.62, -0.31, 0.0, 0.31, 0.62 }
function PB_POS(n)
    if n <= 5 then return { -0.92, PB_STEP[n] }, "LeftCenter"
    elseif n <= 10 then return { PB_STEP[n - 5], 0.93 }, "CenterCenter"
    elseif n <= 15 then return { 0.92, PB_STEP[16 - n] }, "RightCenter"
    else return { PB_STEP[21 - n], -0.93 }, "CenterCenter" end
end
function mfd_pb(name, n, txt, param, size, parent)
    local pos, al = PB_POS(n)
    mfd_text(name, txt, param, pos, al, size or 0.05, parent)
end
-- box around a pushbutton label (selected option), width in characters
function mfd_pb_box(name, n, nchar, parent, params, ctrls)
    local pos = PB_POS(n)
    local w, h = 0.0195 * nchar + 0.025, 0.036
    local cx = pos[1]
    if n <= 5 then cx = pos[1] + w - 0.012 elseif n >= 11 and n <= 15 then cx = pos[1] - w + 0.012 end
    local x0, x1, y0, y1 = cx - w, cx + w, pos[2] - h, pos[2] + h
    mfd_lines(name, { { x0, y0 }, { x1, y0 }, { x1, y0 }, { x1, y1 }, { x1, y1 }, { x0, y1 }, { x0, y1 }, { x0, y0 } },
              "MFD_WHITE", parent, params, ctrls, nil, 0.008)
end
-- PB-18 IDX legend; boxed when continuous BIT has found a fault (p 1-56)
function mfd_idx(name, parent)
    mfd_pb(name, 18, "IDX", nil, nil, parent)
    mfd_group(name .. "_f", parent, { "BIT_FAULT" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
    mfd_pb_box(name .. "_box", 18, 3, name .. "_f")
end

-- video dot: soft gaussian sprite (texture MFD_VIDEO) whose opacity follows a parameter 0..1. Dots are sized to
-- overlap their neighbours so the picture is continuous (sensor video, not blocks).
-- rot (optional): turn the dot clockwise from "up" by rot radians (PPI dots lie along their radial: h = range extent,
-- w = azimuth extent). Rotated dots carry explicit texture coordinates instead of tex_params.
function mfd_dot(name, cx, cy, w, h, param, parent, rot)
    local e = CreateElement "ceTexPoly"
    e.name = name
    local hw, hh = w / 2, h / 2
    if rot and rot ~= 0 then
        local c, s = math.cos(rot), math.sin(rot)
        local function v(u, t) return { u * c + t * s, -u * s + t * c } end
        e.vertices = { v(-hw, -hh), v(hw, -hh), v(hw, hh), v(-hw, hh) }
        e.tex_coords = { { 0, 1 }, { 1, 1 }, { 1, 0 }, { 0, 0 } }
    else
        e.vertices = { { -hw, -hh }, { hw, -hh }, { hw, hh }, { -hw, hh } }
        e.tex_params = { 0.5, 0.5, 1 / w, 1 / h }
    end
    e.indices = { 0, 1, 2, 0, 2, 3 }
    e.material = "MFD_VIDEO"
    e.additive_alpha = true
    local el = finish_tex(e, parent, { param }, { { "opacity_using_parameter", 0 } }, { cx, cy, 0 })
    el.sprite = { w, h, rot or 0 }
    return el
end
