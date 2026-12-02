-- Loads both input profiles with a stub DCS input environment and checks the F-20A bindings.
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and k:match("^iCommand") then return 999 end end })
function _(s) return s end
function join(a, b) for _, v in ipairs(b) do a[#a + 1] = v end end
local fails = 0
for _, dev in ipairs({ "keyboard", "joystick" }) do
    function external_profile() return { keyCommands = { { down = 84, name = "base fire" }, { down = 350, name = "base pickle" }, { down = 1, name = "base other" } }, axisCommands = {} } end
    folder = "Input/" .. dev .. "/"
    local res = dofile("Input/" .. dev .. "/default.lua")
    local n, fire, trig, keys = 0, false, false, 0
    for _, c in ipairs(res.keyCommands) do
        if c.down == 84 or c.down == 350 then fire = true end
        if c.down == 4006 and c.cockpit_device_id == 6 then trig = true end
        if c.combos then keys = keys + 1 end
        n = n + 1
    end
    print(string.format("%-8s %d commands, native fire removed: %s, trigger on WEAPONS device: %s, with keys: %d", dev, n, tostring(not fire), tostring(trig), keys))
    if fire or not trig then fails = fails + 1 end
end
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
