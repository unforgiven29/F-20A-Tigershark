-- Installs the APG-67 radar world feed into Saved Games\DCS\Scripts (called from entry.lua at DCS start).
-- Copies Scripts\F20A_RadarExport.lua (always refreshed, so mod updates propagate) and appends one dofile line
-- to Export.lua if it is not there yet. Never throws: any failure is only logged.
local function log_msg(m) if log and log.write then log.write("F20A", log.INFO, m) end end
local function install(mod_path)
    if not (io and io.open and lfs and lfs.writedir) then return "no file access in this environment" end
    local wd = lfs.writedir()                                   -- ends with a path separator
    local scripts = wd .. "Scripts"
    if lfs.attributes(scripts, "mode") ~= "directory" and lfs.mkdir then lfs.mkdir(scripts) end
    local src = io.open(mod_path .. "/Scripts/F20A_RadarExport.lua", "rb")
    if not src then return "feed script missing in mod" end
    local body = src:read("*a"); src:close()
    local dst_path = scripts .. "/F20A_RadarExport.lua"
    local old = io.open(dst_path, "rb")
    local old_body = old and old:read("*a"); if old then old:close() end
    if old_body ~= body then
        local dst = io.open(dst_path, "wb"); if not dst then return "cannot write " .. dst_path end
        dst:write(body); dst:close()
    end
    local exp_path = scripts .. "/Export.lua"
    local e = io.open(exp_path, "rb")
    local exp = e and e:read("*a") or ""; if e then e:close() end
    if not exp:find("F20A_RadarExport.lua", 1, true) then
        local a = io.open(exp_path, "ab"); if not a then return "cannot append " .. exp_path end
        a:write("\n-- F-20A Tigershark APG-67 radar world feed (added by the F-20A mod)\n",
                "pcall(function() dofile(lfs.writedir() .. [[Scripts\\F20A_RadarExport.lua]]) end)\n")
        a:close()
        return "installed (Export.lua line added)"
    end
    return "up to date"
end
local ok, res = pcall(install, current_mod_path)
log_msg("APG-67 radar feed: " .. tostring(ok and res or ("error: " .. tostring(res))))
