-- F-20A Tigershark — 0.9.0: standalone aircraft (own EDM models, cockpit and C++ EFM)
-- Fully standalone: own external model, cockpit model/scripts and flight model.
-- No F-5E / F-5E FC module files are referenced.

local self_ID = "F20A_Tigershark"
local aircraft_ID = "F20A"
local COCKPIT_SCRIPTS = current_mod_path .. "/Cockpit/Scripts/"

-- Load the module-owned, plain Lua aircraft config (no lfs/io/os dependency).
dofile(current_mod_path .. "/Config/aircraft.lua")
F20A_EXTERNAL_MODEL = F20A_CFG.external_model
F20A_COCKPIT_SCRIPTS = COCKPIT_SCRIPTS

-- Plugin collection fields used by this module are declared as tables.
-- Options is omitted because no custom special-options panel is implemented.
declare_plugin(self_ID, {
    installed = true,
    dirName = current_mod_path,
    displayName = _("F-20A Tigershark"),
    fileMenuName = _("F-20A Tigershark"),
    update_id = self_ID,
    developerName = "F-20A Community Project",
    version = "0.9.0",
    state = "installed",
    info = _("Northrop F-20A Tigershark: standalone community aircraft with its own external model, cockpit, HUD and External Flight Model (single F404-GE-100). No other module required."),
    encyclopedia_path = current_mod_path .. "/Encyclopedia",
    binaries = { "F20A_EFM" },
    Skins = {
        {
            name = _("F-20A Tigershark"),
            dir = "Skins/1",
        },
    },
    Missions = {
        {
            name = _("F-20A Tigershark"),
            dir = "Missions",
        },
    },
    LogBook = {
        {
            name = _("F-20A Tigershark"),
            type = aircraft_ID,
        },
    },
    InputProfiles = {
        [aircraft_ID] = current_mod_path .. "/Input",
    },
    -- No Options property: this module has no special-options panel yet.
    -- An empty Options array is not a valid configured options entry in DCS.
    preload_resources = {
        textures = {},
        models = {},
        fonts = {},
        explosions = {},
    },
})

-- Resource mounts (all inside this mod folder).
mount_vfs_texture_path(current_mod_path .. "/Skins/1/ME")
mount_vfs_model_path(current_mod_path .. "/Shapes")
mount_vfs_model_path(current_mod_path .. "/Cockpit/Shape")
mount_vfs_texture_path(current_mod_path .. "/Textures")
mount_vfs_liveries_path(current_mod_path .. "/Liveries")
mount_vfs_sound_path(current_mod_path .. "/Sounds")
-- Sound mounting is intentionally omitted until real DCS sound definitions exist.

-- Custom External Flight Model. [2] is the DLL name in <mod>/bin (no extension).
-- Set F20A_CFG.use_efm = false to fall back to the SFM_Data in F20A.lua.
if F20A_CFG.use_efm then
    dofile(current_mod_path .. "/Config/Suspension.lua")
    local F20A_FM = {
        [1] = self_ID,
        [2] = "F20A_EFM",
        center_of_mass = { 0.0, 0.0, 0.0 },
        -- { Ixx roll, Iyy yaw, Izz pitch, Ixy } kg*m^2. ESTIMATE, low confidence: no published
        -- F-20 inertia data. Keep in sync with EFM/test/dyn_check.cpp. See Docs/FM_AUDIT.md.
        moment_of_inertia = { 5500.0, 62000.0, 58000.0, 0.0 },
        suspension = suspension,
    }
    make_flyable(aircraft_ID, COCKPIT_SCRIPTS, F20A_FM, current_mod_path .. "/comm.lua")
else
    make_flyable(aircraft_ID, COCKPIT_SCRIPTS, nil, current_mod_path .. "/comm.lua")
end

dofile(current_mod_path .. "/Weapons/F20A_Weapons.lua")
dofile(current_mod_path .. "/F20A.lua")
dofile(current_mod_path .. "/UnitPayloads/F20A.lua")
dofile(current_mod_path .. "/Views.lua")
make_view_settings(aircraft_ID, ViewSettings, SnapViews)

plugin_done()

-- APG-67 radar world feed: install / refresh Scripts\F20A_RadarExport.lua in Saved Games. The plugin environment
-- has no pcall (an error here used to abort the whole entry.lua before plugin_done), so this runs last and only
-- where the functions it needs exist; otherwise use Scripts\INSTALL_RADAR_FEED.bat.
if pcall and io and lfs then pcall(dofile, current_mod_path .. "/Scripts/install_radar_export.lua") end
