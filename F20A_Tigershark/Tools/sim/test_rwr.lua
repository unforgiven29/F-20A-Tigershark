-- Offline tests of the AN/ALR-46 model (Cockpit/Scripts/Systems/alr46.lua), behaviour per the Heatblur docs.
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
dofile("Cockpit/Scripts/Systems/alr46.lua")
local DEG = math.pi / 180
local function P(n) return get_param_handle(n):get() end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
math.randomseed(5)
-- emitters: { az deg, el deg, range m, signal 0 scan / 1 lock / 2 guidance, code, id }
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
local function shown(code)
    for i = 1, 16 do local k = string.format("RWR_S%02d_", i)
        if P(k .. "CODE") == code and (P(k .. "V") == 1 or P(k .. "PRI") == 1 or P(k .. "CIRC") == 1) then return i end end
end
local function n_events(name) local n = 0; for _, e in ipairs(AUDIO_EVENTS) do if e.name == name then n = n + 1 end end; return n end

run({}, 1)
check("9 s power-up self test: no threats displayed yet", P("RWR_TEST") ~= nil and P("RWR_N") == 0)
run({}, 9)
check("strobes on after the self test (no excess noise in any band)", P("RWR_STROBE_LO") == 1 and P("RWR_STROBE_HI") == 1)
local SA2, SA11, S, MIG29, UNK, EW = 1, 8, 17, 19, 23, 0
run({ { 30, 0, 30000, 0, SA2, 1 } }, 0.5)
check("identification delay: SA-2 not shown before ~1 s", not shown(SA2))
run({ { 30, 0, 30000, 0, SA2, 1 } }, 4.5)
check("SA-2 '2' shown after processing", shown(SA2) ~= nil)
check("new-guy audio played for the new emitter", n_events("newguy") >= 1)
run({ { 30, 0, 30000, 0, SA2, 1 }, { -60, 0, 50000, 0, EW, 2 } }, 5)
check("VHF/UHF early warning (outside 2-18 GHz) not received", P("RWR_N") == 1)
-- search radars only in SEARCH mode
run({ { 30, 0, 30000, 0, SA2, 1 }, { -100, 0, 60000, 0, S, 3 } }, 5)
check("search radar (S) hidden by default", not shown(S))
SetCommand(RWR_CMD.SEARCH, 1); run({ { 30, 0, 30000, 0, SA2, 1 }, { -100, 0, 60000, 0, S, 3 } }, 1)
check("SEARCH mode shows S", shown(S) ~= nil)
SetCommand(RWR_CMD.SEARCH, 1)
-- unknown: button flashes, U only after UNKNOWN pressed
local lit = 0
for _ = 1, 40 do frame({ { 30, 0, 30000, 0, SA2, 1 }, { 120, 0, 30000, 0, UNK, 4 } }); update(); lit = lit + P("RWR_UNKNOWN_LT") end
check("unknown emitter: UNKNOWN light flashes, U not displayed", lit > 5 and lit < 40 and not shown(UNK))
SetCommand(RWR_CMD.UNKNOWN, 1); run({ { 30, 0, 30000, 0, SA2, 1 }, { 120, 0, 30000, 0, UNK, 4 } }, 1)
check("after UNKNOWN pressed the U symbol is displayed", shown(UNK) ~= nil)
-- blind zones
run({ { 10, 80, 15000, 0, MIG29, 5 } }, 6)
check("fighter radar from directly above (80 deg el): blind zone", not shown(MIG29))
run({ { 10, -70, 25000, 0, MIG29, 6 } }, 6)
check("fighter radar from steeply below (-70 deg): fuselage shadow", not shown(MIG29))
run({ { 10, 0, 25000, 0, MIG29, 7 } }, 6)
check("fighter radar in the wing plane: received (triangle symbol)", shown(MIG29) ~= nil)
-- DF accuracy
local e2, n = 0, 0
for _ = 1, 400 do
    local az = math.random() * 360 - 180
    local b = INTERCEPT(az, math.random() * 30 - 15, 40000, MIG29, 0)
    if b then local e = (b - az + 180) % 360 - 180; e2 = e2 + e * e; n = n + 1 end
