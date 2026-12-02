-- F-20A main panel: cockpit model and animation-argument bindings.
shape_name       = "Cockpit_F20A"
is_EDM           = true
new_model_format = true
ambient_light    = { 255, 255, 255 }
ambient_color_day_texture   = { 72, 100, 160 }
ambient_color_night_texture = { 40, 60, 150 }
ambient_color_from_devices  = { 50, 50, 40 }
ambient_color_from_panels   = { 35, 25, 25 }
dusk_border       = 0.4
draw_pilot        = false
external_model_canopy_arg = 38
use_external_views = false
day_texture_set_value   = 0.0
night_texture_set_value = 0.1

local controllers = LoRegisterPanelControls()

-- name, cockpit arg, parameter, input range  (layout and items: F-20A flight manual Fig. 1-3)
local bindings = {
    { "Airspeed",       100, "F20_ASI",          { 0, 1 } },   -- (26) airspeed-Mach indicator
    { "Altimeter",      101, "F20_ALT_100",      { 0, 1 } },   -- (25) altimeter needle (100 ft / rev 1000 ft)
    { "Vvi",            102, "F20_VVI",          { -1, 1 } },  -- (23) vertical velocity
    { "AltAdiPitch",    103, "F20_ADI_PITCH",    { -1, 1 } },  -- (8)  alternate attitude indicator
    { "AltAdiRoll",     104, "F20_ADI_ROLL",     { -1, 1 } },
    { "StbyAdiPitch",   105, "F20_ADI_PITCH",    { -1, 1 } },  -- (22) standby attitude indicator
    { "StbyAdiRoll",    106, "F20_ADI_ROLL",     { -1, 1 } },
    { "FuelQty",        107, "F20_FUEL",         { 0, 1 } },   -- (15) fuel quantity gage
    { "HydUtility",     108, "F20_HYD_UTIL",     { 0, 1 } },   -- (14) hydraulic pressure, utility
    { "HydFlight",      109, "F20_HYD_FLT",      { 0, 1 } },   -- (14) hydraulic pressure, flight control
    { "PitchTrim",      110, "F20_PITCH_TRIM",   { -1, 1 } },  -- (5)  pitch stick trim indicator
    { "Flaps",          111, "F20_FLAPS",        { 0, 1 } },   -- (3)  flap indicator
    { "GearLever",      112, "F20_GEAR_HANDLE",  { 0, 1 } },   -- (28) gear lever
    { "StickPitch",     113, "F20_STICK_P",      { -1, 1 } },
    { "StickRoll",      114, "F20_STICK_R",      { -1, 1 } },
    { "Throttle",       115, "F20_THROTTLE",     { 0, 1 } },
    { "Canopy",         118, "F20_CANOPY",       { 0, 1 } },
    { "GearLights",     119, "F20_GEAR_LIGHTS",  { 0, 1 } },   -- (1)  landing gear position lights
    { "MasterCaution",  120, "F20_CAUTION",      { 0, 1 } },   -- (24) master caution
    { "FireLight",      121, "F20_FIRE",         { 0, 1 } },   -- (21) fire warning
    { "HotAirLeak",     122, "F20_HOT_AIR",      { 0, 1 } },   -- (10) hot air leak
    { "NwsLight",       123, "F20_NWS",          { 0, 1 } },   -- (18) nosewheel steering
}

for _, b in ipairs(bindings) do
    local g = CreateGauge("parameter")
    g.arg_number     = b[2]
    g.parameter_name = b[3]
    g.input          = b[4]
    g.output         = b[4]
    _G[b[1]] = g
end

need_to_be_closed = true
