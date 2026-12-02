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
-- before the EFM has published anything (or in offline tests) everything counts as powered
function POWER_OK(buses)
    if arg(ARG.ESS_DC) == nil then return true end
    if (arg(ARG.MAIN_GEN) or 0) < 0.5 and (arg(ARG.BACKUP_GEN) or 0) < 0.5 and (arg(ARG.ESS_DC) or 0) < 0.5 then return false end
    for _, b in ipairs(buses) do if (arg(ARG[b]) or 1) < 0.5 then return false end end
    return true
end
function SYS_FAILED(name) return (arg(ARG[name]) or 0) > 0.5 end
function POWER_PUBLISH()
    for _, c in ipairs(CAUTIONS) do get_param_handle(c[2]):set(arg(c[1]) or 0) end
    get_param_handle("HYD_FC_PSI"):set((arg(ARG.HYD_FC) or 0.75) * 4000)
    get_param_handle("HYD_UTIL_PSI"):set((arg(ARG.HYD_UTIL) or 0.75) * 4000)
end