end
local rms = math.sqrt(e2 / n)
print(string.format("     DF error RMS %.1f deg (noise only, wing plane)", rms))
check("direction-finding error realistic (5..20 deg RMS)", rms > 5 and rms < 20)
-- range rings: SAM inside its engagement range sits inside the middle ring, far one outside
run({ { 20, 0, 12000, 1, SA11, 10 }, { -120, 0, 120000, 0, SA2, 11 } }, 6)
local function radius(code) local i = shown(code); if not i then return nil end
    local k = string.format("RWR_S%02d_", i); return math.sqrt(P(k .. "X") ^ 2 + P(k .. "Y") ^ 2) end
local r11, r2 = radius(SA11), radius(SA2)
check("SA-11 at 12 km (inside its 35 km envelope) is inside the middle ring", r11 and r11 < 0.5)
check("SA-2 at 120 km (outside its 40 km envelope) is outside the middle ring", r2 and r2 > 0.5)
check("highest threat (tracking SA-11) gets the floating diamond", P(string.format("RWR_S%02d_PRI", shown(SA11))) == 1)
check("tracking radar lights LOCK", P("RWR_LOCK") == 1)
-- launch vs activity: SA-2 guidance uplink recognised -> MISSILE LAUNCH; SA-11 -> ACTIVITY only
local l0 = n_events("launch")
run({ { 20, 0, 12000, 2, SA11, 10 }, { -30, 0, 25000, 2, SA2, 12 } }, 6)
check("SA-2 guidance: MISSILE LAUNCH + circle", P("RWR_LAUNCH") == 1 and P(string.format("RWR_S%02d_CIRC", shown(SA2))) == 1)
check("SA-11 guidance: ACTIVITY (no launch detection for this system)", P("RWR_ACTIVITY") == 1)
check("launch audio played exactly once per launch", n_events("launch") == l0 + 1)
-- PRIORITY mode: 5 most dangerous
local many = {}
for k = 1, 12 do many[k] = { k * 25 - 180, 0, 30000 + k * 3000, 1, SA11, 100 + k } end
run(many, 6)
check("OPEN mode: 12 threats displayed", P("RWR_N") == 12)
SetCommand(RWR_CMD.MODE, 1); run(many, 1)
check("PRIORITY mode: 5 most dangerous", P("RWR_N") == 5)
SetCommand(RWR_CMD.MODE, 1)
-- HANDOFF: hold to cycle and latch, steady tone at the emitter PRF
SetCommand(RWR_CMD.HANDOFF_DN, 1); run(many, 1.3); SetCommand(RWR_CMD.HANDOFF_UP, 1); run(many, 0.5)
check("HANDOFF held: diamond latched on an emitter", P("RWR_HANDOFF_LATCHED") == 1)
check("handoff audio: steady tone at the latched emitter's PRF", HANDOFF_TONE.on and HANDOFF_TONE.prf > 100)
SetCommand(RWR_CMD.HANDOFF_DN, 1); SetCommand(RWR_CMD.HANDOFF_UP, 1); run(many, 0.2)
check("momentary HANDOFF press: back to the floating diamond", P("RWR_HANDOFF_LATCHED") == 0 and not HANDOFF_TONE.on)
-- SYS TEST and file switching
SetCommand(RWR_CMD.SYS_TEST, 1); run({}, 0.5)
check("SYS TEST: band digits in four quadrants with the 225 deg one in a diamond", P("RWR_S03_PRI") == 1 and P("RWR_S01_V") == 1)
SetCommand(RWR_CMD.SYS_TEST, 1); SetCommand(RWR_CMD.UNKNOWN, 1); run({}, 0.2)
check("SYS TEST + UNKNOWN within 1 s: sea file", P("RWR_FILE") == 2)
-- age out
run({}, 7)
check("symbols age out after the emitters stop", P("RWR_N") == 0)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
