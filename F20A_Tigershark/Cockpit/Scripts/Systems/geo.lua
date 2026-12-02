-- Shared geometry helpers for the cockpit devices: terrain access, own state, world <-> HUD projection.
-- DCS world frame: x north, y up, z east (metres). sensor_data.getHeading() increases counter-clockwise
-- (the APG-67 controller already used -getHeading()); GEO_HDG() returns the true heading clockwise from north.
-- HDG_CCW is the single switch for that convention (instruments.lua uses it too) - verify in game.
HDG_CCW = true
-- Terrain comes from DCS's cockpit 'terrain' module (GetHeight / GetSurfaceType / isVisible). When it is not
-- available (offline tests) a flat sea-level world is used, or TERRAIN_STUB if a test supplies one.
local terrain = nil
do
    local ok, t = pcall(function() return require("terrain") end)
    if ok and type(t) == "table" then terrain = t end
end

function GEO_HEIGHT(x, z)
    if TERRAIN_STUB then return TERRAIN_STUB.height(x, z) end
    if terrain and terrain.GetHeight then
        local ok, h = pcall(terrain.GetHeight, x, z)
        if ok and h then return h end
    end
    return 0
end
-- surface: "land", "sea" (open water), "lake", "road", "runway", "city" (DCS names vary, normalised here)
function GEO_SURFACE(x, z)
    if TERRAIN_STUB then return TERRAIN_STUB.surface(x, z) end
    if terrain and terrain.GetSurfaceType then
        local ok, s = pcall(terrain.GetSurfaceType, x, z)
        if ok and s then
            s = string.lower(tostring(s))
            if s:find("sea") or s:find("water") then return "sea" end
            if s:find("lake") or s:find("river") then return "lake" end
            if s:find("road") then return "road" end
            if s:find("runway") then return "runway" end
            return "land"
        end
    end
    return "land"
end
-- line of sight between two points (terrain only)
function GEO_VISIBLE(x1, y1, z1, x2, y2, z2)
    if TERRAIN_STUB and TERRAIN_STUB.visible then return TERRAIN_STUB.visible(x1, y1, z1, x2, y2, z2) end
    if terrain and terrain.isVisible then
        local ok, v = pcall(terrain.isVisible, x1, y1, z1, x2, y2, z2)
        if ok and v ~= nil then return v end
    end
    -- fallback: march along the ray against GEO_HEIGHT
    local n = 24
    for k = 1, n - 1 do
        local f = k / n
        local x, y, z = x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, z1 + (z2 - z1) * f
        if y < GEO_HEIGHT(x, z) then return false end
    end
    return true
end

local sensor = get_base_data and get_base_data() or {}
local function sens(fn, d) if not fn then return d end local ok, v = pcall(fn); return (ok and v) or d end
function GEO_HDG()
    local h = sens(sensor.getHeading, 0)
    if HDG_CCW then h = -h end
    return h % (2 * math.pi)
end
-- own state: position, velocity (world), attitude
function GEO_OWN()
    local o = { x = 0, y = sens(sensor.getBarometricAltitude, 0), z = 0, vx = 0, vy = 0, vz = 0 }
    if sensor.getSelfCoordinates then
        local ok, x, y, z = pcall(sensor.getSelfCoordinates)
        if ok and x then o.x, o.y, o.z = x, y, z end
    end
    o.hdg, o.pitch, o.roll = GEO_HDG(), sens(sensor.getPitch, 0), sens(sensor.getRoll, 0)
    o.tas = sens(sensor.getTrueAirSpeed, 0)
    local ok, a, b, c = pcall(function() return sensor.getSelfVelocity() end)
    if ok and a then o.vx, o.vy, o.vz = a, b, c
    else o.vx, o.vy, o.vz = o.tas * math.cos(o.hdg), 0, o.tas * math.sin(o.hdg) end
    o.gs = math.sqrt(o.vx * o.vx + o.vz * o.vz)
    o.trk = math.atan2(o.vz, o.vx)
    o.agl = o.y - GEO_HEIGHT(o.x, o.z)
    return o
end
-- world point -> body frame (fwd, right, up) and HUD milliradians (x right, y up, origin = boresight)
function GEO_TO_BODY(o, px, py, pz)
    local dN, dU, dE = px - o.x, py - o.y, pz - o.z
    local ch, sh = math.cos(o.hdg), math.sin(o.hdg)
    local fh = dN * ch + dE * sh                    -- horizontal forward
    local rt = -dN * sh + dE * ch                   -- horizontal right
    local cp, sp = math.cos(o.pitch), math.sin(o.pitch)
    local fwd = fh * cp + dU * sp
    local up = -fh * sp + dU * cp
    local cr, sr = math.cos(o.roll), math.sin(o.roll)
    return fwd, rt * cr - up * sr, up * cr + rt * sr
end
function GEO_TO_HUD(o, px, py, pz)
    local f, r, u = GEO_TO_BODY(o, px, py, pz)
    if f <= 1 then return nil end
    return math.atan(r / f) * 1000, math.atan(u / f) * 1000, f
end
-- HUD milliradians -> world direction (unit vector N, U, E)
function GEO_HUD_DIR(o, hx, hy)
    local r, u = math.tan(hx / 1000), math.tan(hy / 1000)
    local f = 1
    local cr, sr = math.cos(o.roll), math.sin(o.roll)
    local rl, ul = r * cr + u * sr, -r * sr + u * cr       -- undo roll
    local cp, sp = math.cos(o.pitch), math.sin(o.pitch)
    local fh = f * cp - ul * sp
    local dU = f * sp + ul * cp
    local ch, sh = math.cos(o.hdg), math.sin(o.hdg)
    local dN, dE = fh * ch - rl * sh, fh * sh + rl * ch
    local n = math.sqrt(dN * dN + dU * dU + dE * dE)
    return dN / n, dU / n, dE / n
end
-- ray -> terrain intersection (A/G ranging). Returns x, y, z, slant range or nil (no ground within max_r)
function GEO_RAYCAST(o, dN, dU, dE, max_r)
    if dU >= -0.001 then return nil end
    local step = math.max(50, o.agl / 40)
    local r, prev = 0, 0
    while r < (max_r or 30000) do
        r = r + step
        local x, y, z = o.x + dN * r, o.y + dU * r, o.z + dE * r
        if y <= GEO_HEIGHT(x, z) then
            local lo, hi = prev, r                     -- bisection refine
            for _ = 1, 12 do
                local m = (lo + hi) / 2
                local mx, my, mz = o.x + dN * m, o.y + dU * m, o.z + dE * m
                if my <= GEO_HEIGHT(mx, mz) then hi = m else lo = m end
            end
            return o.x + dN * hi, o.y + dU * hi, o.z + dE * hi, hi
        end
        prev = r
        step = step * 1.06
    end
    return nil
end
function GEO_WRAP(a) return (a + math.pi) % (2 * math.pi) - math.pi end
