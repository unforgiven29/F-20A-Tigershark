-- F-20A joystick profile: DCS base flight-control axes and keys + AN/APG-67 radar buttons.
local res = external_profile("Config/Input/Aircrafts/base_joystick_binding.lua")
join(res.axisCommands, {
    { action = iCommandLeftWheelBrake,  name = _('Wheel Brake Left'),  category = _('Systems') },
    { action = iCommandRightWheelBrake, name = _('Wheel Brake Right'), category = _('Systems') },
})
join(res.keyCommands, {
    { down = iCommandToggleCommandMenu,    name = _('Communication menu (radio menu: wingmen / ATC / F10 Other)'), category = _('Communications') },
    { down = iCommandPlaneRadarOnOff,      name = _('Radar Power On/Off'),               category = _('Radar (APG-67)') },
    { down = iCommandPlaneChangeLock,      name = _('Radar Lock / Unlock (STT)'),        category = _('Radar (APG-67)') },
    { down = iCommandPlaneChangeTarget,    name = _('Radar Step to Next Target'),        category = _('Radar (APG-67)') },
    { down = iCommandPlaneModeBVR,         name = _('Radar RWS (Range While Search)'),   category = _('Radar (APG-67)') },
    { down = iCommandPlaneRadarChangeMode, name = _('Radar Mode Cycle RWS / TWS / VS'),  category = _('Radar (APG-67)') },
    { down = iCommandPlaneModeVS,          name = _('Radar ACM Vertical Acquisition'),   category = _('Radar (APG-67)') },
    { down = iCommandPlaneModeBore,        name = _('Radar ACM Boresight'),              category = _('Radar (APG-67)') },
    { down = 109,  -- iCommandPlaneModeHelmet
          name = _('Radar ACM HUD Search'),             category = _('Radar (APG-67)') },
    { down = iCommandPlaneZoomIn,          name = _('Radar Range Decrease'),             category = _('Radar (APG-67)') },
    { down = iCommandPlaneZoomOut,         name = _('Radar Range Increase'),             category = _('Radar (APG-67)') },
    { pressed = iCommandPlaneRadarLeft,  up = iCommandPlaneRadarStop, name = _('Radar Cursor Left'),           category = _('Radar (APG-67)') },
    { pressed = iCommandPlaneRadarRight, up = iCommandPlaneRadarStop, name = _('Radar Cursor Right'),          category = _('Radar (APG-67)') },
    { pressed = iCommandPlaneRadarUp,    up = iCommandPlaneRadarStop, name = _('Radar Cursor Up (Range +)'),   category = _('Radar (APG-67)') },
    { pressed = iCommandPlaneRadarDown,  up = iCommandPlaneRadarStop, name = _('Radar Cursor Down (Range -)'), category = _('Radar (APG-67)') },
})
local F20A_BIND = dofile(folder .. "../f20a_bindings.lua")
F20A_BIND(res, false, folder, _)
return res
