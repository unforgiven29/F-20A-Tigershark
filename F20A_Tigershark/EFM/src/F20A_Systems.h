// F-20A electrical, hydraulic and failure model (included into F20A_EFM.cpp, namespace f20).
// Architecture and switching logic from NTM 1F-20A-1 pp 1-26..1-36 (electrical) and 1-35..1-36 (hydraulic):
//   AC: main generator 40 kVA 400 Hz (AMAG), on line above 58 % rpm with the switch at MAIN; backup generator
//       5 kVA on the engine gearbox, acceptable above 61 % rpm, powers MAIN AC BUS 2 when the main generator is
//       off line (AC bus 1 and the main DC bus are then unpowered; on the ground AC bus 3 too). Essential AC bus:
//       from the generators, or in flight from the static inverter (battery) when both generators are off.
//   DC: two 100 A transformer-rectifiers fed from AC bus 2; either TR powers all DC buses with the main generator
//       on line, the essential DC bus with the backup generator. Main battery (24 V) carries the essential DC bus
//       on flameout / loss of both TRs.
//   Hydraulics: flight control (engine gearbox pump, accumulator) and utility (AMAG pump) systems, 3,000 psi;
//       both power the flight controls and pitch CAS; utility alone powers gear, doors, speed brake, wheel brakes,
//       nose strut, nosewheel steering and roll / yaw CAS. Emergency pump (hydraulic battery) turns on
//       automatically below 20 % rpm and powers the flight control system.
//   Caution lights: MAIN GEN, BACKUP GEN, T/R 1, T/R 2, MAIN BATT, AC PWR, EMER HYD BATT, FLT CONT HYD, UTIL HYD.
// Battery capacities, pump curves, accumulator size and windmill behaviour are ESTIMATES.
// Failures: Mission Editor (F20A.lua Failures, via ed_fm_on_planned_failure) and combat damage (ed_fm_on_damage).
#pragma once



struct Systems {
    // switches (cockpit commands)
    int main_gen_sw = 1;          // 0 OFF, 1 MAIN
    bool backup_gen_sw = true;    // BACKUP / OFF
    int main_batt_sw = 1;         // 0 OFF, 1 ON, 2 ORIDE
    int hyd_batt_sw = 1;          // 0 OFF, 1 ON, 2 ORIDE
    int main_gen_resets = 0, backup_gen_resets = 0;
    // failures
    bool f_main_gen = false, f_backup_gen = false, f_tr1 = false, f_tr2 = false, f_main_batt = false;
    bool f_inverter = false, f_fc_pump = false, f_util_pump = false, f_fc_leak = false, f_util_leak = false;
    bool f_emer_pump = false, f_pitch_cas = false, f_roll_cas = false, f_yaw_cas = false;
    bool f_radar = false, f_rwr = false, f_engine = false, f_gear_jam = false;
    bool main_gen_trip = false, backup_gen_trip = false;   // protective circuits (resettable)
    // state
    bool main_gen_on = false, backup_gen_on = false, backup_avail = false;
    bool ac1 = false, ac2 = false, ac3 = false, ess_ac = false, dc_main = false, ess_dc = false;
    bool tr1 = false, tr2 = false, inverter_on = false, emer_pump_on = false;
    double batt_ah = 11.0, hyd_batt_ah = 5.0;              // ESTIMATES
    double batt_v = 24.0;
    double p_fc = 0.0, p_util = 0.0;                         // psi
    double accum = 1.0;                                      // flight control accumulator charge 0..1
    double fluid_fc = 1.0, fluid_util = 1.0;                 // reservoir fraction (leaks)
};
Systems sy;

inline double pump_psi(double rpm_frac) {
    // positive-displacement pump on the engine / AMAG: full pressure from ~40 % rpm, windmill gives partial
    return 3000.0 * std::min(1.0, std::max(0.0, (rpm_frac - 0.08) / 0.32));
}

