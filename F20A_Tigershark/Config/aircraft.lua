-- F-20A Tigershark configuration (0.8.0)
F20A_CFG = {
    aircraft_id = "F20A",
    display_name = "F-20A Tigershark",

    -- Flight model: true = custom EFM (bin/F20A_EFM.dll), false = legacy SFM table
    use_efm = true,

    -- External model: Shapes/F20A.edm (built by Shapes/source/build_exterior.py)
    external_model = "F20A",
    destruction_model = "Fighter-2-crush",   -- generic DCS wreck shape
    model_life = 16,

    -- Public F-20A figures
    empty_mass = 5089,
    nominal_mass = 8167,       -- 18,005 lb clean take-off (Northrop)
    max_mass = 12474,
    max_fuel_mass = 2291,      -- 5,050 lb internal (Northrop)
    max_altitude = 16673,      -- 54,700 ft combat ceiling
    wing_area = 18.6,
    wing_span = 8.13,
    length = 14.17,
    height = 4.22,
    engines_count = 1,          -- single General Electric F404-GE-100
    thrust_sum_max = 4810,      -- kgf dry (~47.2 kN, ~10,600 lbf; matches EFM T_MIL_SLS)
    thrust_sum_ab = 7710,       -- kgf wet (~75.6 kN, 17,000 lbf; matches EFM T_AB_SLS)
    max_mach = 2.0,
}
