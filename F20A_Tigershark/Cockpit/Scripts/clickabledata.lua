-- F-20A clickable areas: the node name of each switch part in Cockpit_F20A.edm is the element name.
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")

local gettext = require("i_18n")
_ = gettext.translate

local cursor_mode = { CUMODE_CLICKABLE = 0, CUMODE_CLICKABLE_AND_CAMERA = 1, CUMODE_CAMERA = 2 }
clickable_mode_initial_status = cursor_mode.CUMODE_CLICKABLE
use_pointer_name = true
anim_speed_default = 16

elements = {}
for _, sw in ipairs(SWITCH_TABLE) do
    if sw.kind == "button" then
        elements[sw.name] = default_button(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg)
    elseif sw.kind == "knob" then
        -- rotary knob: continuous 0..1 travel (mouse wheel / drag), stops at both ends like the real knob
        elements[sw.name] = default_axis_limited(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg, 0.0, 0.1, false, false)
    else
        elements[sw.name] = default_2_position_tumb(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg)
    end
end
