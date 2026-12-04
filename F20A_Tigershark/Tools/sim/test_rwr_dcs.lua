-- Offline test: AN/ALR-46 fed by DCS's built-in RWR (avSimpleRWR, Systems/rwr_src.lua) when the Export feed is absent,
-- and switching back to the Export feed when it starts.  run from the module root:  lua5.1 Tools/sim/test_rwr_dcs.lua
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
dofile("Cockpit/Scripts/Systems/alr46.lua")
local DEG = math.pi / 180
local function P(n) return get_param_handle(n):get() end
local function S(n, v) get_param_handle(n):set(v) end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
math.randomseed(7)
-- DCS contact: slot, type name, azimuth deg (+ left), power 0..1, signal 1 search / 2 lock / 3 launch, source id
local function dcs(slot, name, az, pw, sig, id, gt)
    local k = string.format("RWR_CONTACT_%02d_", slot)
    S(k .. "AZIMUTH", az * DEG); S(k .. "ELEVATION", 0); S(k .. "POWER", pw); S(k .. "UNIT_TYPE", name)
    S(k .. "GENERAL_TYPE", gt or 2); S(k .. "SIGNAL", sig); S(k .. "TIME", 0.2); S(k .. "SOURCE", id)
end
local function clear(slot) S(string.format("RWR_CONTACT_%02d_", slot) .. "POWER", 0) end
local function run(sec, feed) for _ = 1, math.floor(sec / 0.05) do if feed then feed() end; update() end end
local function shown(code)
    for i = 1, 16 do local k = string.format("RWR_S%02d_", i)
        if P(k .. "CODE") == code and (P(k .. "V") == 1 or P(k .. "PRI") == 1 or P(k .. "CIRC") == 1) then return i end end
end
local function bearing(code)
    local i = shown(code); if not i then return nil end
    local k = string.format("RWR_S%02d_", i)
    return math.deg(math.atan2(P(k .. "X"), P(k .. "Y")))      -- display: x right, y up = nose
end

run(10)                                                       -- power-up self test
check("no contacts, no Export feed: nothing displayed", (P("RWR_N") or 0) == 0)

dcs(1, "SNR_75V", 40, 0.6, 1, 101)                             -- SA-2 Fan Song 40 deg LEFT, searching
dcs(2, "Kub 1S91", -100, 0.8, 2, 102)                          -- SA-6 100 deg RIGHT, locked
run(2)
check("DCS built-in RWR is the source (RWR_SOURCE 2)", P("RWR_SOURCE") == 2)
check("SA-2 shown from the DCS contact", shown(1) ~= nil)
check("SA-6 shown from the DCS contact", shown(4) ~= nil)
local b2, b6 = bearing(1), bearing(4)
check(string.format("SA-2 on the left (%.0f deg)", b2 or 999), b2 and b2 < -10 and b2 > -80)
check(string.format("SA-6 on the right, aft of the wing (%.0f deg)", b6 or 999), b6 and b6 > 60 and b6 < 150)
check("SA-6 lock lights LOCK", P("RWR_LOCK") == 1)
check("unknown aircraft radar -> fighter code", RWR_CODE_OF("SomeNewJet", 1) == 19)
check("Su-27 -> modern fighter code", RWR_CODE_OF("Su-27", 1) == 19)

dcs(2, "Kub 1S91", -100, 0.8, 3, 102)                          -- launch
run(1)
check("DCS launch signal -> SA-6 circle (ACTIVITY)", P("RWR_ACTIVITY") == 1)

clear(1); clear(2)
run(6)
check("contacts age out after DCS drops them", (P("RWR_N") or 0) == 0)

-- Export feed starts: it takes over from the DCS contacts
dcs(1, "SNR_75V", 40, 0.6, 1, 101)
local function feed()
    SetCommand(4700, 1); SetCommand(4701, 1)
    local f = { -30 * DEG, 0, 30000, 1, 8, 555, 0 }            -- SA-11 30 deg right (feed az: + right)
    for i, v in ipairs(f) do SetCommand(4702 + i - 1, v) end
    SetCommand(4740, 1)
end
run(2, feed)
check("Export feed running: it is the source (RWR_SOURCE 1)", P("RWR_SOURCE") == 1)
check("feed SA-11 shown", shown(8) ~= nil)
check("DCS-only SA-2 not used while the feed runs", shown(1) == nil)

print(fails .. " failure(s)")
