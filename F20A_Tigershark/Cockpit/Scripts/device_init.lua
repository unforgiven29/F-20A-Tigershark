-- F-20A cockpit devices. Self-contained: does not use any F-5E FC files.
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.common_script_path .. "tools.lua")

MainPanel = { "ccMainPanel", LockOn_Options.script_path .. "mainpanel_init.lua" }

layoutGeometry = {}

creators = {}
creators[devices.INSTRUMENTS] = { "avLuaDevice", LockOn_Options.script_path .. "instruments.lua" }
-- AN/APG-67 = devices.RADAR_CTL, an avLuaDevice (RADAR/apg67_ctl.lua): own scan, detection (radar equation,
-- RCS, clutter notch, terrain masking), modes, tracking and displays. World data come from the Export-side
-- feed Scripts/F20A_RadarExport.lua. devices.RADAR (avSimpleRadar) is kept only as (1) the fallback contact
-- source when a server disables world-object export and (2) the illuminator DCS needs to guide semi-active
-- missiles (AIM-7) - DCS does not guide a Sparrow from a Lua-only track.
creators[devices.RADAR]       = { "avSimpleRadar", LockOn_Options.script_path .. "RADAR/apg67.lua" }
creators[devices.CLICK]       = { "avLuaDevice", LockOn_Options.script_path .. "clickable_dev.lua" }
creators[devices.RADAR_CTL]   = { "avLuaDevice", LockOn_Options.script_path .. "RADAR/apg67_ctl.lua" }
creators[devices.WEAPONS]     = { "avSimpleWeaponSystem", LockOn_Options.script_path .. "Systems/weapons.lua" }
creators[devices.RWR]         = { "avLuaDevice", LockOn_Options.script_path .. "Systems/alr46.lua" }
creators[devices.RADAR_AG]    = { "avLuaDevice", LockOn_Options.script_path .. "RADAR/apg67_ag.lua" }
creators[devices.DDI]         = { "avLuaDevice", LockOn_Options.script_path .. "Systems/ddi.lua" }
creators[devices.MAV]         = { "avLuaDevice", LockOn_Options.script_path .. "Systems/maverick.lua" }
creators[devices.RWR_SRC]     = { "avSimpleRWR", LockOn_Options.script_path .. "Systems/rwr_src.lua" }   -- ALR-46 default source
creators[devices.ELEC_ED]     = { "avSimpleElectricSystem", LockOn_Options.script_path .. "Systems/elec_ed.lua" }   -- power for ED devices

-- HUD symbology is drawn on the combiner using the PNT_HUD_* connectors in Cockpit_F20A.edm
materials = {}
materials["HUD_GREEN"]  = { 40, 255, 110, 255 }
materials["HUD_CLEAR"]  = { 0, 0, 0, 0 }
-- MFD colours
-- DDI colours: the F-20A DDIs are monochrome green CRTs (F/A-18-derived DDI, NTM 1F-20A-1 fig 1-3);
-- every MFD material is a shade of green. "WHITE"/"YELLOW" = high-intensity green (cursors, boxes),
-- "SKY"/"GROUND" = low-intensity green fills.
materials["MFD_BG"]     = { 2, 8, 4, 255 }
materials["MFD_GREEN"]  = { 60, 255, 120, 255 }
materials["MFD_WHITE"]  = { 60, 255, 120, 255 }    -- same as MFD_GREEN: one colour / brightness for all symbology
materials["MFD_YELLOW"] = { 60, 255, 120, 255 }
materials["MFD_DIM"]    = { 25, 110, 55, 255 }    -- radar target history (reduced intensity)
-- A/G radar video intensity levels (RADAR/apg67_ag.lua, 3 levels above the background)
materials["MFD_VID1"]   = { 12, 60, 28, 255 }
materials["MFD_VID2"]   = { 30, 140, 66, 255 }
materials["MFD_VID3"]   = { 70, 235, 120, 255 }
materials["MFD_SKY"]    = { 10, 45, 22, 255 }
materials["MFD_GROUND"] = { 4, 22, 10, 255 }
textures = {}
-- soft gaussian dot for radar / Maverick video (Cockpit/Textures/f20_video_dot.tga): overlapping dots with
-- per-dot opacity give continuous, non-blocky sensor video
textures["MFD_VIDEO"] = { LockOn_Options.script_path .. "../Textures/f20_video_dot.tga", { 80, 255, 130, 255 } }
fonts = {}

indicators = {}
indicators[#indicators + 1] = { "ccIndicator", LockOn_Options.script_path .. "HUD/init.lua", nil,
    { { "PNT_HUD_CENTER", "PNT_HUD_DOWN", "PNT_HUD_RIGHT" } } }
-- two multifunction displays (left: primary flight display, right: HSI / engine)
indicators[#indicators + 1] = { "ccIndicator", LockOn_Options.script_path .. "MFD/init_left.lua", nil,
    { { "PNT_MFD_L_CENTER", "PNT_MFD_L_DOWN", "PNT_MFD_L_RIGHT" } } }
indicators[#indicators + 1] = { "ccIndicator", LockOn_Options.script_path .. "MFD/init_right.lua", nil,
    { { "PNT_MFD_R_CENTER", "PNT_MFD_R_DOWN", "PNT_MFD_R_RIGHT" } } }
-- panel digital readouts (engine windows, fuel totalizer, altimeter counter, clock, data control)
indicators[#indicators + 1] = { "ccIndicator", LockOn_Options.script_path .. "PANEL/init.lua", nil,
    { { "PNT_PNL_CENTER", "PNT_PNL_DOWN", "PNT_PNL_RIGHT" } } }

-- AN/ALR-46 azimuth indicator (round scope). Connectors PNT_RWR_CENTER / _DOWN / _RIGHT must exist in
-- Cockpit_F20A.edm (Shapes/source/build_native_cockpit.py plane("RWR", ...)); until then nothing is drawn.
indicators[#indicators + 1] = { "ccIndicator", LockOn_Options.script_path .. "RWR/init.lua", nil,
    { { "PNT_RWR_CENTER", "PNT_RWR_DOWN", "PNT_RWR_RIGHT" } } }

-- Maverick seeker camera (DCS's generic camera-to-texture indicator, as used by the F-86F gun camera): renders the world
-- from the nose into render_target_1; MFD/pg_mav.lua shows it on the MAV display.
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
if MAV_USE_CAMERA then
    indicators[#indicators + 1] = { "ccGunCamera", LockOn_Options.script_path .. "MAVCAM/init.lua", { {} } }
end

attributes = {}
