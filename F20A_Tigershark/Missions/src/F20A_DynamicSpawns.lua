-- F-20A Dynamic Spawn Range (mission script, loaded by a MISSION START -> DO SCRIPT trigger).
-- Source of truth: Missions/src/F20A_DynamicSpawns.lua; Tools/build_missions.py writes it into the .miz files.
-- Radio menu (\) > F10 Other > F-20A Dynamic Spawns (no map markers needed): F-20A wingmen and armed red fighters that engage the player's side.
-- coalition.addGroup is used only for AI groups (never for the client slot).
-- Group data follow the DCS mission format: x = north, y = east, heading radians clockwise from north,
-- frequency in MHz, western callsigns as { [1] = name index, [2] = flight, [3] = element, name = "Enfield11" },
-- eastern callsigns as a number.

local F20_TYPE = "F20A"
local spawned = {}
local spawnSerial = 0
local automaticRedSpawns = false
local MAX_DYNAMIC_GROUPS = 12
local FALLBACK = { x = -350000, y = 590000, alt = 6000 }
local CALLSIGNS = { "Enfield", "Springfield", "Uzi", "Colt", "Dodge", "Ford", "Chevy", "Pontiac" }

-- loadouts (DCS CLSIDs). If a red loadout is refused the group is spawned again with guns only.
local AIM9P = "{AIM-9L}"
local R73 = "{FC23864E-3B80-48E3-9C03-4DA8B1D7497B}"
local R27R = "{9B25D316-0434-4954-868F-D51DB1A38DF0}"
local TYPES = {
    [F20_TYPE] = { fuel = 2048, flare = 15, chaff = 30, gun = 100,
                   pylons = { [1] = { CLSID = AIM9P }, [7] = { CLSID = AIM9P } } },
    ["MiG-29S"] = { fuel = 3380, flare = 30, chaff = 30, gun = 100,
                    pylons = { [1] = { CLSID = R73 }, [2] = { CLSID = R73 }, [3] = { CLSID = R27R },
                               [5] = { CLSID = R27R }, [6] = { CLSID = R73 }, [7] = { CLSID = R73 } } },
    ["Su-27"] = { fuel = 5590, flare = 96, chaff = 96, gun = 100,
                  pylons = { [1] = { CLSID = R73 }, [2] = { CLSID = R73 }, [3] = { CLSID = R27R }, [4] = { CLSID = R27R },
                             [7] = { CLSID = R27R }, [8] = { CLSID = R27R }, [9] = { CLSID = R73 }, [10] = { CLSID = R73 } } },
}

-- DCS's mission scripting sandbox has no math.randomseed (it is already seeded by the sim): only call it when it exists
if math.randomseed then math.randomseed(math.floor(timer.getTime() * 1000) + 37) end

local function message(text, duration)
    trigger.action.outTextForCoalition(coalition.side.BLUE, "[F-20A] " .. text, duration or 8)
end

local function playerPosition()
    local unit = Unit.getByName("F20A_PLAYER_1")
    if unit then
        local ok, point = pcall(function() return unit:getPoint() end)
        if ok and point then return { x = point.x, y = point.z, alt = point.y } end
    end
    return { x = FALLBACK.x, y = FALLBACK.y, alt = FALLBACK.alt }
end

local function groupAlive(group)
    if not group then return false end
    local ok, alive = pcall(function() return group:isExist() and group:getSize() > 0 end)
    return ok and alive == true
end

local function pruneGroups()
    for i = #spawned, 1, -1 do
        if not groupAlive(spawned[i].group) then table.remove(spawned, i) end
    end
end

local function countSide(side)
    pruneGroups()
    local count = 0
    for _, item in ipairs(spawned) do if item.side == side then count = count + 1 end end
    return count
end

local function randomPoint(origin, minRange, maxRange)
    local angle = math.random() * math.pi * 2
    local distance = minRange + math.random() * (maxRange - minRange)
    return { x = origin.x + math.cos(angle) * distance, y = origin.y + math.sin(angle) * distance }
end

