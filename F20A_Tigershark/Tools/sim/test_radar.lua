-- Offline test of Cockpit/Scripts/RADAR/apg67_ctl.lua against simulated avSimpleRadar contacts.
-- run from the module root:  lua5.1 Tools/sim/test_radar.lua
STUB_SCRIPT_PATH = "Cockpit/Scripts/"
dofile("Tools/sim/dcs_stub.lua")
local NM, DEG = 1852, math.pi / 180
local wow = 0
STUB.sensor = {
    getPitch = function() return 0 end, getHeading = function() return 0 end,
    getBarometricAltitude = function() return 6000 end, getTrueAirSpeed = function() return 250 end,
    getMachNumber = function() return 0.8 end, getWOW_LeftMainLandingGear = function() return wow end,
}
dofile("Cockpit/Scripts/RADAR/apg67_ctl.lua")
local function P(n) return get_param_handle(n):get() end
local function S(n, v) get_param_handle(n):set(v) end
local fails = 0
local function check(what, cond) print((cond and "ok   " or "FAIL ") .. what); if not cond then fails = fails + 1 end end
-- targets: slot, range, az, el, vx, vz (moved each tick with closure vc m/s)
local T = {}
local function target(i, r, az, el, vc, gs)
    T[i] = { r = r, az = az, el = el, vc = vc, gs = gs or 250 }
end
local function publish()
    for i = 1, 15 do
        local k = string.format("RADAR_CONTACT_%02d_", i)
        local t = T[i]
        S(k .. "RANGE", t and t.r or 0); S(k .. "AZIMUTH", t and t.az or 0); S(k .. "ELEVATION", t and t.el or 0)
        S(k .. "VX", t and t.gs / 1.943844 or 0); S(k .. "VZ", 0); S(k .. "FRIENDLY", 0)
    end
end
local function tick(n)
    for _ = 1, (n or 1) do
        for _, t in pairs(T) do t.r = t.r - t.vc * 0.05 end
        publish(); update()
    end
end
local function secs(s) tick(math.floor(s / 0.05 + 0.5)) end

