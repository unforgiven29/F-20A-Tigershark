// Electrical / hydraulic / failure checks against NTM 1F-20A-1 pp 1-26..1-36.
#include "../src/F20A_EFM.cpp"
#include <cstdio>
using namespace f20;
static int fails = 0;
static void check(const char* w, bool c) { std::printf("%s %s\n", c ? "ok  " : "FAIL", w); if (!c) ++fails; }
static void run(double rpm, bool wow, double sec) { for (int i = 0; i < int(sec / 0.02); ++i) systems_update(0.02, rpm, wow); }
int main() {
    g_log_enabled = false;
    sy = Systems{};
    run(0.50, true, 1);
    check("below 58 % rpm the main generator is off line (MAIN GEN light)", !sy.main_gen_on);
    run(0.60, true, 1);
    check("main generator on line above 58 % rpm, all AC/DC buses powered", sy.main_gen_on && sy.ac1 && sy.ac2 && sy.ac3 && sy.dc_main && sy.ess_ac);
    check("hydraulics at 3,000 psi with the engine running", sy.p_fc > 2900 && sy.p_util > 2900);
    systems_failure("MAIN_GEN"); run(0.90, false, 1);
    check("main gen failed: backup generator powers AC bus 2, AC bus 1 and main DC bus unpowered", sy.backup_gen_on && sy.ac2 && !sy.ac1 && !sy.dc_main);
    check("TRs on AC bus 2 still power the essential DC bus", sy.tr1 && sy.ess_dc);
    systems_failure("BACKUP_GEN"); run(0.90, false, 1);
    check("both generators failed in flight: static inverter powers the essential AC bus from the battery", sy.inverter_on && sy.ess_ac && !sy.ac2);
    double ah0 = sy.batt_ah; run(0.90, false, 600);
    check("battery discharges while carrying the essential buses", sy.batt_ah < ah0 - 5.0);
    run(0.90, false, 900);
    check("battery eventually depleted: essential buses lost", !sy.ess_dc && !sy.ess_ac);
    systems_repair();
    run(0.90, false, 1);
    check("repair restores normal power", sy.main_gen_on && sy.ess_dc);
    // flameout: windmill rpm falls, emergency pump at 20 %
    run(0.15, false, 2);
    check("engine below 20 % rpm: emergency hydraulic pump on (flight control system)", sy.emer_pump_on && sy.p_fc > 2500);
    check("utility system lost with the engine", sy.p_util < 1500 && !util_ok());
    run(0.90, false, 2);
    check("emergency pump off again above 20 %", !sy.emer_pump_on);
    systems_failure("FC_HYD_PUMP"); run(0.90, false, 30);
    check("one hydraulic system: reduced actuator rate", hyd_ctrl_factor() > 0.5 && hyd_ctrl_factor() < 0.7);
    check("pitch CAS needs both systems", !pitch_cas_ok() && roll_cas_ok());
    systems_failure("UTIL_HYD_PUMP"); run(0.90, false, 30);
    check("both systems lost: flight controls without hydraulic power", hyd_ctrl_factor() < 0.05);
    check("roll / yaw CAS lost with the utility system", !roll_cas_ok() && !yaw_cas_ok());
    systems_repair();
    systems_failure("UTIL_HYD_LEAK"); run(0.90, false, 20);
    check("utility leak: pressure holds until the reservoir is low", util_ok());
    run(0.90, false, 120);
    check("utility leak: system pressure lost after ~80 s", !util_ok());
    // full EFM: gear without utility hydraulics uses alternate extension (slow)
    ed_fm_hot_start_in_air(); sy = Systems{}; systems_failure("UTIL_HYD_PUMP");
    s.gear = 0; s.gear_cmd = 1;
    for (int i = 0; i < 300; ++i) ed_fm_simulate(0.02);   // 6 s
    check("utility failed: normal 6 s gear extension not available", s.gear < 0.5);
    for (int i = 0; i < 1000; ++i) ed_fm_simulate(0.02);  // +20 s
    check("alternate extension completes in ~20 s", s.gear > 0.99);
    // planned failure and repair flag
    sy = Systems{}; ed_fm_on_planned_failure("RADAR");
    check("Mission Editor failure id RADAR sets the radar failure", sy.f_radar && ed_fm_need_to_be_repaired());
    float args[1700] = {}; systems_update(0.02, 0.9, false); systems_cockpit_args(args, 1700);
    check("state exported to cockpit args (radar fail flag 1619)", args[1619] == 1.0f && args[1602] == 1.0f);
    std::printf("%d failure(s)\n", fails);
    return fails ? 1 : 0;
}
