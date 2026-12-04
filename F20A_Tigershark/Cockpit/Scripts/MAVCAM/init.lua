-- Maverick seeker camera: DCS's own generic gun-camera indicator class (ccGunCamera, the one the F-86F uses) renders the
-- world from a camera fixed to the airframe into render target 1 ("render_target_1"). MFD/pg_mav.lua draws that texture in
-- the MAV display, windowed (shifted / zoomed) to where the seeker looks, so the TV picture is the real DCS image.
-- Camera: body frame x forward, y up, z right (metres); elevation (rad, + up); fov = horizontal field of view (rad).
-- Seeker coverage of the picture: see MAV_CAM in weapon_commands.lua (must match fov / elevation here).
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")
dofile(LockOn_Options.common_script_path .. "ViewportHandling.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

render_target_always = true                          -- render every frame, not only when the indicator is looked at (as A-10C TGP)
render_target  = 0                                   -- indicator uses render target 0 -> material "render_target_1"
indicator_type = indicator_types.COMMON
page_subsets   = { LockOn_Options.script_path .. "MAVCAM/page.lua" }
pages          = { { 1 } }
init_pageID    = 1

camera = {
    pos       = { MAV_CAM.x, MAV_CAM.y, MAV_CAM.z },
    elevation = MAV_CAM.el,
    fov       = MAV_CAM.fov,
}
update_screenspace_diplacement(1, false, 0)

if log and log.write then pcall(log.write, "F20A.MAVCAM", log.INFO, "camera indicator script loaded (ccGunCamera -> render_target_1)") end