check("starts OFF", P("RDR_MODE") == 0)
SetCommand(RDR_CMD.POWER_CYCLE, 1); secs(1)
check("STBY: warm-up, not radiating", P("RDR_MODE") == 1 and P("APG67_POWER") == 0)
SetCommand(RDR_CMD.POWER_CYCLE, 1); secs(100)
check("OPR before 2.5 min timeout: still warming", P("RDR_MODE") == 1 and P("RDR_WARM") > 40 and P("RDR_WARM") < 55)
secs(51)
check("OPR after timeout: RWS, radiating", P("RDR_MODE") == 2 and P("APG67_POWER") == 1)
wow = 1; secs(0.1)
check("weight on wheels: no RF", P("APG67_POWER") == 0)
wow = 0; secs(0.1)
check("default range 40 nm, 4 bar, 120 deg, AUTO PRF", P("RDR_RANGE") == 40 and P("RDR_BARS") == 4 and P("RDR_AZW") == 120 and P("RDR_PRF") == 2)
-- range wrap 5..80
for _ = 1, 2 do SetCommand(104, 1) end; tick()
check("range up 40->80->5 wraps", P("RDR_RANGE") == 5)
SetCommand(103, 1); tick()
check("range down 5 -> 80 wraps", P("RDR_RANGE") == 80)
SetCommand(103, 1); tick()
-- contacts
target(1, 30 * NM, 10 * DEG, 0, 200, 300)      -- hot, fast
target(2, 25 * NM, -20 * DEG, 0, -100, 40)     -- slow (40 kt ground speed) -> velocity reject
target(3, 35 * NM, 70 * DEG, 0, 150, 300)      -- outside +/-60 deg
math.randomseed(7)
secs(9)                                        -- one 120 deg / 4-bar frame = 8 s
check("RWS shows the fast contact", P("RDR_C01_V") == 1)
check("velocity reject 25 kt hides a 40 kt target? (no)", P("RDR_C02_V") == 1)
SetCommand(RDR_CMD.VEL_REJECT, 1); secs(9)
check("velocity reject 55 kt hides the 40 kt target", P("RDR_C02_V") == 0 and P("RDR_VR") == 55)
check("target outside the scan volume not shown", P("RDR_C03_V") == 0)
-- azimuth 20 deg centred on the cursor
SetCommand(RDR_CMD.AZ_SCAN, 1); tick()
check("azimuth scan 120 -> 20 deg", P("RDR_AZW") == 20)
secs(3)   -- 20 deg x 4 bars = 1.3 s frame; previous returns age out
check("20 deg scan centred on the cursor: -20 deg target outside, +10 deg (edge) inside", P("RDR_C02_V") == 0 and P("RDR_C01_V") == 1)
SetCommand(RDR_CMD.AZ_SCAN, 1); tick()
check("azimuth 20 -> 60", P("RDR_AZW") == 60)
SetCommand(RDR_CMD.AZ_SCAN, 1); tick()
-- bars
SetCommand(RDR_CMD.BARS, 1); tick()
check("bars 4 -> 1", P("RDR_BARS") == 1)
SetCommand(RDR_CMD.BARS, 1); SetCommand(RDR_CMD.BARS, 1); tick()
-- lock: move the cursor onto contact 1 and designate
local x = (T[1].az / (60 * DEG)); local y = T[1].r / (40 * NM)
SetCommand(RDR_CMD.VEL_REJECT, 1); SetCommand(RDR_CMD.VEL_REJECT, 1)
-- drive the cursor
local function cursor_to(tx, ty)
    for _ = 1, 400 do
        local cx, cy = P("RDR_TDC_X"), P("RDR_TDC_Y")
        SetCommand(cx < tx - 0.02 and 89 or (cx > tx + 0.02 and 88 or 235), 1)
        if math.abs(cx - tx) <= 0.02 then
            SetCommand(cy < ty - 0.02 and 90 or (cy > ty + 0.02 and 91 or 235), 1)
            if math.abs(cy - ty) <= 0.02 then SetCommand(235, 1); return end
        end
        tick()
    end
