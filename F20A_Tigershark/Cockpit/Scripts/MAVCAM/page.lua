-- Page of the Maverick camera indicator: the camera image itself (never shown on screen; the DDI re-draws the texture).
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)
local picture = CreateElement "ceTexPoly"
picture.name = "picture"
picture.vertices = { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }
picture.indices = { 0, 1, 2, 0, 2, 3 }
picture.tex_coords = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }
picture.material = "render_target_1"
Add(picture)
if log and log.write then pcall(log.write, "F20A.MAVCAM", log.INFO, "camera page script loaded") end
