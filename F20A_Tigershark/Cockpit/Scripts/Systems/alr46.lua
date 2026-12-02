-- AN/ALR-46(V) radar warning receiver (F-20A; ALR-46 attribution is from reference works, not the NTM).
-- Intercepts come from Scripts/F20A_RadarExport.lua (DCS decides who illuminates the aircraft; the true
-- emitter geometry is passed in). Everything the pilot sees is modelled here:
--   * band 2-18 GHz: VHF/UHF/L-band early-warning radars are not received
--   * four cavity-backed spiral antennas, boresights at +/-45 and +/-135 deg azimuth, 0 deg elevation;
--     gain -3 dB at 45 deg / -12 dB at 90 deg off boresight, rolls off with elevation; the fuselage shadows the lower
--     hemisphere -> real blind zones above (> ~60 deg) and below the aircraft
--   * direction finding by amplitude comparison between the two strongest adjacent antennas: bearing error
--     from receiver noise (grows as the signal weakens / elevation rises) plus a per-emitter airframe
--     multipath bias -> typically 10-20 deg errors, worse off the wing plane
--   * received power = emitter ERP - spreading loss + antenna gain vs. a fixed sensitivity
--   * up to 16 emitters, ~1 s identification delay for new emitters, threat library with "U" for unknown,
--     symbols age out 4 s after the last intercept
--   * display: symbol at the measured bearing, radius by lethality (inner ring = most lethal, NOT range),
--     highest-priority threat in a diamond, lock = steady plus LOCK lamp, missile guidance = flashing symbol
--     plus LAUNCH lamp, new threats flash for 3 s
-- Antenna pattern, sensitivity, DF noise and ERP figures are ESTIMATES typical of 1970s-80s spiral-antenna
-- RWRs (no ALR-46 specification data); see Docs/FM_AUDIT.md section 9.
dofile(LockOn_Options.script_path .. "devices.lua")
local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)

local DEG = math.pi / 180
local MAX_EMITTERS = 16
local ID_DELAY = 1.0             -- s from first intercept to displayed symbol
local AGE_OUT = 4.0              -- s after the last intercept
local SENSITIVITY = 38           -- dB (relative ERP/R^2 scale below)
local DF_NOISE_DB = 1.5          -- amplitude-measurement noise at high signal
local DF_BIAS_DB = 2.0           -- per-emitter airframe / multipath bias (1 sigma)
local ANT = { 45, -45, 135, -135 } -- antenna boresights, deg (+ = right)
local K_AZ = 3 / 45 ^ 2          -- cavity-backed spiral: -3 dB at 45 deg, -12 dB at 90 deg off boresight

-- symbol code -> { text, lethality 0..1, ERP dB }
SYMBOLS = {
    [1] = { "2", 0.70, 95 },  [2] = { "3", 0.70, 92 },  [3] = { "6", 0.85, 92 },  [4] = { "8", 0.80, 85 },
    [5] = { "10", 0.95, 98 }, [6] = { "11", 0.90, 95 }, [7] = { "15", 0.85, 88 }, [8] = { "19", 0.80, 85 },
    [9] = { "A", 0.60, 75 },  [10] = { "HK", 0.80, 92 }, [11] = { "PT", 0.95, 98 }, [12] = { "RO", 0.70, 85 },
    [13] = { "S", 0.20, 100 }, [14] = { "29", 0.75, 80 }, [15] = { "27", 0.80, 82 }, [16] = { "21", 0.55, 74 },
    [17] = { "23", 0.65, 78 }, [18] = { "25", 0.65, 84 }, [19] = { "31", 0.85, 86 }, [20] = { "F", 0.70, 80 },
    [21] = { "U", 0.50, 85 }, [22] = { "SH", 0.75, 98 }, [23] = { "M", 1.00, 70 },
}
N_SYMBOLS = 23

local FEED_BEGIN, FEED_OBJ, FEED_F0, FEED_END = 4700, 4701, 4702, 4740
for c = FEED_BEGIN, FEED_END do dev:listen_command(c) end
local FIELDS = { "azb", "elb", "r", "sig", "code", "id", "power" }
local feed = { building = {}, objs = {}, t = -1e9 }

local function p(n) return get_param_handle(n) end
local P = { lock = p("RWR_LOCK"), launch = p("RWR_LAUNCH"), n = p("RWR_N"), pwr = p("RWR_POWER"), slots = {} }
for i = 1, MAX_EMITTERS do
    local k = string.format("RWR_S%02d_", i)
    P.slots[i] = { x = p(k .. "X"), y = p(k .. "Y"), v = p(k .. "V"), code = p(k .. "CODE"), pri = p(k .. "PRI") }
end

local tracks = {}                -- [emitter id] = { first, last, code, sig, bias, brg, lethal, ... }
local clock = 0
local function gauss()           -- Box-Muller
    local u1, u2 = math.max(1e-9, math.random()), math.random()
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
local function wrap180(a) return (a + 180) % 360 - 180 end

