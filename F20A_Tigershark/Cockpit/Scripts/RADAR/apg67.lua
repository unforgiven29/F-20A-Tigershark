-- AN/APG-67 antenna / detection: ED's C++ avSimpleRadar class.
-- Power is commanded by RADAR/apg67_ctl.lua through the APG67_POWER parameter.
-- Coverage per the APG-67 data: +/-60 deg azimuth, 4-bar elevation scan,
-- 80 nm instrumented range (fighter-size detection > 40 nm comes from the
-- sensor type declared in F20A.lua).
dofile(LockOn_Options.script_path .. "devices.lua")

update_time_step = 0.05
device_timer_dt = 0.05

local RADAR = GetSelf()
make_default_activity(update_time_step)

range_scale = 148160.0            -- 80 nm
TDC_range_carret_size = 0
render_debug_info = false

perfomance = {
    roll_compensation_limits  = { math.rad(-180.0), math.rad(180.0) },
    pitch_compensation_limits = { math.rad(-60.0), math.rad(60.0) },
    tracking_azimuth          = { -math.rad(60), math.rad(60) },
    tracking_elevation        = { -math.rad(60), math.rad(60) },
    scan_volume_azimuth       = math.rad(120),       -- +/-60 deg
    scan_volume_elevation     = math.rad(10),        -- 4 bars
    scan_beam                 = math.rad(3.5),
    scan_speed                = math.rad(60),
    max_available_distance    = 148160.0,            -- 80 nm instrumented
    ground_clutter = {
        sea          = { 0, 0, 0 },
        land         = { 0, 3, 3 },
        artificial   = { 1, 5, 5 },
        rays_density = 0.05,
        max_distance = 40000,
    },
}

local power = get_param_handle("APG67_POWER")

function update()
    RADAR:set_power(power:get() > 0.5)
end

need_to_be_closed = false
