-- Loads Cockpit/Scripts/clickabledata.lua with stubbed clickable helpers (DCS uses _() for the hint texts).
package.preload["i_18n"] = function() return { translate = function(s) return s end } end
LockOn_Options = { script_path = "Cockpit/Scripts/", common_script_path = "Tools/sim/common/" }
function _(s) return s end
local n = 0
local function mk(...) n = n + 1; return { ... } end
default_button, default_axis_limited, default_2_position_tumb, default_axis, multiposition_switch, default_3_position_tumb = mk, mk, mk, mk, mk, mk
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and k:match("^default_") then return mk end end })
local real_dofile = dofile
function dofile(p) if p:find("clickable_defs") then return end return real_dofile(p) end
real_dofile("Cockpit/Scripts/clickabledata.lua")
local c = 0; for _ in pairs(elements) do c = c + 1 end
print("clickabledata OK:", c, "elements")
os.exit(c > 1000 and 0 or 1)
