-- Offline renderer front-end for DCS cockpit indicator pages (ceMeshPoly / ceSimple / ceStringPoly).
-- Executes a page script with stubbed element API, evaluates parent chains and the controllers used by
-- this module for given parameter values, and writes resolved geometry as a Lua-free text format:
--   POLY <material> x1 y1 x2 y2 ... (triangles, 3 points per triangle)
--   TEXT <material> <size> <align> x y <text>
--   BOUNDS minx miny maxx maxy
-- usage: lua5.1 Tools/sim/render_page.lua <page.lua> <params_file> <out.txt>
-- params_file: lines "NAME value"
local page, params_file, out = arg[1], arg[2], arg[3]
local params = {}
for line in io.lines(params_file) do
    local k, v = line:match("^%s*([%w_]+)%s+(%S+)")
    if k then params[k] = tonumber(v) or 0 end
end
-- ---- stubbed DCS globals
LockOn_Options = { script_path = "Cockpit/Scripts/", common_script_path = "Tools/sim/common/" }
h_clip_relations = { REWRITE_LEVEL = 1, COMPARE = 2, INCREASE_IF_LEVEL = 3, DECREASE_IF_LEVEL = 4, NULL = 0 }
MILLYRADIANS, FOV, METERS = "mrad", "fov", "m"
function SetScale(s) SCALE = s end
function MakeFont(_, color, _, name) return "FONT:" .. name end
local elements, by_name = {}, {}
function CreateElement(kind) return { kind = kind } end
function Add(e) elements[#elements + 1] = e; if e.name then by_name[e.name] = e end end
dofile(page)
-- ---- evaluation
local function P(name) return params[name] or 0 end
local cache = {}
-- returns transform {x, y, rot, visible} of an element in its parent's frame (after controllers)
local function local_xf(e)
    local x, y = (e.init_pos and e.init_pos[1] or 0), (e.init_pos and e.init_pos[2] or 0)
    local rot, vis = 0, (e.isvisible ~= false)
    for _, c in ipairs(e.controllers or {}) do
        local name, idx = c[1], c[2]
        local pv = e.element_params and e.element_params[idx + 1] and P(e.element_params[idx + 1]) or 0
        -- DCS: on a SetScale(MILLYRADIANS) indicator vertices are in mrad but move_* controllers move in RADIANS
        -- (F-104 / A-4E community HUDs feed radian parameters with gain 1); FOV indicators move in FOV units.
        -- FOV (non-collimated) indicators move in metres: divide by the page's half-width in metres (MFD/common.lua)
        local mu = (SCALE == MILLYRADIANS) and 1000 or (SCALE == FOV and MFD_M_PER_UNIT and 1 / MFD_M_PER_UNIT) or 1
        if name == "move_left_right_using_parameter" then x = x + pv * c[3] * mu
        elseif name == "move_up_down_using_parameter" then y = y + pv * c[3] * mu
        elseif name == "rotate_using_parameter" then rot = rot + pv * c[3]
        elseif name == "parameter_in_range" then if not (pv >= c[3] and pv <= c[4]) then vis = false end
        elseif name == "opacity_using_parameter" then e._alpha = pv
        elseif name == "text_using_parameter" then
        else io.stderr:write("unknown controller " .. tostring(name) .. "\n") end
    end
    return x, y, rot, vis
end
local function world(e)
    if cache[e] then return unpack(cache[e]) end
    local x, y, rot, vis = local_xf(e)
    local ox, oy, orot, ovis = 0, 0, 0, true
    if e.parent_element then
        local pe = by_name[e.parent_element]
        if not pe then io.stderr:write("missing parent " .. e.parent_element .. " for " .. tostring(e.name) .. "\n")
        else ox, oy, orot, ovis = world(pe) end
    end
    -- child position rotates with the parent's rotation
    local c, s = math.cos(orot), math.sin(orot)
    local wx, wy = ox + x * c - y * s, oy + x * s + y * c
    local r = { wx, wy, orot + rot, ovis and vis }
    cache[e] = r
    return unpack(r)
end
local f = assert(io.open(out, "w"))
local minx, miny, maxx, maxy = 1e9, 1e9, -1e9, -1e9
local function grow(x, y, name)
    if x < minx then minx = x end; if x > maxx then maxx = x end
    if y < miny then miny = y end; if y > maxy then maxy = y end
end
for _, e in ipairs(elements) do
    local x, y, rot, vis = world(e)
    if vis and e.kind == "ceMeshPoly" and e.vertices then
        local c, s = math.cos(rot), math.sin(rot)
        local pts = {}
        for _, i in ipairs(e.indices or {}) do
            local v = e.vertices[i + 1]
            local px, py = x + v[1] * c - v[2] * s, y + v[1] * s + v[2] * c
            pts[#pts + 1] = string.format("%.4f %.4f", px, py)
            grow(px, py, e.name)
        end
        f:write("POLY ", tostring(e.material), " ", e.name or "?", " ", tostring(e.h_clip_relation or 0), " ",
                tostring(e.level or 0), " ", table.concat(pts, " "), "\n")
    elseif vis and e.kind == "ceTexPoly" and e.sprite then
        local a = e._alpha or 1
        if a > 0.01 then
            f:write(string.format("SPRITE %s %s %d %d %.4f %.4f %.4f %.4f %.3f %.5f\n", tostring(e.material), e.name or "?",
                    e.h_clip_relation or 0, e.level or 0, x, y, e.sprite[1], e.sprite[2], a, e.sprite[3] or 0))
        end
        grow(x, y)
    elseif vis and e.kind == "ceStringPoly" then
        local txt = e.value
        if not txt and e.formats then
            local pv = e.element_params and P(e.element_params[1]) or 0
            local ok, s = pcall(string.format, e.formats[1], pv)
            txt = ok and s or e.formats[1]
        end
        local size = e.stringdefs and e.stringdefs[1] or 0.01
        f:write(string.format("TEXT %s %s %d %d %.5f %s %.4f %.4f %s\n", tostring(e.material), e.name or "?",
                e.h_clip_relation or 0, e.level or 0, size, e.alignment or "CenterCenter", x, y, (txt or ""):gsub("\n", "|")))
        grow(x, y)
    end
end
f:write(string.format("BOUNDS %.4f %.4f %.4f %.4f\n", minx, miny, maxx, maxy))
f:close()
