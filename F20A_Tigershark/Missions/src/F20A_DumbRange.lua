-- F-20A Dumb Range: red MiG-29S pairs that fly straight and never fight back.
-- Every red group gets ROE WEAPON HOLD and ALARM STATE GREEN, and its route has no engage task, so the aircraft
-- ignore the player, do not evade and do not fire. Use it for radar, missile and weapon-delivery practice.
-- Loaded by a MISSION START -> DO SCRIPT trigger (built by Tools/build_missions.py).
if F20A_DUMB_RANGE_LOADED then return end
F20A_DUMB_RANGE_LOADED = true

local RANGE_TYPE = "MiG-29S"
local PAIR_SIZE = 2
local MAX_GROUPS = 4
local serial = 0
local spawned = {}

local function message(text, duration)
    trigger.action.outTextForCoalition(coalition.side.BLUE, "[F-20A Dumb Range] " .. text, duration or 8)
end

local function playerPoint()
    local unit = Unit.getByName("F20A_PLAYER_1")
    if unit then
        local ok, point = pcall(function() return unit:getPoint() end)
        if ok and point then return point, unit end
    end
    return { x = -350000, y = 6000, z = 590000 }, nil
end

local function playerHeading(unit)
    if unit then
        local ok, pos = pcall(function() return unit:getPosition() end)
        if ok and pos and pos.x then return math.atan2(pos.x.z, pos.x.x) end
    end
    return 0
end

local function groupAlive(group)
    local ok, alive = pcall(function() return group:isExist() and group:getSize() > 0 end)
    return ok and alive == true
end

local function pruneGroups()
    for i = #spawned, 1, -1 do
        if not groupAlive(spawned[i]) then table.remove(spawned, i) end
    end
end

-- passive: ROE weapon hold, alarm green. Applied once the group exists in the scripting environment.
local function makePassive(group)
    local ok, err = pcall(function()
        local controller = group:getController()
        controller:setOption(AI.Option.Air.id.ROE, AI.Option.Air.val.ROE.WEAPON_HOLD)
        controller:setOption(AI.Option.Air.id.ALARM_STATE, AI.Option.Air.val.ALARM_STATE.GREEN)
    end)
    if not ok then env.warning("F20A dumb range: could not set passive options: " .. tostring(err)) end
end

local function spawnPair()
    pruneGroups()
    if #spawned >= MAX_GROUPS then
        message("Group limit reached. Despawn the pairs first.", 8)
        return
    end
    local point, unit = playerPoint()
    -- 12 nm ahead of the player on the player's heading, at 20,000 ft, flying away from the player at 250 kt
    local heading = playerHeading(unit)
    local ahead = 12 * 1852
    local cx, cz = point.x + math.cos(heading) * ahead, point.z + math.sin(heading) * ahead
    local alt = 6100
    local straightX, straightZ = cx + math.cos(heading) * 60000, cz + math.sin(heading) * 60000
    serial = serial + 1
    local name = string.format("F20A_DUMB_%03d", serial)
    local units = {}
    for i = 1, PAIR_SIZE do
        local side = (i - (PAIR_SIZE + 1) / 2) * 500
        units[i] = {
            name = name .. "_U" .. i, type = RANGE_TYPE,
            x = cx - math.sin(heading) * side, y = cz + math.cos(heading) * side,
            alt = alt, alt_type = "BARO", speed = 250, heading = heading, psi = -heading,
            skill = "Average", onboard_num = string.format("%03d", serial * 10 + i),
            payload = { pylons = {}, fuel = 3380, flare = 30, chaff = 30, gun = 100 },
        }
    end
    local data = {
        name = name, task = "Nothing", start_time = 0, hidden = false, uncontrolled = false,
        taskSelected = true, communication = false, frequency = 124, modulation = 0,
        x = cx, y = cz, units = units,
        route = { points = {
            [1] = { x = cx, y = cz, alt = alt, alt_type = "BARO", speed = 250, speed_locked = true,
                    type = "Turning Point", action = "Turning Point", ETA = 0, ETA_locked = false, name = "Dumb start",
                    formation_template = "", task = { id = "ComboTask", params = { tasks = {} } } },
            [2] = { x = straightX, y = straightZ, alt = alt, alt_type = "BARO", speed = 250, speed_locked = true,
                    type = "Turning Point", action = "Turning Point", ETA = 0, ETA_locked = false, name = "Dumb leg",
                    formation_template = "", task = { id = "ComboTask", params = { tasks = {} } } },
        } },
    }
    local ok, group = pcall(coalition.addGroup, country.id.RUSSIA, Group.Category.AIRPLANE, data)
    if not ok or not group then
        message("Spawn failed for " .. RANGE_TYPE .. ": " .. tostring(group), 12)
        env.error("F20A dumb range spawn failed: " .. tostring(group))
        return
    end
    table.insert(spawned, group)
    -- the controller is only reachable once the group is in the environment: make it passive one second later
    timer.scheduleFunction(function() if groupAlive(group) then makePassive(group) end; return nil end, nil, timer.getTime() + 1)
    message(string.format("Pair %d placed 12 nm ahead, passive (weapon hold). Fire away.", serial), 8)
end

local function despawnAll()
    local removed = 0
    for i = #spawned, 1, -1 do
        local group = spawned[i]
        if groupAlive(group) then pcall(function() group:destroy() end); removed = removed + 1 end
        table.remove(spawned, i)
    end
    message("Removed " .. removed .. " dumb range pair(s).", 8)
end

local function wrap(fn)
    return function()
        local ok, err = pcall(fn)
        if not ok then env.info("F20A dumb range error: " .. tostring(err)); message("Error: " .. tostring(err), 10) end
    end
end

local function buildMenu()
    local ok, err = pcall(function()
        local menu = missionCommands.addSubMenu("F-20A Dumb Range")
        missionCommands.addCommand("Place MiG-29S pair (passive, 12 nm)", menu, wrap(spawnPair))
        missionCommands.addCommand("Despawn all pairs", menu, wrap(despawnAll))
    end)
    env.info("F20A dumb range menu: " .. (ok and "created" or ("FAILED " .. tostring(err))))
    return nil
end

env.info("F20A dumb range script loaded")
timer.scheduleFunction(buildMenu, nil, timer.getTime() + 2)
-- one pair ready from the start
timer.scheduleFunction(function() wrap(spawnPair)(); return nil end, nil, timer.getTime() + 10)
