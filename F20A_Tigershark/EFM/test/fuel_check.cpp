// Checks the internal fuel feed sequence against NTM 1F-20A-1 p 1-19 (AUTO feed) and the CG movement.
#include "../src/F20A_EFM.cpp"
#include <cstdio>
using namespace f20;
static int fails = 0;
static void check(const char* w, bool c) { std::printf("%s %s\n", c ? "ok  " : "FAIL", w); if (!c) ++fails; }
int main() {
    g_log_enabled = false;
    ed_fm_hot_start_in_air(); ed_fm_set_internal_fuel(MAX_INTERNAL_FUEL); s.press = 50000; s.temp = 260;
    const double LB = 0.45359237;
    double moment = 0, mass = 0, cg_first = 0, cg_both = 0;
    bool both_seen = false, low_fwd_at_700 = false;
    for (int i = 0; i < 400000 && s.engine_on; ++i) {
        s.in_throttle = 0.75; compute_engine(0.05);
        double dm, px, py, pz, ix, iy, iz;
        while (ed_fm_change_mass(dm, px, py, pz, ix, iy, iz)) { moment += dm * px; mass += dm; }
        double used_aft = AFT_CAP - s.fuel_aft, used_fwd = FWD_CAP - s.fuel_fwd;
        if (used_fwd > 1e-6 && used_aft < 1400 * LB) { check("aft tank feeds alone for the first 1,500 lb", false); return 1; }
        if (used_aft > 1600 * LB && used_fwd > 50 * LB && !both_seen) { both_seen = true; cg_both = moment / mass; }
        if (!low_fwd_at_700 && s.fwd_low) { low_fwd_at_700 = std::fabs(s.fuel_fwd / LB - 700) < 15; }
        if (used_aft > 0 && cg_first == 0 && mass < -50) cg_first = moment / mass;
    }
    check("aft tank feeds alone for the first 1,500 lb", true);
    check("then both tanks feed together", both_seen);
    check("FWD FUEL LOW at 700 lb in the forward tank", low_fwd_at_700);
    check("AUTO: aft shutoff closes at the 150 lb reserve", s.aft_closed && std::fabs(s.fuel_aft / LB - 150) < 5);
    check("AUTO: engine flames out with the aft reserve trapped (manual feed required)", !s.engine_on && s.fuel_fwd <= 1e-6);
    // the burned fuel came from aft first: its centroid is aft of the forward tank station
    check("fuel burn moment reported at the tank stations (CG moves)", cg_first < -1.0 && cg_both > cg_first);
    // manual aft feed recovers the trapped fuel
    ed_fm_set_command(4801, 1.0); s.engine_on = true;
    for (int i = 0; i < 20000 && s.fuel_aft > 0.0; ++i) { s.in_throttle = 0.75; compute_engine(0.05); }
    check("MANUAL aft feed uses the trapped reserve", s.fuel_aft <= 1e-6);
    std::printf("%d failure(s)\n", fails);
    return fails ? 1 : 0;
}