-- antenna gain (dB) for an arrival at body azimuth az / elevation el (deg)
function ANT_GAIN(i, az, el)
    local off = math.abs(wrap180(az - ANT[i]))
    local g = -K_AZ * off * off
    if off > 90 then g = -K_AZ * 90 * 90 - (off - 90) * 0.25 end   -- back lobe
    g = g - 12 * (el / 50) ^ 2                               -- elevation roll-off
    if el < -35 then g = g - (math.min(el, -35) + 35) * -0.5 end   -- fuselage shadow, lower hemisphere
    return math.max(g, -40)
end

-- one intercept: returns measured bearing (deg) or nil if not received
function INTERCEPT(az, el, r, code, bias)
    local sym = SYMBOLS[code]
    if code == 0 or not sym then return nil end                  -- outside 2-18 GHz
    local rk = math.max(0.1, r / 1000)
    local base = sym[3] - 20 * math.log10(rk)
    local g = {}
    for i = 1, 4 do g[i] = base + ANT_GAIN(i, az, el) end
    -- strongest antenna and its stronger neighbour (adjacent = 90 deg apart)
    local best = 1
    for i = 2, 4 do if g[i] > g[best] then best = i end end
    if g[best] < SENSITIVITY then return nil end
    local nb, nbv = nil, -1e9
    for i = 1, 4 do
        if i ~= best and math.abs(wrap180(ANT[i] - ANT[best])) < 100 and g[i] > nbv then nb, nbv = i, g[i] end
    end
    -- amplitude ratio with noise (worse for weak signals) and the per-emitter bias
    local snr = g[best] - SENSITIVITY
    local sigma = DF_NOISE_DB * (1 + 6 / (1 + snr))
    local delta = (g[best] - nbv) + gauss() * sigma + (bias or 0)
    -- invert delta = g1 - g2 = K_AZ * ((t - c2)^2 - (t - c1)^2) for the bearing t between the two antennas
    local c1, c2 = ANT[best], ANT[best] + wrap180(ANT[nb] - ANT[best])
    local t = (c2 * c2 - c1 * c1 - delta / K_AZ) / (2 * (c2 - c1))
    t = math.max(math.min(c1, c2) - 45, math.min(math.max(c1, c2) + 45, t))
    return wrap180(t)
end

function SetCommand(command, value)
    if command == FEED_BEGIN then feed.building = {}
    elseif command == FEED_OBJ then feed.cur = {}; feed.building[#feed.building + 1] = feed.cur
    elseif command >= FEED_F0 and command < FEED_F0 + #FIELDS then
        if feed.cur then feed.cur[FIELDS[command - FEED_F0 + 1]] = value end
    elseif command == FEED_END then feed.objs = feed.building; feed.t = clock end
end

function post_initialize() P.pwr:set(1) end

function update()
    clock = clock + DT
    -- process the newest intercept frame
    if #feed.objs > 0 then
        for _, e in ipairs(feed.objs) do
            local id = math.floor(e.id or 0)
            local tr = tracks[id]
            if not tr then tr = { first = clock, bias = gauss() * DF_BIAS_DB }; tracks[id] = tr end
            local brg = INTERCEPT((e.azb or 0) / DEG, (e.elb or 0) / DEG, e.r or 1e5, math.floor(e.code or 21), tr.bias)
            if brg then
                tr.last = clock; tr.brg = brg; tr.code = math.floor(e.code or 21); tr.sig = math.floor(e.sig or 0)
                tr.lethal = SYMBOLS[tr.code][2] + 0.25 * tr.sig
            end
        end
        feed.objs = {}
    end
    -- age out, select up to 16 displayed emitters by lethality
    local list = {}
    for id, tr in pairs(tracks) do
        if not tr.last or clock - tr.last > AGE_OUT then
            if clock - (tr.last or tr.first) > AGE_OUT then tracks[id] = nil end
        elseif clock - tr.first >= ID_DELAY then
            list[#list + 1] = tr
        end
    end
    table.sort(list, function(a, b) return a.lethal > b.lethal end)
    local lock, launch = 0, 0
    local blink = (math.floor(clock * 4) % 2 == 0)
    for i = 1, MAX_EMITTERS do
        local s, tr = P.slots[i], list[i]
        if tr then
            -- radius: lethality rings (inner = most lethal); 0.25..0.85 of the scope radius
            local rad = 0.85 - 0.6 * math.min(1, tr.lethal / 1.25)
            local a = tr.brg * DEG
            s.x:set(rad * math.sin(a)); s.y:set(rad * math.cos(a)); s.code:set(tr.code)
            local flashing = (tr.sig == 2) or (clock - tr.first < ID_DELAY + 3)
            s.v:set((not flashing or blink) and 1 or 0)
            s.pri:set(i == 1 and 1 or 0)
            if tr.sig >= 1 then lock = 1 end
            if tr.sig == 2 then launch = 1 end
        else
            s.v:set(0); s.pri:set(0)
        end
    end
    P.lock:set(lock); P.launch:set((launch == 1 and blink) and 1 or 0); P.n:set(math.min(#list, MAX_EMITTERS))
end

need_to_be_closed = false