void systems_update(double dt, double rpm, bool wow) {
    Systems& y = sy;
    // ---- AC generation
    bool main_ok = !y.f_main_gen && !y.main_gen_trip && y.main_gen_sw == 1 && rpm >= 0.58;
    bool backup_ok = !y.f_backup_gen && !y.backup_gen_trip && y.backup_gen_sw && rpm >= 0.61;
    y.main_gen_on = main_ok;
    y.backup_gen_on = !main_ok && backup_ok;
    y.backup_avail = backup_ok;
    y.ac1 = main_ok;
    y.ac2 = main_ok || y.backup_gen_on;
    y.ac3 = main_ok || (y.backup_gen_on && !wow);
    // ---- DC: TRs from AC bus 2
    y.tr1 = y.ac2 && !y.f_tr1;
    y.tr2 = y.ac2 && !y.f_tr2;
    bool batt_avail = !y.f_main_batt && y.main_batt_sw >= 1 && y.batt_ah > 0.05;
    y.dc_main = main_ok && (y.tr1 || y.tr2);
    y.ess_dc = (y.tr1 || y.tr2) || batt_avail;
    // ---- essential AC: generators, else static inverter in flight (or ORIDE)
    bool inverter_cmd = (!main_ok && !y.backup_gen_on && !wow) || y.main_batt_sw == 2;
    y.inverter_on = inverter_cmd && batt_avail && !y.f_inverter;
    y.ess_ac = main_ok || y.backup_gen_on || y.inverter_on;
    // ---- battery: discharges when it carries the essential bus, charges from the TRs
    double load_a = 0.0;
    if (!(y.tr1 || y.tr2) && batt_avail) load_a = 35.0 + (y.inverter_on ? 25.0 : 0.0);   // ESTIMATE
    if (load_a > 0) y.batt_ah = std::max(0.0, y.batt_ah - load_a * dt / 3600.0);
    else if ((y.tr1 || y.tr2) && y.batt_ah < 11.0) y.batt_ah = std::min(11.0, y.batt_ah + 5.0 * dt / 3600.0);
    y.batt_v = y.batt_ah > 0.05 ? 22.0 + 4.0 * std::min(1.0, y.batt_ah / 11.0) : 0.0;
    // ---- emergency hydraulic pump: auto below 20 % rpm (hyd battery ON + essential DC), or ORIDE
    bool hyd_batt_avail = y.hyd_batt_sw >= 1 && y.hyd_batt_ah > 0.05;
    y.emer_pump_on = !y.f_emer_pump && hyd_batt_avail && ((rpm < 0.20 && y.ess_dc && y.hyd_batt_sw == 1) || y.hyd_batt_sw == 2);
    if (y.emer_pump_on) y.hyd_batt_ah = std::max(0.0, y.hyd_batt_ah - 60.0 * dt / 3600.0);
    // ---- hydraulic pressures
    double fc_src = y.f_fc_pump ? 0.0 : pump_psi(rpm);
    if (y.emer_pump_on) fc_src = std::max(fc_src, 2700.0);
    double util_src = y.f_util_pump ? 0.0 : pump_psi(rpm);
    if (y.f_fc_leak) y.fluid_fc = std::max(0.0, y.fluid_fc - dt / 90.0);
    if (y.f_util_leak) y.fluid_util = std::max(0.0, y.fluid_util - dt / 90.0);
    if (y.fluid_fc < 0.15) fc_src = 0.0;
    if (y.fluid_util < 0.15) util_src = 0.0;
    // accumulator holds flight control pressure for short demand peaks
    if (fc_src > 2500.0) y.accum = std::min(1.0, y.accum + dt / 5.0);
    else y.accum = std::max(0.0, y.accum - dt / 20.0);
    double fc_target = std::max(fc_src, 3000.0 * y.accum * (fc_src < 2500.0 ? 0.8 : 0.0));
    y.p_fc += (fc_target - y.p_fc) * std::min(1.0, dt / 0.3);
    y.p_util += (util_src - y.p_util) * std::min(1.0, dt / 0.3);
}

// fraction of normal actuator rate / authority available from hydraulics
inline double hyd_ctrl_factor() {
    double p = std::max(sy.p_fc, sy.p_util);                 // either system drives the flight controls
    double both = (sy.p_fc > 1500.0 && sy.p_util > 1500.0) ? 1.0 : 0.6;   // single system: reduced rate
    return std::min(1.0, p / 1500.0) * both;
}
inline bool util_ok() { return sy.p_util > 1500.0; }
inline bool pitch_cas_ok() { return !sy.f_pitch_cas && sy.ess_dc && sy.p_fc > 1500.0 && sy.p_util > 1500.0; }
inline bool roll_cas_ok() { return !sy.f_roll_cas && sy.ess_dc && util_ok(); }
inline bool yaw_cas_ok() { return !sy.f_yaw_cas && sy.ess_dc && util_ok(); }

