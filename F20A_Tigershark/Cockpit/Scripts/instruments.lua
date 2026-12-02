-- F-20A instrument computer: reads aircraft state and drives the cockpit
-- gauges (args 100-121), the HUD parameters, the warning lights and the canopy.
local dev = GetSelf()
local DT = 0.02
make_default_activity(DT)

local sensor = get_base_data()

local M_TO_FT  = 3.28084
local MS_TO_KT = 1.943844
local KG_TO_LB = 2.204623

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function p(name) return get_param_handle(name) end

local P = {
    asi = p("F20_ASI"), alt100 = p("F20_ALT_100"), alt1000 = p("F20_ALT_1000"),
    adi_pitch = p("F20_ADI_PITCH"), adi_roll = p("F20_ADI_ROLL"), vvi = p("F20_VVI"),
    aoa = p("F20_AOA"), g = p("F20_G"), rpm = p("F20_RPM"), egt = p("F20_EGT"),
    noz = p("F20_NOZ"), fuel = p("F20_FUEL"), hdg = p("F20_HDG"),
    stick_p = p("F20_STICK_P"), stick_r = p("F20_STICK_R"), throttle = p("F20_THROTTLE"),
    pedals = p("F20_PEDALS"), gear_handle = p("F20_GEAR_HANDLE"), canopy = p("F20_CANOPY"),
    gear_lights = p("F20_GEAR_LIGHTS"), caution = p("F20_CAUTION"), fuel_low = p("F20_FUEL_LOW"),
    -- HUD
    hud_pitch = p("HUD_PITCH"), hud_roll = p("HUD_ROLL"), hud_fpm_x = p("HUD_FPM_X"), hud_fpm_y = p("HUD_FPM_Y"),
    hud_ias = p("HUD_IAS"), hud_alt = p("HUD_ALT"), hud_hdg = p("HUD_HDG"), hud_g = p("HUD_G"),
    hud_mach = p("HUD_MACH"), hud_aoa = p("HUD_AOA"),
    -- MFDs
    mfd_pitch = p("MFD_PITCH"), mfd_roll = p("MFD_ROLL"), mfd_hdg_rot = p("MFD_HDG_ROT"),
    mfd_rpm = p("MFD_RPM"), mfd_egt = p("MFD_EGT"), mfd_noz = p("MFD_NOZ"), mfd_ff = p("MFD_FF"),
    mfd_fuel = p("MFD_FUEL"), mfd_gear = p("MFD_GEAR"),
    -- panel (Fig. 1-3)
    hyd_util = p("F20_HYD_UTIL"), hyd_flt = p("F20_HYD_FLT"), pitch_trim = p("F20_PITCH_TRIM"), flaps = p("F20_FLAPS"),
    fire = p("F20_FIRE"), hot_air = p("F20_HOT_AIR"), nws = p("F20_NWS"),
    pnl_rpm = p("PNL_RPM"), pnl_egt = p("PNL_EGT"), pnl_noz = p("PNL_NOZ"), pnl_ff = p("PNL_FF"), pnl_oil = p("PNL_OIL"),
    pnl_fuel = p("PNL_FUEL"), pnl_alt = p("PNL_ALT"), pnl_clock_h = p("PNL_CLK_H"), pnl_clock_m = p("PNL_CLK_M"),
    pnl_clock_s = p("PNL_CLK_S"),
    -- HSI / radar pages
    mfd_gs = p("MFD_GS"), mfd_tas = p("MFD_TAS"), mfd_home_brg = p("MFD_HOME_BRG"), mfd_home_dist = p("MFD_HOME_DIST"),
    hud_hdg_tape = p("HUD_HDG_TAPE"),
}
local home = nil

-- canopy: iCommandPlaneFonar (71), the standard "canopy open/close" key
local CMD_CANOPY = 71
local canopy_pos, canopy_target = 0.0, 0.0
local gear_handle = 1.0
local last_gear = 1.0

function post_initialize()
    local birth = LockOn_Options.init_conditions.birth_place
    canopy_pos = (birth == "GROUND_COLD") and 1.0 or 0.0
    canopy_target = canopy_pos
    set_aircraft_draw_argument_value(38, canopy_pos)
end

dev:listen_command(CMD_CANOPY)
local CMD_HUD_DCL = 4201        -- DEP HUD declutter stepping pushbutton (NTM 1F-20A-1 p 1-53)
dev:listen_command(CMD_HUD_DCL)
local hud_dcl = 0               -- 0 full, 1 Mach/G removed, 2 + boxes/heading scale removed
local g_max = 1.0

