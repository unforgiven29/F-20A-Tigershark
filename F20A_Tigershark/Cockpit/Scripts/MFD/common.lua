-- Shared drawing helpers for the F-20A MFD pages.
-- Units: SetScale(FOV) -> the display face spans -1..+1 in x and y
-- (PNT_MFD_x_CENTER / _DOWN / _RIGHT connectors in Cockpit_F20A.edm).
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

MFD_LEVEL = 8
local LINE_W = 0.012

-- full-screen background; also defines the clip area for everything else
function mfd_background(name)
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
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
    Add(e)
    return e
end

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
    if parent then e.parent_element = parent end
    if params then e.element_params = params end
    if ctrls then e.controllers = ctrls end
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
    local s = size or 0.075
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
    if parent then t.parent_element = parent end
    Add(t)
end