// Mission Editor failure ids (must match F20A.lua Failures)
void systems_failure(const char* id) {
    std::string f(id ? id : "");
    Systems& y = sy;
    if (f == "MAIN_GEN") y.f_main_gen = true;
    else if (f == "BACKUP_GEN") y.f_backup_gen = true;
    else if (f == "TR_1") y.f_tr1 = true;
    else if (f == "TR_2") y.f_tr2 = true;
    else if (f == "MAIN_BATT") y.f_main_batt = true;
    else if (f == "STATIC_INVERTER") y.f_inverter = true;
    else if (f == "FC_HYD_PUMP") y.f_fc_pump = true;
    else if (f == "UTIL_HYD_PUMP") y.f_util_pump = true;
    else if (f == "FC_HYD_LEAK") y.f_fc_leak = true;
    else if (f == "UTIL_HYD_LEAK") y.f_util_leak = true;
    else if (f == "EMER_HYD_PUMP") y.f_emer_pump = true;
    else if (f == "PITCH_CAS") y.f_pitch_cas = true;
    else if (f == "ROLL_CAS") y.f_roll_cas = true;
    else if (f == "YAW_CAS") y.f_yaw_cas = true;
    else if (f == "RADAR") y.f_radar = true;
    else if (f == "RWR") y.f_rwr = true;
    else if (f == "ENGINE_FLAMEOUT") y.f_engine = true;
    else if (f == "GEAR_JAM") y.f_gear_jam = true;
    else if (f == "MAIN_GEN_TRIP") y.main_gen_trip = true;
}

void systems_repair() { sy = Systems{}; }

// Combat damage: DCS airframe element ids (common damage-cell numbering). Hits in the engine / aft fuselage /
// wing roots can cut hydraulic lines, generators and the engine. Mapping is an ESTIMATE.
void systems_damage(int element, double integrity) {
    if (integrity > 0.6) return;
    double r = (double)std::rand() / RAND_MAX;
    switch (element) {
    case 11: case 12:                         // engine
        if (r < 0.5) sy.f_engine = true;
        if (r < 0.4) sy.f_main_gen = true;
        if (r < 0.3) sy.f_fc_pump = true;
        break;
    case 9: case 10: case 82:                 // fuselage centre / bottom
        if (r < 0.5) sy.f_util_leak = true;
        if (r < 0.3) sy.f_tr1 = true;
        break;
    case 13: case 14: case 15:                // fuselage aft / tail
        if (r < 0.5) sy.f_fc_leak = true;
        if (r < 0.3) sy.f_yaw_cas = true;
        break;
    case 1: case 2: case 3:                   // nose / cockpit
        if (r < 0.6) sy.f_radar = true;
        if (r < 0.3) sy.f_rwr = true;
        break;
    default:
        if (r < 0.15) sy.f_util_leak = true;
        break;
    }
}

// state exported to the cockpit Lua through cockpit draw arguments 1600..1629 (read with
// get_cockpit_draw_argument_value in Cockpit/Scripts/Systems/elec_hyd_link.lua)
void systems_cockpit_args(float* a, size_t n) {
    auto set = [&](size_t i, double v) { if (i < n) a[i] = (float)v; };
    const Systems& y = sy;
    set(1600, y.main_gen_on); set(1601, y.backup_gen_on);
    set(1602, y.ac1); set(1603, y.ac2); set(1604, y.ac3); set(1605, y.ess_ac);
    set(1606, y.dc_main); set(1607, y.ess_dc);
    set(1608, y.p_fc / 4000.0); set(1609, y.p_util / 4000.0);
    // caution lights
    set(1610, !y.main_gen_on); set(1611, !y.backup_avail);
    set(1612, !y.tr1); set(1613, !y.tr2);
    set(1614, !( !y.f_main_batt && y.main_batt_sw >= 1 && y.batt_ah > 0.05));
    set(1615, !y.ess_ac); set(1616, !(y.hyd_batt_sw >= 1 && y.hyd_batt_ah > 0.05));
    set(1617, y.p_fc < 1500.0); set(1618, y.p_util < 1500.0);
    set(1619, y.f_radar); set(1620, y.f_rwr);
    set(1621, y.batt_v / 30.0); set(1622, y.emer_pump_on); set(1623, y.inverter_on);
    set(1624, !pitch_cas_ok()); set(1625, !roll_cas_ok()); set(1626, !yaw_cas_ok());
}
