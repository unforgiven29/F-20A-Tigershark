-- Offline tests of the AN/ALR-46 model (Cockpit/Scripts/Systems/alr46.lua).
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
dofile("Cockpit/Scripts/Systems/alr46.lua")
local DEG = math.pi / 180
local function P(n) return get_param_handle(n):get() end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
math.randomseed(5)
-- emitters: { az deg, el deg, range m, signal 0/1/2, code, id }
local function frame(list)
    SetCommand(4700, #list)
    for k, e in ipairs(list) do
        SetCommand(4701, k)
        local f = { e[1] * DEG, e[2] * DEG, e[3], e[4], e[5], e[6], 0 }
        for i, v in ipairs(f) do SetCommand(4702 + i - 1, v) end
    end
    SetCommand(4740, #list)
end
local function run(list, sec) for _ = 1, math.floor(sec / 0.05) do frame(list); update() end end
local function shown_codes()
    local t = {}
    for i = 1, 16 do local k = string.format("RWR_S%02d_", i); if P(k .. "V") == 1 or P(k .. "PRI") == 1 then t[#t + 1] = P(k .. "CODE") end end
    return t
end
local function has(code) for _, c in ipairs(shown_codes()) do if c == code then return true end end return false end

run({ { 30, 0, 30000, 0, 1, 1 } }, 0.5)
check("identification delay: new SA-2 not shown before ~1 s", not has(1))
run({ { 30, 0, 30000, 0, 1, 1 } }, 4.5)
check("SA-2 Fan Song shown after processing", has(1))
-- VHF early warning (code 0) never shown
run({ { 30, 0, 30000, 0, 1, 1 }, { -60, 0, 50000, 0, 0, 2 } }, 5)
check("1L13 / 55G6 (outside 2-18 GHz) not received", #shown_codes() == 1)
-- blind zone: emitter directly above (el 80 deg) at moderate range
run({ { 10, 80, 15000, 0, 14, 3 } }, 6)
check("MiG-29 radar from directly above (80 deg el) is in the blind zone", not has(14))
-- below the aircraft: fuselage shadow
run({ { 10, -70, 25000, 0, 14, 4 } }, 6)
check("MiG-29 radar from steeply below (-70 deg) shadowed by the fuselage", not has(14))
-- same MiG-29 in the wing plane is received
run({ { 10, 0, 25000, 0, 14, 5 } }, 6)
check("MiG-29 radar in the wing plane is received", has(14))
-- bearing accuracy statistics: many emitters at random bearings in the wing plane
local errs, n = 0, 0
for k = 1, 400 do
    local az = math.random() * 360 - 180
    local b = INTERCEPT(az, math.random() * 30 - 15, 40000, 14, 0)
    if b then local e = (b - az + 180) % 360 - 180; errs = errs + e * e; n = n + 1 end
end
local rms = math.sqrt(errs / n)
print(string.format("     DF error RMS %.1f deg over %d intercepts (bias excluded)", rms, n))
check("direction-finding error is realistic (5..20 deg RMS)", rms > 5 and rms < 20)
local errs2, n2 = 0, 0
for k = 1, 400 do
    local az = math.random() * 360 - 180
    local b = INTERCEPT(az, 45, 40000, 14, 0)
    if b then local e = (b - az + 180) % 360 - 180; errs2 = errs2 + e * e; n2 = n2 + 1 end
end
print(string.format("     DF error RMS at 45 deg elevation %.1f deg", math.sqrt(errs2 / math.max(1, n2))))
check("DF error grows with elevation", n2 == 0 or math.sqrt(errs2 / n2) > rms)
-- lock and launch
run({ { 20, 0, 20000, 1, 6, 10 } }, 5)
check("SA-11 lock lights LOCK", P("RWR_LOCK") == 1)
local lit = 0
for _ = 1, 40 do frame({ { 20, 0, 20000, 2, 6, 10 } }); update(); lit = lit + P("RWR_LAUNCH") end
check("missile guidance: LAUNCH flashes", lit > 5 and lit < 40)
-- lethality placement: SA-11 inside a search radar
run({ { 20, 0, 20000, 1, 6, 10 }, { -100, 0, 60000, 0, 13, 11 } }, 6)
local r_sam, r_srch
for i = 1, 16 do
    local k = string.format("RWR_S%02d_", i)
    local rr = math.sqrt(P(k .. "X") ^ 2 + P(k .. "Y") ^ 2)
    if P(k .. "CODE") == 6 then r_sam = rr elseif P(k .. "CODE") == 13 then r_srch = rr end
end
check("lethal tracking SAM sits inside the search radar (radius = lethality)", r_sam and r_srch and r_sam < r_srch)
check("highest-priority threat (SA-11) in the diamond", P("RWR_S01_PRI") == 1 and P("RWR_S01_CODE") == 6)
-- 16-emitter limit
local many = {}
for k = 1, 22 do many[k] = { k * 15 - 180, 0, 30000, 0, 13, 100 + k } end
run(many, 6)
check("display limited to 16 emitters", P("RWR_N") == 16)
-- age out
run({}, 5)
check("symbols age out after the emitter stops", P("RWR_N") == 0)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
