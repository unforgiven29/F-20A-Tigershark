-- F-20A AN/APG-67 world-data feed (DCS Export environment).
-- Cockpit Lua devices cannot read world objects; the Export environment can. This script reads the airborne
-- objects around the player's F-20A, computes the radar geometry (range, angles, closure, target doppler,
-- aspect, RCS, terrain masking, ground background) and sends it to the radar device
-- (Cockpit/Scripts/RADAR/apg67_ctl.lua, an avLuaDevice) with GetDevice(id):SetCommand().
-- The radar then does all scanning, detection, tracking and display itself.
--
-- INSTALL: copy this file to  Saved Games\DCS\Scripts\F20A_RadarExport.lua  and add this line to the end of
--          Saved Games\DCS\Scripts\Export.lua  (create the file if it does not exist):
--              dofile(lfs.writedir() .. [[Scripts\F20A_RadarExport.lua]])
-- Multiplayer servers can disable world-object export; the radar then falls back to avSimpleRadar contacts.
-- Previous Export.lua callbacks are preserved (chained).
if F20A_RADAR_EXPORT_LOADED then return end     -- loaded once even if Export.lua references it twice
F20A_RADAR_EXPORT_LOADED = true
local F20 = {}
F20.RADAR_DEV = 4                -- devices.RADAR_CTL (Cockpit/Scripts/devices.lua)
F20.CMD_BEGIN, F20.CMD_OBJ, F20.CMD_F0, F20.CMD_END = 4600, 4601, 4602, 4640
F20.RATE = 0.1                   -- s between frames
F20.MAX_RANGE = 160000           -- m (gimbal/instrumented ~80 nm + margin)
F20.MAX_OBJ = 32
F20.prev = {}
F20.t_last = -1

-- Frontal RCS estimates (m^2) by DCS type name pattern. Open-source / textbook order-of-magnitude values;
-- ESTIMATES used only to scale the radar-equation detection range ((rcs/5)^(1/4)).
F20.RCS = {
    { "B%-52", 100 }, { "B%-1", 10 }, { "Tu%-95", 100 }, { "Tu%-142", 100 }, { "Tu%-160", 15 }, { "Tu%-22", 40 },
    { "KC", 80 }, { "IL%-7", 80 }, { "C%-130", 80 }, { "C%-17", 100 }, { "An%-", 40 }, { "E%-3", 100 }, { "A%-50", 100 },
    { "E%-2", 40 }, { "S%-3", 20 }, { "Yak%-40", 20 }, { "Su%-2[47]", 15 }, { "Su%-3[034]", 15 }, { "F%-15", 10 },
    { "F%-14", 12 }, { "F%-4", 8 }, { "MiG%-25", 20 }, { "MiG%-31", 20 }, { "MiG%-23", 6 }, { "MiG%-27", 6 },
    { "MiG%-29", 5 }, { "A%-10", 15 }, { "Su%-25", 10 }, { "Tornado", 8 }, { "F%-16", 1.2 }, { "FA%-18", 3 },
    { "F/A%-18", 3 }, { "Mirage%-2000", 2 }, { "M%-2000", 2 }, { "Mirage", 3 }, { "JF%-17", 3 }, { "J%-11", 15 },
    { "MiG%-21", 3 }, { "MiG%-19", 3 }, { "MiG%-15", 2 }, { "F%-5", 2 }, { "F%-86", 2 }, { "F20A", 2 }, { "L%-39", 2 },
    { "C%-101", 2 }, { "MB%-339", 2 }, { "AJS%-37", 6 }, { "AV8", 4 }, { "F%-117", 0.01 }, { "B%-2", 0.1 },
    { "MQ%-9", 1 }, { "MQ%-1", 0.5 }, { "RQ", 0.5 }, { "Mi%-", 10 }, { "Ka%-", 10 }, { "AH%-", 6 }, { "UH%-", 8 },
    { "CH%-", 20 }, { "SA342", 3 }, { "OH%-58", 3 },
}
local function rcs_of(name)
    if name then for _, e in ipairs(F20.RCS) do if string.find(name, e[1]) then return e[2] end end end
    return 5
end

