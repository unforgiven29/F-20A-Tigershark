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
        aircraft_task(FighterSweep),
        aircraft_task(Intercept),
        aircraft_task(CAS),
        aircraft_task(GroundAttack),
        aircraft_task(PinpointStrike),
        aircraft_task(AntishipStrike),
    },
    DefaultTask = aircraft_task(CAP),

    -- Mission Editor failures (handled in EFM/src/F20A_Systems.h systems_failure)
    Failures = {
        { id = "MAIN_GEN", label = _("Main generator"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "MAIN_GEN_TRIP", label = _("Main generator trip (resettable)"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "BACKUP_GEN", label = _("Backup generator"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "TR_1", label = _("Transformer-rectifier 1"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "TR_2", label = _("Transformer-rectifier 2"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "MAIN_BATT", label = _("Main battery"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "STATIC_INVERTER", label = _("Static inverter"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "FC_HYD_PUMP", label = _("Flight control hydraulic pump"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "UTIL_HYD_PUMP", label = _("Utility hydraulic pump"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "FC_HYD_LEAK", label = _("Flight control hydraulic leak"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "UTIL_HYD_LEAK", label = _("Utility hydraulic leak"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "EMER_HYD_PUMP", label = _("Emergency hydraulic pump"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "PITCH_CAS", label = _("Pitch CAS"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "ROLL_CAS", label = _("Roll CAS"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "YAW_CAS", label = _("Yaw CAS"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "RADAR", label = _("AN/APG-67 radar"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "RWR", label = _("AN/ALR-46 RWR"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "ENGINE_FLAMEOUT", label = _("Engine flameout"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "GEAR_JAM", label = _("Landing gear jam"), enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
    },

    -- ---------------------------------------------------------------- stores
    -- NTM 1F-20A-1 p 1-2: "Seven external stores stations are provided, five pylon and two wingtip."
    -- Station numbering (left to right): 1 L wingtip, 2 L outboard, 3 L inboard, 4 centreline,
    -- 5 R inboard, 6 R outboard, 7 R wingtip.  Store/station assignments:
    --   manual   : AIM-9 on the wingtips; Mk-82 (82GP) outboard; 260 gal tanks inboard; 275 gal tank or
    --              Mk-84 (84GP) on the centreline; two guns (fig 1-61, fig 1-12, p 1-25).
    --   secondary: AIM-7 Sparrow and AGM-65 Maverick on the underwing pylons (Northrop marketing / reference works; the
    --              1984 flight-test manual's A/A weapon select covers only gun and AIM-9).
    --   F-5E wing: other F-5-qualified bombs/rockets on the same wing stations.
    --   LGBs     : GBU-10 / -12 / -16 - the F-20 has no designator: guided by a JTAC / buddy laser (code 1688).
    --   WHAT-IF  : AGM-84D Harpoon on the inboard / centreline stations (not an F-20 store; included on request).
    -- Store positions (X fwd, Y up, Z right, m) follow the F-5E wing stations, which the F-20 shares,
    -- shifted to this model's wing; check in game and adjust if a store floats or clips.
    Pylons = {
        pylon(1, 0, -1.35, -0.22, -3.98, { use_full_connector_position = false, DisplayName = "1" }, {
            { CLSID = "{AIM-9L}" },
            { CLSID = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },   -- AIM-9P
            { CLSID = "{AIM-9P5}" },
            { CLSID = "{AIM-9P3}" },
            { CLSID = "{AIM-9J}" },
            { CLSID = "{AIM-9B}" },
            { CLSID = "{AIS_ASQ_T50}" },
            { CLSID = "{C8E06185-7CD6-4C90-959F-044679E90751}" },   -- AIM-120B (brochure "growth BVR missile", option)
            { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },   -- AIM-120C
        }),
        pylon(2, 0, -1.40, -0.80, -3.13, { use_full_connector_position = false, DisplayName = "2" }, {
            { CLSID = "LAU_117_AGM_65A" },                         -- AGM-65A (TV) on LAU-117 (secondary source)
            { CLSID = "LAU_117_AGM_65B" },                         -- AGM-65B (TV, scene magnification)
            { CLSID = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },   -- AGM-65D (IIR) on LAU-117
            { CLSID = "{90321C8E-7ED1-47D4-A160-E074D5ABD902}" },   -- Mk-81
            { CLSID = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}" },   -- Mk-20 Rockeye
            { CLSID = "{3DFB7321-AB0E-11d7-9897-000476191836}" },   -- LAU-61 Hydra
            { CLSID = "LAU3_HE151" },
            { CLSID = "LAU3_HE5" },
            { CLSID = "LAU3_WP156" },
            { CLSID = "{LAU-115 - AIM-7M}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{LAU-115 - AIM-7F}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}" },   -- Mk-82
            { CLSID = "{Mk82SNAKEYE}" },
            { CLSID = "{CBU-52B}" },
            { CLSID = "{FC85D2ED-501A-48ce-9863-49D468DDD5FC}" },
            { CLSID = "{174C6E6D-0C3D-42ff-BCB3-0853CB371F5C}" },
            { CLSID = "{65396399-9F5C-4ec3-A7D2-5A8F4C1D90C4}" },
            { CLSID = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}" },
            { CLSID = "{4F977A2A-CD25-44df-90EF-164BFA2AE72F}" },
            { CLSID = "{1F7136CB-8120-4e77-B97B-945FF01FB67C}" },
            { CLSID = "{647C5F26-BDD1-41e6-A371-8DE1E4CC0E94}" },
            { CLSID = "{0877B74B-5A00-4e61-BA8A-A56450BA9E27}" },
            { CLSID = "{LAU68_FFAR_MK1HE}" },
            { CLSID = "{LAU68_FFAR_MK5HEAT}" },
            { CLSID = "{LAU68_FFAR_WP156}" },
            { CLSID = "{LAU3_FFAR_MK1HE}" },
            { CLSID = "{LAU3_FFAR_MK5HEAT}" },
            { CLSID = "{LAU3_FFAR_WP156}" },
            { CLSID = "{BDU-33}" },
            { CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}" },   -- GBU-12 (LGB, F-5E-qualified class; needs off-board laser designation)
            { CLSID = "{LAU-7 - AIM-9L}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{LAU-7 - AIM-9P}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "LAU-105_2*AIM-9L" },                         -- twin AIM-9 (brochure "or" two dots, option)
            { CLSID = "LAU-105_2*AIM-9P5" },
            { CLSID = "{C8E06185-7CD6-4C90-959F-044679E90751}" },   -- AIM-120B, single rack (no LAU-115)
            { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },   -- AIM-120C, single rack (no LAU-115)
            { CLSID = "{00F5DAC4-0466-4122-998F-B1A298E34113}" },   -- M-117
            { CLSID = "{CAE48299-A294-4bad-8EE6-89EFC5DCDF00}" },   -- SUU-25 flare dispenser
            { CLSID = "{AGM_84D}" },                                -- antiship missile (brochure outboard; WHAT-IF in DCS)
        }),
        pylon(3, 0, -1.40, -0.86, -2.33, { use_full_connector_position = false, DisplayName = "3" }, {
            { CLSID = "LAU_117_AGM_65A" },                         -- AGM-65A (TV) on LAU-117 (secondary source)
            { CLSID = "LAU_117_AGM_65B" },                         -- AGM-65B (TV, scene magnification)
            { CLSID = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },   -- AGM-65D (IIR) on LAU-117
            { CLSID = "{90321C8E-7ED1-47D4-A160-E074D5ABD902}" },   -- Mk-81
            { CLSID = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}" },   -- Mk-20 Rockeye
            { CLSID = "{3DFB7321-AB0E-11d7-9897-000476191836}" },   -- LAU-61 Hydra
            { CLSID = "LAU3_HE151" },
            { CLSID = "LAU3_HE5" },
            { CLSID = "LAU3_WP156" },
            { CLSID = "{F20A_PTB_260}" },                           -- 260 gal (manual fig 1-12)
            { CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}" },   -- Mk-82
            { CLSID = "{Mk82SNAKEYE}" },
            { CLSID = "{7A44FF09-527C-4B7E-B42B-3F111CFE50FB}" },   -- Mk-83
            { CLSID = "{0D33DDAE-524F-4A4E-B5B8-621754FE3ADE}" },
            { CLSID = "{CBU-52B}" },
            { CLSID = "{FC85D2ED-501A-48ce-9863-49D468DDD5FC}" },
            { CLSID = "{174C6E6D-0C3D-42ff-BCB3-0853CB371F5C}" },
            { CLSID = "{65396399-9F5C-4ec3-A7D2-5A8F4C1D90C4}" },
            { CLSID = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}" },
            { CLSID = "{4F977A2A-CD25-44df-90EF-164BFA2AE72F}" },
            { CLSID = "{1F7136CB-8120-4e77-B97B-945FF01FB67C}" },
            { CLSID = "{647C5F26-BDD1-41e6-A371-8DE1E4CC0E94}" },
            { CLSID = "{0877B74B-5A00-4e61-BA8A-A56450BA9E27}" },
            { CLSID = "{LAU68_FFAR_MK1HE}" },
            { CLSID = "{LAU3_FFAR_MK1HE}" },
            { CLSID = "{BDU-33}" },
            { CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}" },   -- GBU-12 (LGB, F-5E-qualified class; needs off-board laser designation)
            { CLSID = "{AGM_84D}" },                                  -- AGM-84D Harpoon (WHAT-IF: not in the 1984 manual or any F-20 integration record)
            { CLSID = "{AB8B8299-F1CC-4359-89B5-2172E0CF4A5A}" },   -- Mk-84 (brochure inboard)
            { CLSID = "{00F5DAC4-0466-4122-998F-B1A298E34113}" },   -- M-117
            { CLSID = "{PTB-150GAL}" },                             -- 150 gal tank
            { CLSID = "{0395076D-2F77-4420-9D33-087A4398130B}" },   -- 275 gal tank
            { CLSID = "{GPU_5_POD}" },                              -- 30 mm gun pod (option)
        }),
        pylon(4, 0, -0.30, -0.95, 0.0, { use_full_connector_position = false, DisplayName = "4" }, {
            { CLSID = "{90321C8E-7ED1-47D4-A160-E074D5ABD902}" },   -- Mk-81
            { CLSID = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}" },   -- Mk-20 Rockeye
            { CLSID = "{0395076D-2F77-4420-9D33-087A4398130B}" },   -- 275 gal (manual fig 1-12)
            { CLSID = "{AB8B8299-F1CC-4359-89B5-2172E0CF4A5A}" },   -- Mk-84 (manual "84GP")
            { CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}" },   -- Mk-82
            { CLSID = "{Mk82SNAKEYE}" },
            { CLSID = "{7A44FF09-527C-4B7E-B42B-3F111CFE50FB}" },   -- Mk-83
            { CLSID = "{00F5DAC4-0466-4122-998F-B1A298E34113}" },
            { CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}" },
            { CLSID = "{0D33DDAE-524F-4A4E-B5B8-621754FE3ADE}" },
            { CLSID = "{51F9AAE5-964F-4D21-83FB-502E3BFE5F8A}" },
            { CLSID = "{MER-5E_MK82x5}" },
            { CLSID = "{MER-5E_Mk82SNAKEYEx5}" },
            { CLSID = "{CBU-52B}" },
            { CLSID = "{BDU-33}" },
            { CLSID = "{AGM_84D}" },                                  -- AGM-84D Harpoon (WHAT-IF: not in the 1984 manual or any F-20 integration record)
            { CLSID = "{PTB-150GAL}" },                             -- 150 gal tank
            { CLSID = "{34759BBC-AF1E-4AEE-A581-498FF7A6EBCE}" },   -- GBU-24 (LGB "FF large": centreline only)
            { CLSID = "{GPU_5_POD}" },                              -- 30 mm gun pod (option)
        }),
        pylon(5, 0, -1.40, -0.86, 2.33, { use_full_connector_position = false, DisplayName = "5" }, {
            { CLSID = "LAU_117_AGM_65A" },                         -- AGM-65A (TV) on LAU-117 (secondary source)
            { CLSID = "LAU_117_AGM_65B" },                         -- AGM-65B (TV, scene magnification)
            { CLSID = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },   -- AGM-65D (IIR) on LAU-117
            { CLSID = "{90321C8E-7ED1-47D4-A160-E074D5ABD902}" },   -- Mk-81
            { CLSID = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}" },   -- Mk-20 Rockeye
            { CLSID = "{3DFB7321-AB0E-11d7-9897-000476191836}" },   -- LAU-61 Hydra
            { CLSID = "LAU3_HE151" },
            { CLSID = "LAU3_HE5" },
            { CLSID = "LAU3_WP156" },
            { CLSID = "{F20A_PTB_260}" },                           -- 260 gal (manual fig 1-12)
            { CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}" },   -- Mk-82
            { CLSID = "{Mk82SNAKEYE}" },
            { CLSID = "{7A44FF09-527C-4B7E-B42B-3F111CFE50FB}" },   -- Mk-83
            { CLSID = "{0D33DDAE-524F-4A4E-B5B8-621754FE3ADE}" },
            { CLSID = "{CBU-52B}" },
            { CLSID = "{FC85D2ED-501A-48ce-9863-49D468DDD5FC}" },
            { CLSID = "{174C6E6D-0C3D-42ff-BCB3-0853CB371F5C}" },
            { CLSID = "{65396399-9F5C-4ec3-A7D2-5A8F4C1D90C4}" },
            { CLSID = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}" },
            { CLSID = "{4F977A2A-CD25-44df-90EF-164BFA2AE72F}" },
            { CLSID = "{1F7136CB-8120-4e77-B97B-945FF01FB67C}" },
            { CLSID = "{647C5F26-BDD1-41e6-A371-8DE1E4CC0E94}" },
            { CLSID = "{0877B74B-5A00-4e61-BA8A-A56450BA9E27}" },
            { CLSID = "{LAU68_FFAR_MK1HE}" },
            { CLSID = "{LAU3_FFAR_MK1HE}" },
            { CLSID = "{BDU-33}" },
            { CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}" },   -- GBU-12 (LGB, F-5E-qualified class; needs off-board laser designation)
            { CLSID = "{AGM_84D}" },                                  -- AGM-84D Harpoon (WHAT-IF: not in the 1984 manual or any F-20 integration record)
            { CLSID = "{AB8B8299-F1CC-4359-89B5-2172E0CF4A5A}" },   -- Mk-84 (brochure inboard)
            { CLSID = "{00F5DAC4-0466-4122-998F-B1A298E34113}" },   -- M-117
            { CLSID = "{PTB-150GAL}" },                             -- 150 gal tank
            { CLSID = "{0395076D-2F77-4420-9D33-087A4398130B}" },   -- 275 gal tank
            { CLSID = "{GPU_5_POD}" },                              -- 30 mm gun pod (option)
        }),
        pylon(6, 0, -1.40, -0.80, 3.13, { use_full_connector_position = false, DisplayName = "6" }, {
            { CLSID = "LAU_117_AGM_65A" },                         -- AGM-65A (TV) on LAU-117 (secondary source)
            { CLSID = "LAU_117_AGM_65B" },                         -- AGM-65B (TV, scene magnification)
            { CLSID = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },   -- AGM-65D (IIR) on LAU-117
            { CLSID = "{90321C8E-7ED1-47D4-A160-E074D5ABD902}" },   -- Mk-81
            { CLSID = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}" },   -- Mk-20 Rockeye
            { CLSID = "{3DFB7321-AB0E-11d7-9897-000476191836}" },   -- LAU-61 Hydra
            { CLSID = "LAU3_HE151" },
            { CLSID = "LAU3_HE5" },
            { CLSID = "LAU3_WP156" },
            { CLSID = "{LAU-115 - AIM-7M}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{LAU-115 - AIM-7F}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}" },   -- Mk-82
            { CLSID = "{Mk82SNAKEYE}" },
            { CLSID = "{CBU-52B}" },
            { CLSID = "{FC85D2ED-501A-48ce-9863-49D468DDD5FC}" },
            { CLSID = "{174C6E6D-0C3D-42ff-BCB3-0853CB371F5C}" },
            { CLSID = "{65396399-9F5C-4ec3-A7D2-5A8F4C1D90C4}" },
            { CLSID = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}" },
            { CLSID = "{4F977A2A-CD25-44df-90EF-164BFA2AE72F}" },
            { CLSID = "{1F7136CB-8120-4e77-B97B-945FF01FB67C}" },
            { CLSID = "{647C5F26-BDD1-41e6-A371-8DE1E4CC0E94}" },
            { CLSID = "{0877B74B-5A00-4e61-BA8A-A56450BA9E27}" },
            { CLSID = "{LAU68_FFAR_MK1HE}" },
            { CLSID = "{LAU68_FFAR_MK5HEAT}" },
            { CLSID = "{LAU68_FFAR_WP156}" },
            { CLSID = "{LAU3_FFAR_MK1HE}" },
            { CLSID = "{LAU3_FFAR_MK5HEAT}" },
            { CLSID = "{LAU3_FFAR_WP156}" },
            { CLSID = "{BDU-33}" },
            { CLSID = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}" },   -- GBU-12 (LGB, F-5E-qualified class; needs off-board laser designation)
            { CLSID = "{LAU-7 - AIM-9L}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "{LAU-7 - AIM-9P}" },   -- on its launcher (LAU-7 rail / LAU-115 pylon adapter)
            { CLSID = "LAU-105_2*AIM-9L" },                         -- twin AIM-9 (brochure "or" two dots, option)
            { CLSID = "LAU-105_2*AIM-9P5" },
            { CLSID = "{C8E06185-7CD6-4C90-959F-044679E90751}" },   -- AIM-120B, single rack (no LAU-115)
            { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },   -- AIM-120C, single rack (no LAU-115)
            { CLSID = "{00F5DAC4-0466-4122-998F-B1A298E34113}" },   -- M-117
            { CLSID = "{CAE48299-A294-4bad-8EE6-89EFC5DCDF00}" },   -- SUU-25 flare dispenser
            { CLSID = "{AGM_84D}" },                                -- antiship missile (brochure outboard; WHAT-IF in DCS)
        }),
        pylon(7, 0, -1.35, -0.22, 3.98, { use_full_connector_position = false, DisplayName = "7" }, {
            { CLSID = "{AIM-9L}" },
            { CLSID = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },   -- AIM-9P
            { CLSID = "{AIM-9P5}" },
            { CLSID = "{AIM-9P3}" },
            { CLSID = "{AIM-9J}" },
            { CLSID = "{AIM-9B}" },
            { CLSID = "{AIS_ASQ_T50}" },
            { CLSID = "{C8E06185-7CD6-4C90-959F-044679E90751}" },   -- AIM-120B (brochure "growth BVR missile", option)
            { CLSID = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },   -- AIM-120C
        }),
    },
    -- Two 20 mm M39 cannon in the nose, 280 rounds per gun (reference works; the manual's stores display
    -- shows a per-gun rounds-remaining counter, example value 230). Muzzle positions are estimates.
    Guns = {
        gun_mount("M_39", { count = 280 }, { muzzle_pos = { 4.60, 0.05, -0.30 }, ejector_pos = { 2.5, -0.6, -0.3 } }),
        gun_mount("M_39", { count = 280 }, { muzzle_pos = { 4.60, 0.05, 0.30 }, ejector_pos = { 2.5, -0.6, 0.3 } }),
    },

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
    -- Countermeasures: AN/ALE-40 type dispensers (F-5 family fit; the F-20A manual shows only the throttle
    -- FLARE/CHAFF switch, inoperative on the flight-test aircraft). Load as the F-5E in DCS: 30 chaff, 15 flares
    -- (flares use two cartridge slots, 60 slots total). Two dispensers, left and right lower aft fuselage.
    passivCounterm = {
        CMDS_Edit = true,
        SingleChargeTotal = 60,
        chaff = { default = 30, increment = 30, chargeSz = 1 },
        flare = { default = 15, increment = 15, chargeSz = 2 },
    },
    chaff_flare_dispenser = {
        { dir = { 0, -1, -0.3 }, pos = { -1.3, -0.506, -0.496 } },
        { dir = { 0, -1, 0.3 }, pos = { -1.3, -0.506, 0.496 } },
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