-- route point; red fighters get an "engage air targets" task so they fight instead of flying a lane
local function makeWaypoint(x, y, altitude, speed, name, engage)
    local tasks = {}
    if engage then
        tasks[#tasks + 1] = { id = "EngageTargets", enabled = true, auto = false, number = 1,
                              params = { targetTypes = { [1] = "Air" }, priority = 0, maxDistEnabled = true, maxDist = 100000 } }
        tasks[#tasks + 1] = { id = "WrappedAction", enabled = true, auto = false, number = 2,
                              params = { action = { id = "Option", params = { name = 0, value = 0 } } } }   -- ROE weapons free
    end
    return {
        x = x, y = y, alt = altitude, alt_type = "BARO", speed = speed, speed_locked = true,
        type = "Turning Point", action = "Turning Point", ETA = 0, ETA_locked = false, name = name,
        formation_template = "",
        task = { id = "ComboTask", params = { tasks = tasks } },
    }
end

local function unitCallsign(side, i)
    if side == coalition.side.BLUE then
        local idx = (spawnSerial % #CALLSIGNS) + 1
        local flight = (math.floor(spawnSerial / #CALLSIGNS) % 9) + 1
        return { [1] = idx, [2] = flight, [3] = i, name = CALLSIGNS[idx] .. flight .. i }
    end
    return 100 + ((spawnSerial * 4 + i) % 899)
end

local function buildGroup(typeName, side, count, label, center, altitude, speed, heading, skill, armed)
    local groupName = string.format("F20A_DYN_%03d_%s", spawnSerial, label)
    local units = {}
    local latX, latY = math.cos(heading + math.pi / 2), math.sin(heading + math.pi / 2)
    local backX, backY = -math.cos(heading), -math.sin(heading)
    local def = TYPES[typeName] or { fuel = 3000, flare = 30, chaff = 30, gun = 100, pylons = {} }
    for i = 1, count do
        local lateral = (i - (count + 1) / 2) * 450
        local trail = (i - 1) * 150
        units[i] = {
            name = groupName .. "_U" .. i, type = typeName,
            x = center.x + latX * lateral + backX * trail, y = center.y + latY * lateral + backY * trail,
            alt = altitude, alt_type = "BARO", speed = speed, heading = heading, psi = -heading,
            skill = skill or "High", onboard_num = string.format("%03d", (spawnSerial * 4 + i) % 999),
            livery_id = "default",
            payload = { pylons = armed and def.pylons or {}, fuel = def.fuel, flare = def.flare, chaff = def.chaff, gun = def.gun },
            callsign = unitCallsign(side, i),
        }
    end
    local engage = side == coalition.side.RED
    local endX, endY = center.x + math.cos(heading) * 60000, center.y + math.sin(heading) * 60000
    return {
        name = groupName, task = engage and "CAP" or "Escort", tasks = {}, start_time = 0,
        hidden = false, visible = false, uncontrolled = false, taskSelected = true, communication = true,
        frequency = (side == coalition.side.BLUE) and 251 or 124, modulation = 0,
        x = center.x, y = center.y, units = units,
        route = { points = {
            [1] = makeWaypoint(center.x, center.y, altitude, speed, "Spawn", engage),
            [2] = makeWaypoint(endX, endY, altitude, speed, "Push", engage),
        } },
    }
end

local function followPlayer(group)
    -- blue wingmen: follow the player's group in fingertip-like trail
    local lead = Group.getByName("F20A_PLAYER_FLIGHT")
    if not lead or not group then return end
    local ok, leadId = pcall(function() return lead:getID() end)
    if not ok then return end
    pcall(function()
        group:getController():setTask({ id = "Follow", params = { groupId = leadId, pos = { x = -150, y = 0, z = 300 },
                                                                   lastWptIndexFlag = false } })
    end)
end

local function spawnAircraft(typeName, countryId, side, count, label, minRange, maxRange, skill)
    pruneGroups()
    if #spawned >= MAX_DYNAMIC_GROUPS then
        message("Dynamic group limit reached. Despawn groups before adding more.")
        return
    end
    local origin = playerPosition()
    local center = randomPoint(origin, minRange, maxRange)
    local altitude = math.random(5500, 8500)
    local speed = (side == coalition.side.BLUE) and 220 or 240
    local heading = math.atan2(origin.y - center.y, origin.x - center.x) % (2 * math.pi)   -- toward the player
    spawnSerial = spawnSerial + 1
    local ok, group = pcall(coalition.addGroup, countryId, Group.Category.AIRPLANE,
                            buildGroup(typeName, side, count, label, center, altitude, speed, heading, skill, true))
    if not ok or not group then
        env.warning("F20A spawn with weapons failed (" .. tostring(group) .. "), retrying guns only")
        ok, group = pcall(coalition.addGroup, countryId, Group.Category.AIRPLANE,
                          buildGroup(typeName, side, count, label, center, altitude, speed, heading, skill, false))
    end
    if not ok or not group then
        message("Spawn failed for " .. typeName .. ". Check that the aircraft type is installed.", 12)
        env.error("F20A dynamic spawn failed: " .. tostring(group))
        return
    end
    table.insert(spawned, { group = group, side = side, type = typeName })
    if side == coalition.side.BLUE then
        timer.scheduleFunction(function() followPlayer(group); return nil end, nil, timer.getTime() + 2)
    end
    local nm = math.sqrt((center.x - origin.x) ^ 2 + (center.y - origin.y) ^ 2) / 1852
    message(string.format("Spawned %s (%d), %.0f nm", label, count, nm), 8)
end

function F20A_spawnF20One() spawnAircraft(F20_TYPE, country.id.USA, coalition.side.BLUE, 1, "F-20A wingman", 2000, 3000, "High") end
local function spawnF20Pair() spawnAircraft(F20_TYPE, country.id.USA, coalition.side.BLUE, 2, "F-20A two-ship", 3000, 5000, "High") end
local function spawnMigPair() spawnAircraft("MiG-29S", country.id.RUSSIA, coalition.side.RED, 2, "MiG-29S pair", 45000, 60000, "High") end
local function spawnFlankerPair() spawnAircraft("Su-27", country.id.RUSSIA, coalition.side.RED, 2, "Su-27 pair", 55000, 70000, "High") end
local function spawnMigSingleClose() spawnAircraft("MiG-29S", country.id.RUSSIA, coalition.side.RED, 1, "MiG-29S (close, BFM)", 9000, 12000, "Good") end

local function despawnAll()
    local removed = 0
    for i = #spawned, 1, -1 do
        local group = spawned[i].group
        if groupAlive(group) then pcall(function() group:destroy() end); removed = removed + 1 end
        table.remove(spawned, i)
    end
    message("Removed " .. removed .. " AI groups.", 8)
end

local function toggleAutomaticRed()
    automaticRedSpawns = not automaticRedSpawns
    message("Automatic red waves " .. (automaticRedSpawns and "ENABLED (a new pair when fewer than 2 red groups remain)" or "DISABLED") .. ".", 8)
end

local function automaticSpawnTick()
    if automaticRedSpawns and countSide(coalition.side.RED) < 2 and #spawned < MAX_DYNAMIC_GROUPS then spawnMigPair() end
    return timer.getTime() + 60
end
timer.scheduleFunction(automaticSpawnTick, nil, timer.getTime() + 60)

-- Menu for every player (not per coalition), created after a short delay so the player slot exists. Logged to dcs.log.
local MENU_ITEMS = {
    { "Spawn F-20A wingman", F20A_spawnF20One },
    { "Spawn F-20A two-ship", spawnF20Pair },
    { "Spawn MiG-29S pair (BVR, ~30 nm)", spawnMigPair },
    { "Spawn Su-27 pair (BVR, ~35 nm)", spawnFlankerPair },
    { "Spawn single MiG-29S close (BFM, ~6 nm)", spawnMigSingleClose },
    { "Toggle automatic red waves", toggleAutomaticRed },
    { "Despawn all AI groups", despawnAll },
}
local function wrap(fn) return function() local ok, err = pcall(fn); if not ok then env.info("F20A spawn error: " .. tostring(err)); message("Spawn failed: " .. tostring(err), 10) end end end
local function buildMenu()
    local ok, err = pcall(function()
        local menu = missionCommands.addSubMenu("F-20A Dynamic Spawns")
        for _, it in ipairs(MENU_ITEMS) do missionCommands.addCommand(it[1], menu, wrap(it[2])) end
    end)
    env.info("F20A dynamic spawn menu: " .. (ok and "created" or ("FAILED " .. tostring(err))))
    if ok then message("Ready. Radio menu (\) > F10 Other > F-20A Dynamic Spawns. Red fighters are armed and will engage.", 15) end
    return nil
end
env.info("F20A dynamic spawn script loaded")
timer.scheduleFunction(buildMenu, nil, timer.getTime() + 2)
