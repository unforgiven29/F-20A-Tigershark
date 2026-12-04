-- F-20A clickable areas: the node name of each switch part in Cockpit_F20A.edm is the element name.
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
dofile(LockOn_Options.script_path .. "clickable_defs.lua")   -- default_button / default_2_position_tumb / default_axis_limited

local gettext = require("i_18n")
_ = gettext.translate

local cursor_mode = { CUMODE_CLICKABLE = 0, CUMODE_CLICKABLE_AND_CAMERA = 1, CUMODE_CAMERA = 2 }
clickable_mode_initial_status = cursor_mode.CUMODE_CLICKABLE
use_pointer_name = true
anim_speed_default = 16

elements = {}
for _i, sw in ipairs(SWITCH_TABLE) do
    if sw.kind == "button" then
        elements[sw.name] = default_button(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg)
    elseif sw.kind == "knob" then
        -- rotary knob: continuous 0..1 travel (mouse wheel / drag), stops at both ends like the real knob
        elements[sw.name] = default_axis_limited(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg, 0.0, 0.1, false, false)
    else
        elements[sw.name] = default_2_position_tumb(_(sw.hint), devices.CLICK, device_commands[sw.name], sw.arg)
    end
end

-- ================================================================ DDI bezel pushbuttons (placeholders)
-- 20 per DDI, numbered per NTM 1F-20A-1 fig 1-63: PB-1..5 left column bottom-to-top, PB-6..10 top row
-- left-to-right, PB-11..15 right column top-to-bottom, PB-16..20 bottom row right-to-left.
-- MODEL CONTRACT (for the hand-made bezel buttons in Cockpit_F20A.edm):
--   clickable connector / collision box name : PNT_DDI_L_PB01 .. PNT_DDI_L_PB20, PNT_DDI_R_PB01 .. PNT_DDI_R_PB20
--   With Shapes/source/mfd_buttons.blend present, the modelled button caps are these nodes and push in on
--   left PB-n = arg 1499 + n, right PB-n = arg 1519 + n. Without it they are invisible, non-animated click boxes.
-- Until those nodes exist in the model these entries do nothing; the functions are already bound to the
-- "Left/Right DDI PB-n" input commands. Both go to devices.DDI, which forwards them to the page shown.
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
DDI_PB_ARG0 = { L = 1499, R = 1519 }
for n = 1, 20 do
    elements[string.format("PNT_DDI_L_PB%02d", n)] =
        default_button(_("Left DDI PB-") .. n, devices.DDI, DDI_L_PB0 + n, DDI_PB_ARG0.L + n)
    elements[string.format("PNT_DDI_R_PB%02d", n)] =
        default_button(_("Right DDI PB-") .. n, devices.DDI, DDI_R_PB0 + n, DDI_PB_ARG0.R + n)
end

-- master arm toggle (SW_MASTER_ARM, arg 1700): up = ARM (value 1), down = SAFE
elements["PNT_MASTER_ARM"] = default_2_position_tumb(_("Master Arm SAFE / ARM"), devices.WEAPONS, WPN_CMD.MASTER_ARM_SET, 1700)
