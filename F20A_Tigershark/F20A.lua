-- F-20A Tigershark — DCS aircraft database definition (0.9.0, standalone)
-- External model Shapes/F20A.edm, cockpit Cockpit/Shape/Cockpit_F20A.edm,
-- flight model bin/F20A_EFM.dll. SFM_Data below is only used by AI / fallback.

local cfg = F20A_CFG
if type(cfg) ~= "table" then
    error("F20A: inline aircraft configuration was not initialized by entry.lua")
end
local model_file = F20A_EXTERNAL_MODEL or cfg.external_model

F20A = {
    Name = cfg.aircraft_id,
    DisplayName = _(cfg.display_name),
    Picture = "F20A.png",
    Rate = 40,
    WorldID = WSTYPE_PLACEHOLDER,
    Shape = model_file,

    shape_table_data = {
        {
            name = model_file,
            file = model_file,
            life = cfg.model_life,
            vis = 3,
            desrt = cfg.destruction_model,
            fire = { 300, 4 },
            username = "F20A",
            index = WSTYPE_PLACEHOLDER,
            classname = "lLandPlane",
            positioning = "BYNORMAL",
        },
        {
            name = cfg.destruction_model,
            file = cfg.destruction_model,
            fire = { 240, 2 },
        },
    },

    -- Damage cells match the collision shells built into Shapes/F20A.edm.
    Damage = {
        [0]  = { critical_damage = 4 },                                -- NOSE_CENTER
        [3]  = { critical_damage = 3 },                                -- COCKPIT
        [9]  = { critical_damage = 6 },                                -- FUSELAGE_LEFT_SIDE
        [10] = { critical_damage = 6 },                                -- FUSELAGE_RIGHT_SIDE
        [11] = { critical_damage = 5 },                                -- ENGINE_L (single F404)
        [35] = { critical_damage = 5, deps_cells = { 23 } },           -- WING_L_IN
        [36] = { critical_damage = 5, deps_cells = { 24 } },           -- WING_R_IN
        [23] = { critical_damage = 3 },                                -- WING_L_OUT
        [24] = { critical_damage = 3 },                                -- WING_R_OUT
        [47] = { critical_damage = 2 },                                -- STABILIZER_L_IN
        [48] = { critical_damage = 2 },                                -- STABILIZER_R_IN
        [55] = { critical_damage = 3 },                                -- TAIL
        [83] = { critical_damage = 2 },                                -- WHEEL_F
        [84] = { critical_damage = 2 },                                -- WHEEL_L
        [85] = { critical_damage = 2 },                                -- WHEEL_R
        cell_indices = {
            NOSE_CENTER = 0, COCKPIT = 3,
            FUSELAGE_LEFT_SIDE = 9, FUSELAGE_RIGHT_SIDE = 10, ENGINE_L = 11,
            WING_L_OUT = 23, WING_R_OUT = 24, WING_L_IN = 35, WING_R_IN = 36,
            STABILIZER_L_IN = 47, STABILIZER_R_IN = 48, TAIL = 55,
            WHEEL_F = 83, WHEEL_L = 84, WHEEL_R = 85,
        },
    },
    DamageParts = {},

    mapclasskey = "P0091000024",
    attribute = {
        wsType_Air,
        wsType_Airplane,
        wsType_Fighter,
        WSTYPE_PLACEHOLDER,
        "Fighters",
        "Refuelable",
    },
    Categories = { "Interceptor" },
    -- Flight model is supplied by bin/F20A_EFM.dll when F20A_CFG.use_efm = true;
    -- SFM_Data below is used by AI and as the fallback.
    Countries = { "USA" },

    -- AN/APG-67 is not in DCS's sensor database; the closest available type
    -- (AN/APG-68, same class of lightweight pulse-Doppler fighter radar) supplies
    -- detection. APG-67 behaviour/modes/displays are in Cockpit/Scripts/RADAR/.
    Sensors = {
        RADAR = "AN/APG-68",
        RWR = "Abstract RWR",
    },
    HumanCockpit = true,
    HumanCockpitPath = F20A_COCKPIT_SCRIPTS,

    -- AN/ARC-164 UHF radio. Mission Editor COMM frequency is in MHz.
    HumanRadio = {
        editable = true,
        frequency = 251.220,
        maxFrequency = 399.999,
        minFrequency = 225.000,
        modulation = 0,
    },

    Tasks = {
        aircraft_task(CAP),
        aircraft_task(Escort),
    },
    DefaultTask = aircraft_task(CAP),

    -- Unarmed for now (no weapons system implemented yet).
    Pylons = {},
    Guns = {},
    stores_number = 0,

    -- Masses/dimensions from Config/aircraft.lua (public F-20A figures).
    M_empty = cfg.empty_mass,
    M_nominal = cfg.nominal_mass,
    M_max = cfg.max_mass,
    M_fuel_max = cfg.max_fuel_mass,
    M_fuel = cfg.max_fuel_mass,
    H_max = cfg.max_altitude,
    wing_area = cfg.wing_area,
    wing_span = cfg.wing_span,
    length = cfg.length,
    height = cfg.height,
    EmptyWeight = cfg.empty_mass,
    MaxTakeOffWeight = cfg.max_mass,
    MaxFuelWeight = cfg.max_fuel_mass,
    MaxSpeed = 2120,
    MaxHeight = cfg.max_altitude,
    RCS = 3,
    IR_emission_coeff = 0.4,
    IR_emission_coeff_ab = 2,
    detection_range_max = 60,
    average_fuel_consumption = 0.06,
    bigParkingRamp = false,
    stores_number = 0,
    fires_pos = {
        { -1.801, -0.633, 0 },
        [8] = { -5.922, -0.084, 0.226 },
        [9] = { -5.922, -0.084, -0.226 },
        [10] = { -0.088, 0.55, 0 },
        [11] = { -0.023, -0.61, 0 },
    },
    crew_members = {
        {
            canopy_pos = { 1.00, 0.70, 0 },
            drop_canopy_name = 43,
            ejection_seat_name = 17,
            pos = { 2.20, 0.40, 0 },
            role = "pilot",
            role_display_name = "Pilot",
        },
    },
    engines_nozzles = {
        { azimuth = 0, diameter = 0.75, elevation = 0, exhaust_length_ab = 5.5, exhaust_length_ab_K = 0.76, pos = { -6.92, 0.12, 0 }, smokiness_level = 0.08 },
    },
    chaff_flare_dispenser = {
        { dir = { 0, -1, 0 }, pos = { -1.3, -0.506, -0.496 } },
    },

    engines_count = cfg.engines_count,
    has_afteburner = true,
    has_speedbrake = true,
    has_differential_brake = true,
    thrust_sum_max = cfg.thrust_sum_max,
    thrust_sum_ab = cfg.thrust_sum_ab,

    V_opt = 174,
    V_take_off = 65,
    V_land = 68,
    V_max_sea_level = 374,
    V_max_h = 590,
    Mach_max = cfg.max_mach,
    Ny_min = -2,
    Ny_max = 9.0,
    Ny_max_e = 9.0,
    AOA_take_off = 0.17,

    -- Standard Flight Model (SFM) table: used by AI aircraft and when use_efm = false.
    SFM_Data = {
        aerodynamics = {
            Cy0 = 0,
            Czbe = -0.016,
            Mzalfa = 4.355,
            Mzalfadt = 0.8,
            cx_brk = 0.06,
            cx_flap = 0.05,
            cx_gear = 0.0268,
            cy_flap = 0.52,
            kjx = 2.75,
            kjz = 0.00125,
            table_data = {
                { 0.00, 0.017, 0.070, 0.100, 0.0001, 0.50, 30.0, 1.20 },
                { 0.20, 0.017, 0.070, 0.100, 0.0001, 1.50, 30.0, 1.20 },
                { 0.40, 0.017, 0.070, 0.100, 0.0001, 2.50, 30.0, 1.20 },
                { 0.60, 0.017, 0.073, 0.100, 0.0001, 3.50, 30.0, 1.20 },
                { 0.70, 0.017, 0.076, 0.100, 0.0001, 3.50, 28.6667, 1.18 },
                { 0.80, 0.017, 0.079, 0.100, 0.0001, 3.50, 27.3333, 1.16 },
                { 0.90, 0.020, 0.083, 0.140, 0.0001, 3.50, 26.0000, 1.14 },
                { 1.00, 0.030, 0.085, 0.160, 0.0001, 3.50, 24.6667, 1.12 },
                { 1.05, 0.036, 0.0855, 0.180, 0.0001, 3.50, 24.0000, 1.11 },
                { 1.10, 0.042, 0.086, 0.200, 0.0001, 3.15, 18.0000, 1.10 },
                { 1.20, 0.043, 0.083, 0.230, 0.0001, 2.45, 17.0000, 1.05 },
                { 1.30, 0.042, 0.077, 0.250, 0.0001, 1.75, 16.0000, 1.00 },
                { 1.50, 0.040, 0.062, 0.300, 0.0001, 1.50, 13.0000, 0.90 },
                { 1.70, 0.03667, 0.05133, 0.348, 0.0001, 0.90, 12.0000, 0.70 },
                { 1.80, 0.035, 0.046, 0.372, 0.0001, 0.86, 11.4000, 0.64 },
                { 2.00, 0.032, 0.039, 0.420, 0.00001, 0.78, 10.2000, 0.52 },
                { 2.20, 0.032, 0.034, 0.458, 0.00001, 0.70, 9.0000, 0.40 },
                { 2.50, 0.030, 0.033, 0.515, 0.00001, 0.70, 9.0000, 0.40 },
                { 3.00, 0.030, 0.033, 0.610, 0.00001, 0.70, 9.0000, 0.40 },
                { 3.90, 0.030, 0.033, 0.610, 0.00001, 0.70, 9.0000, 0.40 },
            },
        },
        engine = {
            ForsRUD = 0.91,
            MaksRUD = 0.85,
            MaxRUD = 1,
            MinRUD = 0,
            Nmg = 50,
            Shutdown_Duration = 20,
            Startup_Duration = 30,
            cefor = 2.56,
            cemax = 1.24,
            dcx_eng = 0.0144,
            dpdh_f = 2950,
            dpdh_m = 1650,
            hMaxEng = 19,
            table_data = {
                { 0.0, 28311.1, 44492.0 },
                { 0.2, 26133.3, 41016.1 },
                { 0.4, 25044.4, 39800.0 },
                { 0.6, 24500.0, 40600.0 },
                { 0.7, 24500.0, 41500.0 },
                { 0.8, 24500.0, 42700.0 },
                { 0.9, 25044.4, 45200.0 },
                { 1.0, 25316.7, 49400.0 },
                { 1.1, 25588.9, 54500.0 },
                { 1.2, 26133.3, 56500.0 },
                { 1.3, 26677.8, 58200.0 },
                { 1.5, 28311.1, 62400.0 },
                { 1.8, 30488.9, 62000.0 },
                { 2.0, 31577.8, 56500.0 },
                { 2.2, 31033.3, 55700.0 },
                { 2.5, 29944.4, 53000.0 },
                { 3.0, 27222.2, 55000.0 },
            },
            type = "TurboJet",
        },
    },
}

add_aircraft(F20A)
