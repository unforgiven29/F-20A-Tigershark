-- Reads the electrical / hydraulic state the EFM publishes in cockpit draw arguments 1600..1629
-- (EFM/src/F20A_Systems.h systems_cockpit_args) and exposes it as cockpit parameters.
-- POWER_OK(bus list) is used by the avionics devices to gate their power.
local ARG = { MAIN_GEN = 1600, BACKUP_GEN = 1601, AC1 = 1602, AC2 = 1603, AC3 = 1604, ESS_AC = 1605, DC_MAIN = 1606,
              ESS_DC = 1607, HYD_FC = 1608, HYD_UTIL = 1609, RADAR_FAIL = 1619, RWR_FAIL = 1620 }
local CAUTIONS = { { 1610, "CAUT_MAIN_GEN" }, { 1611, "CAUT_BACKUP_GEN" }, { 1612, "CAUT_TR1" }, { 1613, "CAUT_TR2" },
                   { 1614, "CAUT_MAIN_BATT" }, { 1615, "CAUT_AC_PWR" }, { 1616, "CAUT_EMER_HYD_BATT" },
                   { 1617, "CAUT_FLT_CONT_HYD" }, { 1618, "CAUT_UTIL_HYD" }, { 1624, "CAUT_PITCH" }, { 1625, "CAUT_ROLL" },
                   { 1626, "CAUT_YAW" } }
local function arg(n)
    if not get_cockpit_draw_argument_value then return nil end
    local ok, v = pcall(get_cockpit_draw_argument_value, n)
    return ok and v or nil
end
-- The EFM exports the bus state through ed_fm_set_fc3_cockpit_draw_args_v2, which only FC3-style cockpits receive: in this
-- custom cockpit args 1600..1607 can stay 0 for ever. When none of them has ever been seen non-zero the state is
-- "unpublished", and power is judged from the engine instead (generators come on above ~58 % rpm).
local SENSOR = nil
if get_base_data then local ok, s = pcall(get_base_data); if ok then SENSOR = s end end
local function engine_running()
    if not SENSOR or not SENSOR.getEngineLeftRPM then return true end
    local ok, r = pcall(SENSOR.getEngineLeftRPM)
    if not ok or r == nil then return true end
    if r <= 1.5 then return r > 0.55 end                  -- reported as a fraction
    return r > 55                                          -- reported in percent
end
local function published()
    for _, k in ipairs({ "MAIN_GEN", "BACKUP_GEN", "AC1", "AC2", "AC3", "ESS_AC", "DC_MAIN", "ESS_DC" }) do
        if (arg(ARG[k]) or 0) > 0.5 then return true end
    end
    return false
end
-- before the EFM has published anything (or in offline tests) everything counts as powered
function POWER_OK(buses)
    if arg(ARG.ESS_DC) == nil then return true end
    if not published() then return engine_running() end
    if (arg(ARG.MAIN_GEN) or 0) < 0.5 and (arg(ARG.BACKUP_GEN) or 0) < 0.5 and (arg(ARG.ESS_DC) or 0) < 0.5 then return false end
    for _, b in ipairs(buses) do if (arg(ARG[b]) or 1) < 0.5 then return false end end
    return true
end
function SYS_FAILED(name) return (arg(ARG[name]) or 0) > 0.5 end
function POWER_PUBLISH()
    for _, c in ipairs(CAUTIONS) do get_param_handle(c[2]):set(arg(c[1]) or 0) end
    get_param_handle("HYD_FC_PSI"):set((arg(ARG.HYD_FC) or 0.75) * 4000)
    get_param_handle("HYD_UTIL_PSI"):set((arg(ARG.HYD_UTIL) or 0.75) * 4000)
    -- stick / yaw trim from the EFM (args 1630-1632, -1..1): pitch stick trim indicator (fig 1-3 item 6) and the
    -- CAS TRIM light (yaw trim within 1/2 deg of centre, p 1-48); need a gauge / lamp in the cockpit model to show
    local tp, ty = arg(1630) or 0, arg(1632) or 0
    get_param_handle("TRIM_PITCH"):set(tp); get_param_handle("TRIM_ROLL"):set(arg(1631) or 0); get_param_handle("TRIM_YAW"):set(ty)
    get_param_handle("TRIM_PITCH_UNITS"):set(tp * 10)                 -- indicator increments, + nose up (ESTIMATE scale)
    get_param_handle("CAS_TRIM_LT"):set(math.abs(ty * 4) <= 0.5 and 1 or 0)
end
