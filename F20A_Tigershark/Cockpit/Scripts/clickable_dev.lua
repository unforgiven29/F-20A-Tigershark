-- F-20A clickable cockpit device. Every switch, knob and button of the model is clickable.
-- Most of them are cosmetic (they only animate); the gear handle, flaps and speed brake switches also send the
-- matching DCS commands, so the aircraft reacts to them.
dofile(LockOn_Options.script_path .. "command_defs.lua")
local dev = GetSelf()
make_default_activity(0.1)

local by_command = {}
for i, sw in ipairs(SWITCH_TABLE) do
    by_command[3000 + i] = sw
end

function post_initialize() end

function SetCommand(command, value)
    local sw = by_command[command]
    if sw and sw.cmd_on then
        if value > 0.5 then dispatch_action(nil, sw.cmd_on) else dispatch_action(nil, sw.cmd_off) end
    end
end

need_to_be_closed = false