function SetCommand(command, value)
    if command == CMD_CANOPY then
        canopy_target = (canopy_target > 0.5) and 0.0 or 1.0
    elseif command == CMD_HUD_DCL then
        hud_dcl = (hud_dcl + 1) % 3
    end
end
local P_HUD_ALT_K, P_HUD_ALT_H = get_param_handle("HUD_ALT_K"), get_param_handle("HUD_ALT_H")
local P_HUD_GMAX, P_HUD_DCL = get_param_handle("HUD_GMAX"), get_param_handle("HUD_DCL")

dofile(LockOn_Options.script_path .. "Systems/power.lua")
local function percent(v)            -- some sensor values come as 0..1, others as 0..100
    if v == nil then return 0 end
    if v <= 1.5 then return v * 100 end
    return v
end

local function safe(fn, default)
    if fn == nil then return default end
    local ok, v = pcall(fn)
    if ok and v ~= nil then return v end
    return default
end

function update()
    POWER_PUBLISH()
    -- ---------------- flight instruments
    local ias_kt = safe(sensor.getIndicatedAirSpeed, 0) * MS_TO_KT
    local alt_ft = safe(sensor.getBarometricAltitude, 0) * M_TO_FT
    local vvi_fpm = safe(sensor.getVerticalVelocity, 0) * M_TO_FT * 60
    local pitch = safe(sensor.getPitch, 0)
    local roll = safe(sensor.getRoll, 0)
    local hdg = safe(sensor.getHeading, 0)                -- radians
    local aoa = safe(sensor.getAngleOfAttack, 0)          -- radians
    local nz = safe(sensor.getVerticalAcceleration, 1)    -- g
    local mach = safe(sensor.getMachNumber, 0)

    P.asi:set(clamp(ias_kt / 800, 0, 1))
    P.alt100:set((alt_ft % 1000) / 1000)
    P.alt1000:set((alt_ft % 10000) / 10000)
    P.adi_pitch:set(clamp(pitch / (math.pi / 2), -1, 1))
    P.adi_roll:set(clamp(roll / math.pi, -1, 1))
    P.vvi:set(clamp(vvi_fpm / 6000, -1, 1))
    P.aoa:set(clamp(math.deg(aoa) / 30, 0, 1))
    P.g:set(clamp((nz + 4) / 14, 0, 1))
    local hdg_deg = math.deg(hdg) % 360
    P.hdg:set(hdg_deg / 360)

    -- ---------------- engine
    local rpm = percent(safe(sensor.getEngineLeftRPM, 0))
    local egt = safe(sensor.getEngineLeftTemperatureBeforeTurbine, 0)
    local fuel_kg = safe(sensor.getTotalFuelWeight, 0)
    P.rpm:set(clamp(rpm / 110, 0, 1))
    P.egt:set(clamp(egt / 1000, 0, 1))
    P.noz:set(clamp((get_aircraft_draw_argument_value(89) - 0.4) / 0.6, 0, 1))
    P.fuel:set(clamp(fuel_kg * KG_TO_LB / 6000, 0, 1))

    -- ---------------- controls (mirror the surface positions the EFM writes)
    P.stick_p:set(clamp(-get_aircraft_draw_argument_value(15), -1, 1))
    P.stick_r:set(clamp(get_aircraft_draw_argument_value(12), -1, 1))
    P.pedals:set(clamp(-get_aircraft_draw_argument_value(17), -1, 1))
    local thr = safe(sensor.getThrottleLeftPosition, 0)
    if thr > 1.5 then thr = thr / 100 end
    P.throttle:set(clamp(thr, 0, 1))

    -- ---------------- gear: handle follows the direction the gear is moving
    local gear = get_aircraft_draw_argument_value(0)
    if gear > last_gear + 1e-4 then gear_handle = 1.0 elseif gear < last_gear - 1e-4 then gear_handle = 0.0 end
    last_gear = gear
    P.gear_handle:set(gear_handle)
    local down = gear > 0.99 and get_aircraft_draw_argument_value(3) > 0.99 and get_aircraft_draw_argument_value(5) > 0.99
    P.gear_lights:set(down and 1 or 0)

    -- ---------------- warnings
    local fuel_low = fuel_kg < 300
    P.fuel_low:set(fuel_low and 1 or 0)
    P.caution:set((fuel_low or (rpm < 55 and ias_kt > 60)) and 1 or 0)

    -- ---------------- canopy (4 s travel)
    local step = DT / 4.0
    if canopy_pos < canopy_target then canopy_pos = math.min(canopy_target, canopy_pos + step)
    elseif canopy_pos > canopy_target then canopy_pos = math.max(canopy_target, canopy_pos - step) end
    set_aircraft_draw_argument_value(38, canopy_pos)
    P.canopy:set(canopy_pos)

    -- ---------------- HUD (angles in milliradians for the collimated display)
    local beta = safe(sensor.getAngleOfSlide, 0)
    P.hud_pitch:set(-pitch * 1000)
    P.hud_roll:set(-roll)
    P.hud_fpm_y:set(-aoa * 1000)
    P.hud_fpm_x:set(-beta * 1000)
    P.hud_ias:set(ias_kt)
    P.hud_alt:set(alt_ft)
    P.hud_hdg:set(hdg_deg)
    P.hud_g:set(nz)
    -- altitude box: thousands large, hundreds small (fig 1-30 "22 580"); max G since power-up (fig 1-69)
    local alt_r = math.floor(alt_ft / 10 + 0.5) * 10
    P_HUD_ALT_K:set(math.floor(alt_r / 1000)); P_HUD_ALT_H:set(alt_r % 1000)
    if nz > g_max then g_max = nz end
    P_HUD_GMAX:set(g_max); P_HUD_DCL:set(hud_dcl)
    P.hud_mach:set(mach)
    P.hud_aoa:set(math.deg(aoa))

    -- ---------------- MFDs (FOV units: 1 = half the display face)
    P.mfd_pitch:set(-math.deg(pitch) / 20.0)          -- 20 deg of pitch per half-screen
    P.mfd_roll:set(-roll)
    P.mfd_hdg_rot:set(math.rad(hdg_deg))              -- card turns so the heading sits under the lubber line
    P.mfd_rpm:set(rpm)
    P.mfd_egt:set(egt)
    P.mfd_noz:set(clamp((get_aircraft_draw_argument_value(89) - 0.4) / 0.6, 0, 1) * 100)
    P.mfd_ff:set(safe(sensor.getEngineLeftFuelConsumption, 0) * KG_TO_LB * 3600)
    P.mfd_fuel:set(fuel_kg * KG_TO_LB)
    -- ---------------- panel (Fig. 1-3)
    local running = rpm > 50
    local hyd = running and math.min(1.0, rpm / 70) * 3000 or 0          -- psi, 3000 psi system
    P.hyd_util:set(hyd / 4000); P.hyd_flt:set(hyd / 4000)
    P.pitch_trim:set(0)                                                  -- trim position is internal to the EFM
    P.flaps:set(clamp(get_aircraft_draw_argument_value(9), 0, 1))
    P.fire:set(0); P.hot_air:set(0)
    P.nws:set((sensor.getWOW_NoseLandingGear and safe(sensor.getWOW_NoseLandingGear, 0) > 0 and ias_kt < 60) and 1 or 0)
    P.pnl_rpm:set(rpm)
    P.pnl_egt:set(egt)
    P.pnl_noz:set(clamp((get_aircraft_draw_argument_value(89) - 0.4) / 0.6, 0, 1) * 100)
    P.pnl_ff:set(safe(sensor.getEngineLeftFuelConsumption, 0) * KG_TO_LB * 3600)
    P.pnl_oil:set(running and (20 + 25 * clamp((rpm - 60) / 45, 0, 1)) or 0)   -- F404 oil pressure, psi
    P.pnl_fuel:set(fuel_kg * KG_TO_LB)
    P.pnl_alt:set(math.max(0, alt_ft))
    local tod = get_absolute_model_time and get_absolute_model_time() or 0
    P.pnl_clock_h:set(math.floor(tod / 3600) % 24); P.pnl_clock_m:set(math.floor(tod / 60) % 60); P.pnl_clock_s:set(math.floor(tod) % 60)
    -- HSI: ground speed / TAS and bearing-distance to the spawn point ("HOME")
    local tas_kt = safe(sensor.getTrueAirSpeed, 0) * MS_TO_KT
    P.mfd_tas:set(tas_kt)
    P.mfd_gs:set(tas_kt)
    if sensor.getSelfCoordinates then
        local ok, x, y, z = pcall(sensor.getSelfCoordinates)
        if ok and x then
            if not home then home = { x = x, z = z } end
            local dx, dz = home.x - x, home.z - z
            local brg = math.deg(math.atan2(dz, dx)) % 360          -- DCS: x north, z east
            P.mfd_home_brg:set(math.rad(brg - hdg_deg))
            P.mfd_home_dist:set(math.sqrt(dx * dx + dz * dz) / 1852)
        end
    end
    P.hud_hdg_tape:set(-hdg_deg * 4.0)                                 -- HUD heading tape, 4 mrad per degree

    local n_down = 0
    for _, a in ipairs({ 0, 3, 5 }) do if get_aircraft_draw_argument_value(a) > 0.99 then n_down = n_down + 1 end end
    P.mfd_gear:set(n_down)
end

need_to_be_closed = false
