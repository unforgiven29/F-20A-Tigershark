-- F-20A Maverick strike range (mission script, loaded by a MISSION START -> DO SCRIPT trigger; Tools/build_missions.py).
-- 5 s after start it places red ground targets ahead of the player's F-20A, on the ground below its track:
--   * armour column on the move (T-72B / BMP-2), 14 nm ahead      -> AGM-65D contrast lock on a mover
--   * truck park (Ural-375), 12 nm ahead, 1.5 nm left               -> soft targets, area / point track
--   * patrol boat (if the point is over water) or a bunker-like static group (BTR-80) 16 nm ahead, 2 nm right
-- No SAMs: a range to practise the MAV display (uncage, TDC slew, TDC depress lock, IN RNG, launch).
-- F10 radio menu: respawn the targets / report the remaining count. Targets are red, invisible on the F10 map.
local function msg(t, d) trigger.action.outText(t, d or 10) end

local function player()
    for _, side in ipairs({ coalition.side.BLUE, coalition.side.RED }) do
        local ps = coalition.getPlayers(side)
        if ps and ps[1] and ps[1]:isExist() then return ps[1] end
    end
    return nil
end

local spawned = {}
local n_groups = 0

local function ground_group(name, units, x, y, heading, route_dist)
    local u = {}
    for k, t in ipairs(units) do
        local dx, dy = -math.cos(heading) * 25 * (k - 1), -math.sin(heading) * 25 * (k - 1)   -- column, 25 m spacing
        u[k] = { type = t, name = name .. "_" .. k, x = x + dx, y = y + dy, heading = heading, skill = "Average",
                 playerCanDrive = false }
    end
    local g = { name = name, task = "Ground Nothing", units = u, visible = false, hidden = true,
                route = { points = {
                    { x = x, y = y, type = "Turning Point", action = "Off Road", speed = route_dist > 0 and 8 or 0,
                      speed_locked = true, ETA = 0, ETA_locked = false, formation_template = "", task = { id = "ComboTask", params = { tasks = {} } } },
                    { x = x + math.cos(heading) * route_dist, y = y + math.sin(heading) * route_dist, type = "Turning Point",
                      action = "Off Road", speed = 8, speed_locked = true, ETA = 0, ETA_locked = false, formation_template = "",
                      task = { id = "ComboTask", params = { tasks = {} } } },
                } } }
    local ok, grp = pcall(coalition.addGroup, country.id.RUSSIA, Group.Category.GROUND, g)
    if ok and grp then spawned[#spawned + 1] = name; return true end
    env.info("F20A Maverick range: addGroup failed for " .. name .. ": " .. tostring(grp))
    return false
end

local function spawn_targets()
    local p = player()
    if not p then msg("Maverick range: no player aircraft found yet, retrying...", 5); return false end
    local pos = p:getPoint()
    local v = p:getVelocity()
    local hdg = math.atan2(v.z, v.x)
    if math.sqrt(v.x * v.x + v.z * v.z) < 20 then
        local o = p:getPosition().x; hdg = math.atan2(o.z, o.x)          -- on the ground / slow: aircraft nose
    end
    local function ahead(nm, side_nm)
        local d, s = nm * 1852, (side_nm or 0) * 1852
        return pos.x + math.cos(hdg) * d - math.sin(hdg) * s, pos.z + math.sin(hdg) * d + math.cos(hdg) * s
    end
    n_groups = n_groups + 1
    local tag = "F20A_MAV_" .. n_groups
    local x, y = ahead(14, 0)
    ground_group(tag .. "_Armour", { "T-72B", "BMP-2", "T-72B", "BMP-2" }, x, y, hdg + math.pi / 2, 4000)
    x, y = ahead(12, -1.5)
    ground_group(tag .. "_Trucks", { "Ural-375", "Ural-375", "Ural-375", "GAZ-66" }, x, y, hdg, 0)
    x, y = ahead(16, 2)
    ground_group(tag .. "_APCs", { "BTR-80", "BTR-80" }, x, y, hdg - math.pi / 2, 0)
    msg(string.format("Maverick range: armour column 14 nm ahead (moving), trucks 12 nm ahead / 1.5 nm left, APCs 16 nm / 2 nm right.\n" ..
        "A/G mode, select MAV on the stores display (or it is priority 1), uncage, slew the seeker with the TDC, TDC depress to lock, IN RNG, release."), 25)
    return true
end

local function remaining()
    local n = 0
    for _, name in ipairs(spawned) do
        local g = Group.getByName(name)
        if g and g:isExist() then for _, u in ipairs(g:getUnits()) do if u:isExist() and u:getLife() > 1 then n = n + 1 end end end
    end
    msg("Maverick range: " .. n .. " target vehicles remaining.", 8)
end

local menu = missionCommands.addSubMenu("F-20A Maverick range")
missionCommands.addCommand("Respawn targets ahead", menu, function() pcall(spawn_targets) end)
missionCommands.addCommand("Targets remaining", menu, function() pcall(remaining) end)

local tries = 0
timer.scheduleFunction(function()
    tries = tries + 1
    local ok, done = pcall(spawn_targets)
    if (ok and done) or tries > 12 then return nil end
    return timer.getTime() + 5
end, nil, timer.getTime() + 5)
env.info("F20A Maverick range script loaded")
