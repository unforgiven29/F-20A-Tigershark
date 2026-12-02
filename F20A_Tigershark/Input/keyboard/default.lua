-- F-20A keyboard profile: DCS base flight-control keys + AN/APG-67 radar.
local res = external_profile("Config/Input/Aircrafts/base_keyboard_binding.lua")
join(res.keyCommands, {
    { combos = { { key = 'I' } },                       down = iCommandPlaneRadarOnOff,     name = _('Radar Power On/Off'),                           category = _('Radar (APG-67)') },
    { combos = { { key = 'Enter' } },                   down = iCommandPlaneChangeLock,     name = _('Radar Lock / Unlock (STT)'),                    category = _('Radar (APG-67)') },
    { combos = { { key = 'Back' } },                    down = iCommandPlaneChangeTarget,   name = _('Radar Step to Next Target'),                    category = _('Radar (APG-67)') },
    { combos = { { key = '2' } },                       down = iCommandPlaneModeBVR,        name = _('Radar RWS (Range While Search)'),               category = _('Radar (APG-67)') },
    { combos = { { key = 'I', reformers = { 'RCtrl' } } }, down = iCommandPlaneRadarChangeMode, name = _('Radar Mode Cycle RWS / TWS / VS'),         category = _('Radar (APG-67)') },
    { combos = { { key = '3' } },                       down = iCommandPlaneModeVS,         name = _('Radar ACM Vertical Acquisition'),               category = _('Radar (APG-67)') },
    { combos = { { key = '4' } },                       down = iCommandPlaneModeBore,       name = _('Radar ACM Boresight'),                          category = _('Radar (APG-67)') },
    { combos = { { key = '5' } },                       down = 109,  -- iCommandPlaneModeHelmet
         name = _('Radar ACM HUD Search'),                         category = _('Radar (APG-67)') },
    { combos = { { key = '=' } },                       down = iCommandPlaneZoomIn,         name = _('Radar Range Decrease'),                         category = _('Radar (APG-67)') },
    { combos = { { key = '-' } },                       down = iCommandPlaneZoomOut,        name = _('Radar Range Increase'),                         category = _('Radar (APG-67)') },
    { combos = { { key = ',' } }, pressed = iCommandPlaneRadarLeft,  up = iCommandPlaneRadarStop, name = _('Radar Cursor Left'),  category = _('Radar (APG-67)') },
    { combos = { { key = '/' } }, pressed = iCommandPlaneRadarRight, up = iCommandPlaneRadarStop, name = _('Radar Cursor Right'), category = _('Radar (APG-67)') },
    { combos = { { key = ';' } }, pressed = iCommandPlaneRadarUp,    up = iCommandPlaneRadarStop, name = _('Radar Cursor Up (Range +)'),   category = _('Radar (APG-67)') },
    { combos = { { key = '.' } }, pressed = iCommandPlaneRadarDown,  up = iCommandPlaneRadarStop, name = _('Radar Cursor Down (Range -)'), category = _('Radar (APG-67)') },
})
local F20A_BIND = dofile(folder .. "../f20a_bindings.lua")
F20A_BIND(res, true, folder, _)
return res