end
cursor_to(x, T[1].r / (40 * NM))
SetCommand(100, 1); tick(2)
check("designate -> STT on contact 1", P("RDR_MODE") == 5 and math.abs(P("RDR_STT_RNG") - T[1].r / NM) < 0.5)
secs(2)
check("STT closure ~389 kt (200 m/s)", math.abs(P("RDR_STT_VC") - 389) < 30)
check("STT publishes azimuth for the AIM-9 seeker", math.abs(P("RDR_STT_AZ") - 10 * DEG) < 0.01)
-- memory: target disappears -> 4 s memory then back to search
local saved = T[1]; T[1] = nil
secs(3)
check("lost track: STT memory (coast) for 4 s", P("RDR_MODE") == 5 and P("RDR_STT_MEM") == 1)
secs(5)
check("after memory + re-acquisition: back to previous search (RWS)", P("RDR_MODE") == 2)
T[1] = saved
-- TWS
SetCommand(RDR_CMD.MODE_TWS, 1); secs(0.5)
check("TWS: 40 deg scan, automatic 2 bar", P("RDR_MODE") == 4 and P("RDR_AZW") == 40 and P("RDR_BARS") == 2)
check("TWS: priority-1 target flagged", P("RDR_P1_V") == 1 and P("RDR_C01_PRI") == 1)
check("TWS aspect pointer quantized to 45 deg", math.abs((P("RDR_C01_TREND") / (math.pi / 4)) - math.floor(P("RDR_C01_TREND") / (math.pi / 4) + 0.5)) < 1e-6)
-- AUTO ACQ via weapon request (guns)
S("RDR_REQ", 1); S("RDR_REQ_N", 1)
target(4, 6 * NM, 2 * DEG, 1 * DEG, 100, 300)
secs(0.3)
check("guns request -> AUTO ACQ super search, auto lock within 10 nm", P("RDR_MODE") == 5 and math.abs(P("RDR_STT_RNG") - T[4].r / NM) < 0.3)
SetCommand(RDR_CMD.UNDESIGNATE, 1); T[4] = nil; secs(0.2)
check("undesignate -> back to AUTO ACQ search (no target)", P("RDR_MODE") == 6)
SetCommand(108, 1); target(5, 8 * NM, 0, -2 * DEG, 100, 300); secs(0.2)
check("boresight (0 az, -2 el) acquires target on the ARL", P("RDR_MODE") == 5)
SetCommand(RDR_CMD.UNDESIGNATE, 1); T[5] = nil; secs(0.1)
SetCommand(107, 1); target(6, 7 * NM, 1 * DEG, 30 * DEG, 100, 300); secs(0.2)
check("vertical acquisition ignores a target at 7 nm (limit 5 nm)", P("RDR_MODE") == 7)
T[6].r = 4 * NM; secs(0.2)
check("vertical acquisition locks at 4 nm, 30 deg up", P("RDR_MODE") == 5)
-- AIM-9 request -> RWS 20
SetCommand(RDR_CMD.UNDESIGNATE, 1); T[6] = nil; secs(0.1)
S("RDR_REQ", 2); S("RDR_REQ_N", 2); secs(0.1)
check("AIM-9 select -> RWS 20 nm", P("RDR_MODE") == 2 and P("RDR_RANGE") == 20)
-- VS: only closing targets, vertical axis = closure
SetCommand(RDR_CMD.MODE_VS, 1); target(7, 30 * NM, 0, 0, -50, 300); secs(9)   -- one full 120 deg scan frame so the sweep reaches contact 1
check("VS hides opening target, shows closing", P("RDR_C07_V") == 0 and P("RDR_C01_V") == 1)
check("VS: contact height = closure / 2400 kt (fig 1-68)", math.abs(P("RDR_C01_Y") - (200 * 1.943844 / 2400)) < 0.05)
-- target history
SetCommand(RDR_CMD.MODE_RWS, 1); SetCommand(104, 1); SetCommand(RDR_CMD.HISTORY, 1); SetCommand(RDR_CMD.HISTORY, 1); secs(6)
check("target history 3: two trailing images", P("RDR_C01_H1V") == 1 and P("RDR_C01_H2V") == 1)
-- channel only with LO PRF in RWS
SetCommand(RDR_CMD.CHANNEL, 1); tick()
check("channel change blocked unless PRF LO", P("RDR_CHAN") == 1)
SetCommand(RDR_CMD.PRF, 1); SetCommand(RDR_CMD.CHANNEL, 1); tick()
check("PRF AUTO -> LO; channel 1 -> 2", P("RDR_PRF") == 0 and P("RDR_CHAN") == 2)
-- DDI pushbuttons (fig 1-63)
SetCommand(RDR_CMD.MODE_RWS, 1); tick()
SetCommand(RDR_PB0 + 4, 1); tick()
check("PB-4 steps RWS -> VS", P("RDR_MODE") == 3)
SetCommand(RDR_PB0 + 4, 1); tick()
check("PB-4 steps VS -> TWS", P("RDR_MODE") == 4)
local az0 = P("RDR_AZW"); SetCommand(RDR_PB0 + 19, 1); tick()
check("PB-19 steps TWS azimuth 40 -> 90", az0 == 40 and P("RDR_AZW") == 90)
local r0 = P("RDR_RANGE"); SetCommand(RDR_PB0 + 12, 1); tick()
check("PB-12 halves the range", P("RDR_RANGE") == r0 / 2 or (r0 == 5 and P("RDR_RANGE") == 80))
print(fails .. " failure(s)"); os.exit(fails == 0 and 0 or 1)
