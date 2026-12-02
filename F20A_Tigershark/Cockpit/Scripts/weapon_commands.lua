-- Weapons / HOTAS command ids (device commands routed to devices.WEAPONS and devices.RADAR_CTL).
-- Plain Lua: loaded by the cockpit devices and by the Input profiles.
WPN_CMD = {
    MASTER_ARM_TOGGLE = 4001,    -- ACP master arm SAFE <-> ARM
    AA_GUN = 4002,               -- A/A weapon select switch AFT: guns, radar AUTO ACQ
    AA_SRM = 4003,               -- A/A weapon select switch DOWN: AIM-9, radar RWS 20 nm
    AA_MRM = 4004,               -- A/A weapon select switch FORWARD: missile, radar RWS 40 nm
    AG_MODE = 4005,              -- A/G mode select switch (throttle): A/G master mode / step station
    TRIGGER_ON = 4006,           -- trigger second detent: guns / missile launch
    TRIGGER_OFF = 4007,
    RELEASE_ON = 4008,           -- A/G weapon release button
    RELEASE_OFF = 4009,
    CAGE_TOGGLE = 4010,          -- missile cage/uncage switch (AIM-9 seeker)
    EMER_JETTISON = 4011,        -- ACP emergency jettison button
    WPN_STEP = 4012,             -- stores display STP: step to the next station of the selected weapon
    NAV_MODE = 4013,             -- return to NAV master mode
    -- F/A-18-type stick: 5-position sensor control switch (NTM 1F-20A-1 pp 1-92, 1-116)
    SCS_FWD = 4014,              -- A/A: AUTO ACQ boresight      A/G: target designator to HUD
    SCS_AFT = 4015,              -- A/A: AUTO ACQ vertical acq.  A/G: no function
    SCS_LEFT = 4016,             -- A/A: AUTO ACQ super search   A/G: designator to left DDI
    SCS_RIGHT = 4017,            -- A/A: AUTO ACQ super search   A/G: designator to right DDI
    TDC_DEPRESS = 4018,          -- throttle TDC depress: A/G designate (A/A lock is iCommandPlaneChangeLock)
    CAS_RESET = 4019,            -- stick CAS reset paddle (cosmetic: CAS failures are not simulated)
    AA_SRM_LEFT = 4025,          -- weapon select hat LEFT (F/A-18 Sidewinder position): same as DOWN (own id: DCS rejects duplicate bindings)
    TDC_LEFT = 4020, TDC_RIGHT = 4021, TDC_UP = 4022, TDC_DOWN = 4023, TDC_STOP = 4024,   -- HUD designator slew
}
RDR_CMD = {
    UNDESIGNATE = 4101,          -- throttle undesignate button: break lock / reject AUTO ACQ
    BARS = 4102,                 -- PB-6: 1/2/4 bar scan (RWS, VS)
    AZ_SCAN = 4103,              -- PB-19: azimuth scan width
    PRF = 4104,                  -- PB-1: PRF LO/MED/AUTO (RWS)
    HISTORY = 4105,              -- PB-10: target history 1..4 (RWS)
    VEL_REJECT = 4106,           -- PB-2: velocity reject 25/55/80 kt (RWS, AUTO ACQ)
    CHANNEL = 4107,              -- PB-5: channel 1..4
    DECLUTTER = 4108,            -- PB-17: DCL
    ELEV_UP = 4109, ELEV_DOWN = 4110, ELEV_STOP = 4111,   -- antenna elevation control (+/-60 deg)
    POWER_CYCLE = 4112,          -- RDR power selector OFF -> STBY -> OPR -> OFF
    MODE_TWS = 4113, MODE_VS = 4114, MODE_RWS = 4115,
    AUTO_ACQ = 4116,             -- sensor control switch (A/A): AUTO ACQ submode select
}
HUD_CMD = {
    DCL = 4201,                  -- DEP HUD declutter (routed to devices.INSTRUMENTS)
}
-- DDI pushbuttons PB-1..PB-20 (numbering per NTM 1F-20A-1 fig 1-63: PB-1..5 left column bottom-to-top,
-- PB-6..10 top row left-to-right, PB-11..15 right column top-to-bottom, PB-16..20 bottom row right-to-left)
DDI_L_PB0 = 4300      -- left DDI  PB-n = DDI_L_PB0 + n  (routed to devices.DDI, Systems/ddi.lua)
DDI_R_PB0 = 4400      -- right DDI PB-n = DDI_R_PB0 + n  (routed to devices.DDI)
-- devices.DDI owns the page shown on each DDI and forwards a pushbutton to the device that owns the page:
RDR_PB0 = 5000        -- radar display PB-n (A/A: devices.RADAR_CTL, A/G: devices.RADAR_AG)
STR_PB0 = 5040        -- stores display PB-n (devices.WEAPONS)
-- DDI page codes (params DDI_L_PAGE / DDI_R_PAGE)
DDI_PAGE = { IDX = 1, RDR = 2, HSD = 3, STRS = 4, BIT = 5, INS = 6, MAV = 7 }
MAV_PB0 = 5060        -- MAV display PB-n (devices.MAV, Systems/maverick.lua)
MAV_CMD = { CAGE = 5111, UNDESIGNATE = 5112 }
-- A/G radar (RADAR/apg67_ag.lua) commands; weapons.lua forwards the HOTAS TDC / designation to it
AG_CMD = {
    HUD_DESIGNATE = 5101,        -- HUD target designator diamond designated (position in HUD_AGTD_X/Y)
    UNDESIGNATE = 5102,
    DOMAIN_AG = 5103,            -- radar display to A/G (NAV mode PB-3 MAP)
    DOMAIN_AA = 5104,            -- radar display to A/A (NAV mode PB-4 A/A)
}
-- Countermeasures dispenser (throttle FLARE/CHAFF switch, NTM 1F-20A-1 fig 1-58)
CMS_CMD = {
    CHAFF = 4501,                -- dispense the selected chaff program
    FLARE = 4502,                -- dispense the selected flare program
    BOTH = 4503,                 -- chaff + flare programs together
    STOP = 4504,                 -- stop the running program
    PROG = 4505,                 -- step program 1..4
    SINGLE_CHAFF = 4506,         -- manual single chaff cartridge
    SINGLE_FLARE = 4507,         -- manual single flare
}