local function diag(msg)
    local t = LoGetModelTime and LoGetModelTime() or 0
    if t - (F20.diag_t or -1e9) < 10 then return end
    F20.diag_t = t
    if log and log.write then log.write("F20A.FEED", log.INFO, msg) end
end
local function feed()
    local me = LoGetSelfData and LoGetSelfData()
    if not me then diag("no LoGetSelfData (not in a cockpit?)"); return end
    if me.Name ~= "F20A" then diag("own aircraft is '" .. tostring(me.Name) .. "', not F20A: feed idle"); return end
    local dev = GetDevice and GetDevice(F20.RADAR_DEV)
    local objs = LoGetWorldObjects and LoGetWorldObjects()
    if not dev or not objs then
        diag("GetDevice=" .. tostring(GetDevice ~= nil) .. " dev=" .. tostring(dev) .. " LoGetWorldObjects=" .. tostring(objs ~= nil) ..
             " (nil world objects = export of world objects disabled)")
        return
    end
    do  -- every 10 s: each airborne object and whether it passes the filters below
        local t0 = LoGetModelTime and LoGetModelTime() or 0
        if t0 - (F20.diag_t or -1e9) >= 10 then
            local parts, MP = {}, me.Position or {}
            for id, o in pairs(objs) do
                if o.Type and o.Type.level1 == 1 then
                    local r = -1
                    if o.Position and MP.x then
                        r = math.sqrt((o.Position.x - MP.x) ^ 2 + (o.Position.y - MP.y) ^ 2 + (o.Position.z - MP.z) ^ 2)
                    end
                    parts[#parts + 1] = string.format("[id=%s %s unit=%s own=%s pos=%s r=%.0f]", tostring(id), tostring(o.Name),
                        tostring(o.UnitName), tostring(o.UnitName == me.UnitName), tostring(o.Position ~= nil), r)
                end
            end
            diag("me unit=" .. tostring(me.UnitName) .. " pos=" .. tostring(me.Position ~= nil) .. " airborne: " .. table.concat(parts, " "))
        end
    end
    local t = LoGetModelTime()
    local dt = t - F20.t_last
    if dt < F20.RATE then return end
    F20.t_last = t
    local P = me.Position                                  -- world: x north, y up, z east
    local psi, th, ph = me.Heading or 0, me.Pitch or 0, me.Bank or 0
    local cps, sps, cth, sth, cph, sph = math.cos(psi), math.sin(psi), math.cos(th), math.sin(th), math.cos(ph), math.sin(ph)
    local own_v = LoGetVectorVelocity and LoGetVectorVelocity() or { x = 0, y = 0, z = 0 }
    local list = {}
    for id, o in pairs(objs) do
        if o.Type and o.Type.level1 == 1 and o.Position and o.UnitName ~= me.UnitName then
            local dx, dy, dz = o.Position.x - P.x, o.Position.y - P.y, o.Position.z - P.z
            local r = math.sqrt(dx * dx + dy * dy + dz * dz)
            if r > 50 and r < F20.MAX_RANGE then list[#list + 1] = { id = id, o = o, dx = dx, dy = dy, dz = dz, r = r } end
        end
    end
    table.sort(list, function(a, b) return a.r < b.r end)
    local n = math.min(#list, F20.MAX_OBJ)
    F20.last_n = n
    dev:SetCommand(F20.CMD_BEGIN, n)
    local seen = {}
    for k = 1, n do
        local e = list[k]
        local o = e.o
        -- level (heading) frame: forward, right, up
        local xl = e.dx * cps + e.dz * sps
        local zl = -e.dx * sps + e.dz * cps
        local yl = e.dy
        -- roll-stabilised antenna frame (pitch only): angles used by the search scan
        local xp = xl * cth + yl * sth
        local yp = -xl * sth + yl * cth
        local az = math.atan2(zl, xp)
        local el = math.atan2(yp, math.sqrt(xp * xp + zl * zl))
        -- body frame (pitch and bank): angles for the HUD target box
        local yb = yp * cph + zl * sph                           -- Bank > 0 = right wing down
        local zb = -yp * sph + zl * cph
        local azb = math.atan2(zb, xp)
        local elb = math.atan2(yb, math.sqrt(xp * xp + zb * zb))
        -- target velocity from successive positions
        local pr = F20.prev[e.id]
        local vx, vy, vz = 0, 0, 0
        if pr and t - pr.t > 0 then
            vx, vy, vz = (o.Position.x - pr.x) / (t - pr.t), (o.Position.y - pr.y) / (t - pr.t), (o.Position.z - pr.z) / (t - pr.t)
        end
        seen[e.id] = { x = o.Position.x, y = o.Position.y, z = o.Position.z, t = t }
        local ux, uy, uz = e.dx / e.r, e.dy / e.r, e.dz / e.r     -- LOS unit, own -> target
        local closure = -((vx - own_v.x) * ux + (vy - own_v.y) * uy + (vz - own_v.z) * uz)
        local radial = -(vx * ux + vy * uy + vz * uz)            -- target doppler vs ground, + toward own ship
        local spd = math.sqrt(vx * vx + vy * vy + vz * vz)
        local thdg = math.atan2(vz, vx)                          -- target track, clockwise from north
        local hrel = thdg - psi                                  -- relative to own heading
        local aspect = 0
        if spd > 1 then aspect = math.acos(math.max(-1, math.min(1, -(vx * ux + vy * uy + vz * uz) / spd))) end   -- 0 = hot
        -- terrain masking along the line of sight; ground background when the LOS beyond the target meets terrain
        local masked, ground = 0, 0
        if LoGetAltitude then
            for s = 1, 12 do
                local f = s / 13
                local px, py, pz = P.x + e.dx * f, P.y + e.dy * f, P.z + e.dz * f
                if LoGetAltitude(px, pz) > py then masked = 1; break end
            end
            if uy < 0 then
                local d_ground = (o.Position.y - LoGetAltitude(o.Position.x, o.Position.z)) / -uy
                if d_ground < 120000 then ground = 1 end
            end
        else
            ground = (uy < 0) and 1 or 0
        end
        local coal = (o.CoalitionID and me.CoalitionID and o.CoalitionID == me.CoalitionID) and 1 or 0
        local flags = masked + 2 * coal + 4 * ground
        dev:SetCommand(F20.CMD_OBJ, k)
        local f = { e.r, az, el, closure, radial, hrel, spd, o.Position.y, rcs_of(o.Name), flags, e.id % 1000000, azb, elb, aspect }
        for i, v in ipairs(f) do dev:SetCommand(F20.CMD_F0 + i - 1, v) end
    end
    dev:SetCommand(F20.CMD_END, n)
    F20.prev = seen
end

-- ================================================================ AN/ALR-46 RWR intercept feed
-- DCS's sensor model decides which emitters are illuminating the aircraft (LoGetTWSInfo). The RWR device
-- (Cockpit/Scripts/Systems/alr46.lua) gets the TRUE emitter geometry and does its own antenna, band,
-- direction-finding and identification modelling - DCS's own bearing is not used.
F20.RWR_DEV = 7                  -- devices.RWR
F20.RWR_BEGIN, F20.RWR_OBJ, F20.RWR_F0, F20.RWR_END = 4700, 4701, 4702, 4740
-- threat library: DCS type-name pattern -> symbol code (see alr46.lua SYMBOLS). Code 0 = outside 2-18 GHz.
F20.THREATS = {
    { "1L13", 0 }, { "55G6", 0 }, { "P%-19", 0 }, { "p%-19", 0 }, { "FPS%-117", 0 },                     -- VHF/UHF/L-band EW
    { "SNR_75", 1 }, { "S%-75", 1 }, { "RD_75", 1 }, { "snr s%-125", 2 }, { "S%-125", 2 }, { "S%-200", 3 }, { "RPC_5N62", 3 },
    { "Kub 1S91", 4 }, { "Kub", 4 }, { "HQ%-7_STR", 5 }, { "HQ%-7", 17 }, { "Osa", 6 },
    { "S%-300PS 40B6M tr", 7 }, { "S%-300PS 30N6", 7 }, { "S%-300PS 40B6MD", 17 }, { "S%-300PS 64H6E", 17 },
    { "SA%-11 Buk SR", 17 }, { "Buk", 8 }, { "Tor", 9 }, { "Tunguska", 10 }, { "ZSU%-23", 11 }, { "SON_9", 12 },
    { "Gepard", 13 }, { "Hawk cwar", 17 }, { "Hawk sr", 17 }, { "Hawk tr", 14 }, { "Patriot str", 15 }, { "Pantsir", 15 },
    { "Roland Radar", 17 }, { "Roland ADS", 16 }, { "Dog Ear", 17 }, { "NASAMS_Radar", 17 }, { "rapier", 17 },
    { "E%-3", 18 }, { "A%-50", 18 }, { "KJ%-2000", 18 },
    { "MiG%-29", 19 }, { "Su%-27", 19 }, { "Su%-30", 19 }, { "Su%-33", 19 }, { "J%-11", 19 }, { "Su%-34", 19 },
    { "MiG%-31", 19 }, { "F%-14", 19 }, { "F%-15", 19 }, { "F%-16", 19 }, { "F/A%-18", 19 }, { "FA%-18", 19 },
    { "JF%-17", 19 }, { "M%-2000", 19 }, { "Mirage%-F1", 20 }, { "AJS%-37", 20 }, { "F%-4", 20 }, { "MiG%-19", 20 },
    { "MiG%-21", 20 }, { "MiG%-23", 20 }, { "MiG%-25", 20 }, { "F%-5", 20 }, { "Tornado", 20 }, { "F20A", 20 },
    { "REZKY", 25 }, { "PIOTR", 25 }, { "ALBATROS", 25 }, { "NEUSTRASH", 25 }, { "KUZNECOW", 25 },
    { "MOSCOW", 26 }, { "MOLNIYA", 26 }, { "VINSON", 27 }, { "Stennis", 27 }, { "CVN", 27 }, { "LHA", 27 },
    { "Forrestal", 27 }, { "PERRY", 28 }, { "TICONDEROG", 15 }, { "USS_Arleigh", 15 },
}
local function threat_code(name)
    if name then for _, e in ipairs(F20.THREATS) do if string.find(name, e[1]) then return e[2] end end end
    return 23                    -- unknown (mid band)
end
local function rwr_feed(me, t)
    local dev = GetDevice and GetDevice(F20.RWR_DEV)
    local tws = LoGetTWSInfo and LoGetTWSInfo()
    if t - (F20.rwr_diag_t or -1e9) >= 10 then
        F20.rwr_diag_t = t
        if log and log.write then log.write("F20A.FEED", log.INFO, string.format("RWR: dev=%s LoGetTWSInfo=%s emitters=%s",
            tostring(dev ~= nil), tostring(tws ~= nil), tostring(tws and tws.Emitters and #tws.Emitters))) end
    end
    if not dev or not tws or not tws.Emitters then return end
    local P = me.Position
    local psi, th, ph = me.Heading or 0, me.Pitch or 0, me.Bank or 0
    local cps, sps, cth, sth, cph, sph = math.cos(psi), math.sin(psi), math.cos(th), math.sin(th), math.cos(ph), math.sin(ph)
    dev:SetCommand(F20.RWR_BEGIN, #tws.Emitters)
    local k = 0
    for _, e in ipairs(tws.Emitters) do
        local o = LoGetObjectById and LoGetObjectById(e.ID)
        if o and o.Position then
            local dx, dy, dz = o.Position.x - P.x, o.Position.y - P.y, o.Position.z - P.z
            local r = math.sqrt(dx * dx + dy * dy + dz * dz)
            local xl, zl, yl = dx * cps + dz * sps, -dx * sps + dz * cps, dy
            local xp, yp = xl * cth + yl * sth, -xl * sth + yl * cth
            local yb, zb = yp * cph + zl * sph, -yp * sph + zl * cph
            local azb = math.atan2(zb, xp)
            local elb = math.atan2(yb, math.sqrt(xp * xp + zb * zb))
            local sig = 0
            local st = tostring(e.SignalType or "")
            if st == "lock" then sig = 1 elseif st:find("missile") then sig = 2 end
            local code = threat_code(o.Name)
            if o.Type and o.Type.level1 == 4 then code = 21 end   -- active missile seeker
            k = k + 1
            dev:SetCommand(F20.RWR_OBJ, k)
            local f = { azb, elb, r, sig, code, e.ID % 1000000, e.Power or 0 }
            for i, v in ipairs(f) do dev:SetCommand(F20.RWR_F0 + i - 1, v) end
        end
    end
    dev:SetCommand(F20.RWR_END, k)
end

-- ================================================================ A/G radar ground / sea object feed
-- Ground vehicles (level1 2) and ships (level1 3) within 80 nm for the APG-67 A/G modes (Cockpit/Scripts/RADAR/
-- apg67_ag.lua): map discretes, GMTI / SEA2 movers (velocity from successive positions), MTT.
F20.AG_DEV = 8                   -- devices.RADAR_AG
F20.MAV_DEV = 10                 -- devices.MAV (AGM-65 seeker: same ground / sea objects)
F20.AG_BEGIN, F20.AG_OBJ, F20.AG_F0, F20.AG_END = 4650, 4651, 4652, 4669
F20.AG_MAX = 48
F20.ag_prev = {}
local function ag_feed_to(dev_id, me, t)
    local dev = GetDevice and GetDevice(dev_id)
    local objs = LoGetWorldObjects and LoGetWorldObjects()
    if not dev or not objs then return end
    local P = me.Position
    local list = {}
    for id, o in pairs(objs) do
        local l1 = o.Type and o.Type.level1
        if (l1 == 2 or l1 == 3) and o.Position then
            local dx, dz = o.Position.x - P.x, o.Position.z - P.z
            local d2 = dx * dx + dz * dz
            if d2 < 150000 * 150000 then list[#list + 1] = { id = id, o = o, d2 = d2, kind = l1 } end
        end
    end
    table.sort(list, function(a, b) return a.d2 < b.d2 end)
    local seen = {}
    local n = math.min(#list, F20.AG_MAX)
    dev:SetCommand(F20.AG_BEGIN, n)
    for k = 1, n do
        local e = list[k]
        local pos = e.o.Position
        local pr = F20.ag_prev[e.id]
        local vx, vz = 0, 0
        if pr and t > pr.t then vx, vz = (pos.x - pr.x) / (t - pr.t), (pos.z - pr.z) / (t - pr.t) end
        if pr and pr.vx then vx, vz = pr.vx + (vx - pr.vx) * 0.3, pr.vz + (vz - pr.vz) * 0.3 end
        seen[e.id] = { x = pos.x, z = pos.z, t = t, vx = vx, vz = vz }
        local rcs = e.kind == 3 and 2000 or 15
        dev:SetCommand(F20.AG_OBJ, k)
        local f = { pos.x, pos.y, pos.z, vx, vz, e.id, e.kind, rcs }
        for i, v in ipairs(f) do dev:SetCommand(F20.AG_F0 + i - 1, v) end
    end
    dev:SetCommand(F20.AG_END, n)
    return seen
end
local function ag_feed(me, t)
    local seen = ag_feed_to(F20.AG_DEV, me, t)
    pcall(ag_feed_to, F20.MAV_DEV, me, t)
    if seen then F20.ag_prev = seen end
end

-- chain into Export.lua callbacks
local prev_after = LuaExportAfterNextFrame
LuaExportAfterNextFrame = function()
    if prev_after then prev_after() end
    local ok, err = pcall(feed)
    local ok2, err2 = pcall(function()
        local me = LoGetSelfData and LoGetSelfData()
        if not me or me.Name ~= "F20A" then return end
        local t = LoGetModelTime()
        if t - (F20.rwr_t or -1) < F20.RATE then return end
        F20.rwr_t = t
        rwr_feed(me, t)
        if t - (F20.ag_t or -1) >= 0.5 then F20.ag_t = t; ag_feed(me, t) end
    end)
    if not ok and log and log.write then log.write("F20A_RADAR", log.ERROR, tostring(err)) end
    if not ok2 and log and log.write and (F20.err2_n or 0) < 5 then
        F20.err2_n = (F20.err2_n or 0) + 1; log.write("F20A_RADAR", log.ERROR, "RWR/AG feed: " .. tostring(err2))
    end
end
