-- Runs entry.lua the way DCS does: plugin environment without pcall / io / lfs. plugin_done() must be reached.
local done = false
local env = { current_mod_path = ".", _ = function(s) return s end, dofile = function(p)
                  if p:find("aircraft.lua") then F20A_CFG = { external_model = "F20A", use_efm = true } end end,
              declare_plugin = function() end, mount_vfs_texture_path = function() end, mount_vfs_model_path = function() end,
              mount_vfs_liveries_path = function() end, mount_vfs_sound_path = function() end, make_flyable = function() end,
              make_view_settings = function() end, plugin_done = function() done = true end, print = print }
env.F20A_CFG = { external_model = "F20A", use_efm = true }
setmetatable(env, { __index = function(_, k) if k == "F20A_CFG" then return env.F20A_CFG end end, __newindex = rawset })
local chunk = assert(loadfile("entry.lua"))
setfenv(chunk, env)
local ok, err = pcall(chunk)
print(ok and "entry.lua ran without pcall/io/lfs" or ("entry.lua ERROR: " .. tostring(err)))
print("plugin_done reached: " .. tostring(done))
os.exit((ok and done) and 0 or 1)
