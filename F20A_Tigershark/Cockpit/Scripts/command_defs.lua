-- F-20A cockpit command ids for the clickable switches (3000 + position in SWITCH_TABLE)
dofile(LockOn_Options.script_path .. "switch_table.lua")
device_commands = {}
for i, sw in ipairs(SWITCH_TABLE) do
    device_commands[sw.name] = 3000 + i
end
