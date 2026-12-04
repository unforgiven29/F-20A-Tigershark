-- DCS built-in RWR (avSimpleRWR) used as the AN/ALR-46's DEFAULT intercept source.
-- It needs no install step: DCS's own sensor model decides which emitters illuminate the aircraft and publishes
-- them as RWR_CONTACT_NN_{AZIMUTH, ELEVATION, POWER, UNIT_TYPE, GENERAL_TYPE, SIGNAL, TIME, SOURCE}.
-- Systems/alr46.lua reads those parameters whenever the optional Export feed (Scripts/F20A_RadarExport.lua,
-- true emitter geometry) is not running. Setup follows the A-4E-C community mod's working avSimpleRWR device.
dofile(LockOn_Options.script_path .. "devices.lua")

device_timer_dt     = 0.1
MaxThreats          = 16            -- contacts published (RWR_CONTACT_01.._16)
maxcontacts         = MaxThreats
EmitterLiveTime     = 7.0           -- s a contact stays after the last intercept
RWR_detection_coeff = 0.85

-- four quadrant antennas (body axes: x forward, y up, z right; metres from the CG). Positions are ESTIMATES
-- (nose and fin cap); the ALR-46 does its own antenna modelling on top of what DCS reports.
eyes = {}
eyes[1] = { position = { x =  6.2, y = -0.10, z =  0.25 }, orientation = { azimuth = math.rad( 45),  elevation = 0 }, field_of_view = math.rad(120) }
eyes[2] = { position = { x =  6.2, y = -0.10, z = -0.25 }, orientation = { azimuth = math.rad(-45),  elevation = 0 }, field_of_view = math.rad(120) }
eyes[3] = { position = { x = -6.4, y =  1.60, z =  0.10 }, orientation = { azimuth = math.rad( 135), elevation = 0 }, field_of_view = math.rad(120) }
eyes[4] = { position = { x = -6.4, y =  1.60, z = -0.10 }, orientation = { azimuth = math.rad(-135), elevation = 0 }, field_of_view = math.rad(120) }

local dev = GetSelf()
make_default_activity(1.0)
local function power_on() if dev and dev.set_power then pcall(function() dev:set_power(true) end) end end
function post_initialize() power_on() end
-- A-4E-C switches its avSimpleRWR on from its update loop; post_initialize alone may be too early: keep it on
local t = 0
function update()
    t = t + 1
    if t <= 10 or t % 5 == 0 then power_on() end
    if t % 10 == 0 and log and log.write then
        local on = "?"
        if dev and dev.get_power then local ok, v = pcall(function() return dev:get_power() end); if ok then on = tostring(v) end end
        pcall(log.write, "F20A.RWR_SRC", log.INFO, "avSimpleRWR power=" .. on)
    end
end

need_to_be_closed = false
