-- Tests Scripts/install_radar_export.lua with a temporary "Saved Games\DCS" folder.
local tmp = os.tmpname(); os.remove(tmp); os.execute("mkdir -p " .. tmp .. "/Scripts")
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
lfs = { writedir = function() return tmp .. "/" end,
        attributes = function(p, k) local f = io.open(p .. "/."); if f then f:close(); return "directory" end end,
        mkdir = function(p) os.execute("mkdir -p " .. p) end }
local logged = {}
log = { INFO = 1, write = function(_, _, m) logged[#logged + 1] = m end }
current_mod_path = "."
-- existing user Export.lua with other content
local f = io.open(tmp .. "/Scripts/Export.lua", "w"); f:write("-- user's other exports\nlocal tacview = 1\n"); f:close()
dofile("Scripts/install_radar_export.lua")
dofile("Scripts/install_radar_export.lua")             -- second DCS start
local exp = io.open(tmp .. "/Scripts/Export.lua"):read("*a")
local _, n = exp:gsub("F20A_RadarExport.lua", "")
check("Export.lua keeps the user's content", exp:find("tacview", 1, true) ~= nil)
check("dofile line added exactly once", n == 1)
check("feed script copied", io.open(tmp .. "/Scripts/F20A_RadarExport.lua") ~= nil)
check("logged result", logged[1]:find("installed") and logged[2]:find("up to date"))
-- refresh on mod update
f = io.open(tmp .. "/Scripts/F20A_RadarExport.lua", "w"); f:write("-- old version\n"); f:close()
dofile("Scripts/install_radar_export.lua")
local body = io.open(tmp .. "/Scripts/F20A_RadarExport.lua"):read("*a")
check("outdated copy refreshed from the mod", body:find("APG%-67") ~= nil)
-- the generated Export.lua runs (in a stub Export environment) and registers the callback
LuaExportAfterNextFrame = nil
local real_dofile = dofile
dofile = function(p) return real_dofile((p:gsub("\\", "/"))) end   -- Windows path separators on this test host
local chunk = assert(loadstring(exp))
chunk()
check("Export.lua loads the feed and chains LuaExportAfterNextFrame", type(LuaExportAfterNextFrame) == "function")
os.execute("rm -rf " .. tmp)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
