-- Statistical checks of the APG-67 detection model in RADAR/apg67_ctl.lua (Monte-Carlo over radar frames).
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
local NM, DEG = 1852, math.pi / 180
local own_alt = 6000
STUB.sensor = { getPitch = function() return 0 end, getHeading = function() return 0 end,
    getBarometricAltitude = function() return own_alt end, getTrueAirSpeed = function() return 250 end,
    getMachNumber = function() return 0.8 end, getWOW_LeftMainLandingGear = function() return 0 end }
dofile("Cockpit/Scripts/RADAR/apg67_ctl.lua")
local function P(n) return get_param_handle(n):get() end
local function S(n, v) get_param_handle(n):set(v) end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
local T = {}
local function publish()
    for i = 1, 15 do
        local k = string.format("RADAR_CONTACT_%02d_", i)
        local t = T[i]
        S(k .. "RANGE", t and t.r or 0); S(k .. "AZIMUTH", t and t.az or 0); S(k .. "ELEVATION", t and t.el or 0)
        S(k .. "VX", t and 250 or 0); S(k .. "VZ", 0)
    end
end
local function tick() for _, t in pairs(T) do t.r = t.r - t.vc * 0.05 end; publish(); update() end
math.randomseed(11)
SetCommand(RDR_CMD.POWER_CYCLE, 1); SetCommand(RDR_CMD.POWER_CYCLE, 1)
for _ = 1, 3020 do tick() end
SetCommand(104, 1); tick()                   -- 80 nm scale
-- single-frame detection probability vs range, look-up, head-on (vc 0 so range stays constant)
local function frame_pd(r_nm, el, vc_closure_ms, n)
    local hits = 0
    for k = 1, n do
        T = { [1] = { r = r_nm * NM, az = 0, el = el, vc = 0 } }
        -- closure for the notch test is the range rate: emulate by the contact's own closure field
        for _ = 1, 165 do                    -- one frame (8 s) + margin
            T[1].r = r_nm * NM; publish()
            -- inject closure directly into the controller's association (range-rate based)
            T[1].r = r_nm * NM - vc_closure_ms * 0.05 * (_ % 2); update()
        end
        if P("RDR_C01_V") == 1 then hits = hits + 1 end
        T = {}; for _ = 1, 200 do publish(); update() end   -- age out
    end
    return hits / n
end
local pd30 = frame_pd(30, 0, 0, 40)
local pd47 = frame_pd(47, 0, 0, 40)
local pd65 = frame_pd(65, 0, 0, 40)
print(string.format("     look-up frame Pd: 30 nm %.2f, 47 nm %.2f, 65 nm %.2f", pd30, pd47, pd65))
check("look-up: ~certain at 30 nm", pd30 > 0.9)
check("look-up: ~50 % at 47 nm (published fighter range)", pd47 > 0.25 and pd47 < 0.8)
check("look-up: rare at 65 nm", pd65 < 0.2)
-- paint timing: a new contact is not shown before the beam passes over it
T = { [1] = { r = 20 * NM, az = 50 * DEG, el = 0, vc = 0 } }
publish(); update()
local early = P("RDR_C01_V")
for _ = 1, 165 do publish(); update() end
check("contact appears only after the beam paints it", early == 0 and P("RDR_C01_V") == 1)
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
