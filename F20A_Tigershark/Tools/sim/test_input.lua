-- Loads both input profiles with a stub DCS input environment and checks the F-20A bindings.
local ids, next_id = {}, 2000          -- each iCommand name gets its own id (as in DCS)
setmetatable(_G, { __index = function(_, k)
    if type(k) == "string" and k:match("^iCommand") then
        if not ids[k] then ids[k] = next_id; next_id = next_id + 1 end
        return ids[k]
    end
end })
function join(a, b) for _, v in ipairs(b) do a[#a + 1] = v end end
local fails = 0
for _, dev in ipairs({ "keyboard", "joystick" }) do
    function external_profile() return { keyCommands = { { down = 84, name = "base fire" }, { down = 350, name = "base pickle" }, { down = 1, name = "base other" } }, axisCommands = {} } end
    -- as in DCS: `folder` and `_` exist only in the profile file's own environment; files it dofile()s run in
    -- the global environment, where neither exists
    local env = setmetatable({ folder = "Input/" .. dev .. "/", _ = function(s) return s end }, { __index = _G })
    local chunk = assert(loadfile("Input/" .. dev .. "/default.lua"))
    setfenv(chunk, env)
    assert(rawget(_G, "folder") == nil and rawget(_G, "_") == nil)
    local res = chunk()
    local n, fire, trig, keys = 0, false, false, 0
    for _, c in ipairs(res.keyCommands) do
        if c.down == 84 or c.down == 350 then fire = true end
        if c.down == 4006 and c.cockpit_device_id == 6 then trig = true end
        if c.combos then keys = keys + 1 end
        n = n + 1
    end
    -- DCS refuses a profile in which two key commands are the same command (down/up/pressed, device, values)
    local seen, dups = {}, 0
    for _, c in ipairs(res.keyCommands) do
        local h = table.concat({ tostring(c.down), tostring(c.up), tostring(c.pressed), tostring(c.cockpit_device_id),
                                 tostring(c.value_down), tostring(c.value_up), tostring(c.value_pressed) }, "|")
        if seen[h] then dups = dups + 1; print("  DUPLICATE: " .. tostring(c.name) .. " / " .. tostring(seen[h])) end
        seen[h] = c.name
    end
    if dups > 0 then fails = fails + 1 end
    print(string.format("%-8s %d commands, native fire removed: %s, trigger on WEAPONS device: %s, with keys: %d", dev, n, tostring(not fire), tostring(trig), keys))
    if fire or not trig then fails = fails + 1 end
end
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
