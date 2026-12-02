// Offline performance check / calibration for the F-20A EFM.
// Compiles the real EFM source, evaluates trimmed performance in the ISA
// atmosphere and compares with Northrop-published F-20A figures (manufacturer
// claims; exact test conditions unpublished -> standard day, clean, combat weight):
//   sea-level climb            53,800 ft/min        (combat weight 16,015 lb)
//   sustained turn             13.1 deg/s M0.8/15k, 7.6 deg/s M0.9/30k, 5.3 deg/s M1.2/30k
//   acceleration               M0.3 -> M0.9 @ 10,000 ft in 28 s; M0.9 -> M1.2 @ 30,000 ft in 28 s
//   time to 40,000 ft          2.3 min from brake release (clean T/O weight 18,005 lb)
// Secondary (lower weight in the fit): max Mach 2.1 @ 36,000 ft, combat ceiling 54,700 ft.
// Rejected: FAS 52,800 ft/min and 11.1 deg/s (secondary source conflicting with Northrop).
// Usage: perf_check        -> report
//        perf_check fit    -> re-fit TR, K_AB, RE_X, INSTALL, CD0 scales, K_SCALE
#include "../src/F20A_EFM.cpp"
#include <cstdio>
#include <random>

using namespace f20;

struct Atm { double rho, a, p, T; };
Atm isa(double h) {
    double T, p;
    if (h < 11000.0) { T = 288.15 - 0.0065 * h; p = 101325.0 * std::pow(T / 288.15, 5.2559); }
    else { T = 216.65; p = 22632.0 * std::exp(-G0 * (h - 11000.0) / (287.05 * T)); }
    return { p / (287.05 * T), std::sqrt(1.4 * 287.05 * T), p, T };
}

const double W_COMBAT = 7264.0 * G0;   // 16,015 lb: 50 % fuel, 2 x AIM-9 (Northrop)
const double W_TO = 8167.0 * G0;       // 18,005 lb clean take-off (Northrop brochure figure for the 2.3 min climb)

// Static pressure of the condition being evaluated (set by the callers), used for the KIAS-based flap schedule.
double g_p = 101325.0;
// Steady-state AUTO flap position (manual fig 1-23, increasing-AoA thresholds), gear up.
void flaps_auto(double a, double mach, double& te, double& le) {
    FlapLogic m;
    int pos = flap_schedule(LEVER_THUMB_SW, THUMB_AUTO, kias_of(mach, g_p), mach, a / DEG, press_alt_ft(g_p), false, m);
    te = FLAP_TE_DEG[pos] / TE_MAX_DEG; le = FLAP_LE_DEG[pos] / LE_MAX_DEG;
}
double lef_sched(double a, double mach) { double te, le; flaps_auto(a, mach, te, le); return le; }
double trim_cl(double a, double mach) {
    double te, le; flaps_auto(a, mach, te, le);
    return cl_of_alpha(a, mach, te, le) - 0.30 * stab_for_alpha(a, mach);
}
double cd_flaps(double cl, double a, double mach) { double te, le; flaps_auto(a, mach, te, le); return cd_total(cl, a, mach, 0, te, 0, le); }

// trimmed alpha for load factor n; false if beyond max lift
bool trim(double n, double W, double q, double mach, double& alpha, double& cl) {
    double need = n * W / (q * S_REF);
    double am = alpha_max(mach);
    if (need > trim_cl(am, mach)) return false;
    double lo = 0.0, hi = am;
    for (int i = 0; i < 50; ++i) { double m = 0.5 * (lo + hi); (trim_cl(m, mach) < need ? lo : hi) = m; }
    alpha = 0.5 * (lo + hi); cl = trim_cl(alpha, mach);
    return true;
}

double thrust_at(double h, double mach, bool ab) {
    Atm at = isa(h);
    return ab ? T_AB_SLS * thrust_ratio(mach, at.p, at.T, true) : T_MIL_SLS * thrust_ratio(mach, at.p, at.T, false);
}

double excess_power(double h, double mach, double W, double n, bool ab) {
    Atm at = isa(h); g_p = at.p;
    double V = mach * at.a, q = 0.5 * at.rho * V * V, alpha, cl;
    if (!trim(n, W, q, mach, alpha, cl)) return -1e9;
    double D = cd_flaps(cl, alpha, mach) * q * S_REF;
    return (thrust_at(h, mach, ab) * std::cos(alpha) - D) * V / W;
}

// ---------------- metrics ----------------
double m_climb() { double b = -1; for (double m = 0.4; m < 1.2; m += 0.02) b = std::max(b, excess_power(0, m, W_COMBAT, 1, true)); return b * 196.85; }
double m_vmax(double h, bool ab, double W) {
    double last = 0.5;
    for (double m = 0.5; m <= 2.6; m += 0.01) if (excess_power(h, m, W, 1, ab) > 0) last = m;
    return last;
}
double m_ceiling(double fpm) {
    double lo = 10000, hi = 22000;
    for (int i = 0; i < 12; ++i) {
        double h = 0.5 * (lo + hi), b = -1;
        for (double m = 0.8; m < 2.3; m += 0.05) b = std::max(b, excess_power(h, m, W_COMBAT, 1, true));
        (b > fpm / 196.85 ? lo : hi) = h;
    }
    return lo / 0.3048;
}
double m_sustained_turn(double h, double mach, double W) {
    double lo = 1, hi = 12;
    for (int i = 0; i < 30; ++i) { double n = 0.5 * (lo + hi); (excess_power(h, mach, W, n, true) > 0 ? lo : hi) = n; }
    double V = mach * isa(h).a;
    return std::sqrt(std::max(0.0, lo * lo - 1)) * G0 / V / DEG;
}
double m_inst_turn(double h, double mach, double W) {
    Atm at = isa(h); g_p = at.p; double V = mach * at.a, q = 0.5 * at.rho * V * V;
    double n = std::min(9.0, trim_cl(alpha_max(mach), mach) * q * S_REF / W);
    return std::sqrt(std::max(0.0, n * n - 1)) * G0 / V / DEG;
}
double m_accel(double h, double m0, double m1, double W) {
    Atm at = isa(h); g_p = at.p; double V = m0 * at.a, t = 0, dt = 0.05;
    while (V < m1 * at.a && t < 300) {
        double mach = V / at.a, q = 0.5 * at.rho * V * V, a, cl;
        if (!trim(1, W, q, mach, a, cl)) { a = alpha_max(mach); cl = trim_cl(a, mach); }
        double D = cd_flaps(cl, a, mach) * q * S_REF;
        V += dt * (thrust_at(h, mach, true) * std::cos(a) - D) / (W / G0);
        t += dt;
    }
    return t;
}
// Minimum time to 40,000 ft (energy-state / Rutowski method) + take-off roll.
double m_time_to_40k() {
    double W = W_TO;
    double E0 = 0 + 100.0 * 100.0 / (2 * G0);   // just after lift-off
    double Ef = 12192 + std::pow(0.9 * isa(12192).a, 2) / (2 * G0);
    double t = 0, dE = 150.0;
    for (double E = E0; E < Ef; E += dE) {
        double best = 0;
        for (double h = 0; h <= std::min(E, 12192.0); h += 300) {
            double V = std::sqrt(std::max(0.0, 2 * G0 * (E - h)));
            double mach = V / isa(h).a;
            if (mach < 0.25 || mach > 2.2) continue;
            best = std::max(best, excess_power(h, mach, W, 1, true));
        }
        if (best <= 0.1) return 1e9;
        t += dE / best;
    }
    return (t + 16.0) / 60.0;   // + ground roll, rotation and gear-up (~1,600 ft) ~16 s
}

struct Metrics { double climb, v36, vsl, ceil, sturn, sturn30, sturn30s, accel, accel30, t40; };
Metrics all() { return { m_climb(), m_vmax(10973, true, W_COMBAT), m_vmax(0, true, W_COMBAT), m_ceiling(500),
                         m_sustained_turn(4572, 0.8, W_COMBAT), m_sustained_turn(9144, 0.9, W_COMBAT),
                         m_sustained_turn(9144, 1.2, W_COMBAT), m_accel(3048, 0.3, 0.9, W_COMBAT),
                         m_accel(9144, 0.9, 1.2, W_COMBAT), m_time_to_40k() }; }
double error(const Metrics& m) {
    auto sq = [](double x) { return x * x; };
    // primary Northrop anchors (tolerance ~2-5 %), then secondary anchors with lower weight,
    // then a weak prior keeping installation loss physical.
    return sq((m.climb - 53800) / 1500) + sq((m.sturn - 13.1) / 0.25) + sq((m.sturn30 - 7.6) / 0.2) +
           sq((m.sturn30s - 5.3) / 0.15) + sq((m.accel - 28) / 1.5) + sq((m.accel30 - 28) / 1.5) +
           sq((m.t40 - 2.3) / 0.1) +
           0.3 * sq((m.v36 - 2.10) / 0.05) + 0.3 * sq((m.ceil - 54700) / 1500) +
           0.5 * sq((INSTALL - 0.92) / 0.04);
}

int fit() {
    double* P[] = { &TR, &K_AB, &RE_X, &INSTALL, &CD0_SUB_SCALE, &CD0_SUP_SCALE, &K_SCALE, &K_SUP_SCALE };
    const double lo[] = { 0.98, 1.8, 0.0, 0.80, 0.8, 0.8, 0.5, 0.5 };
    const double hi[] = { 1.30, 4.0, 1.2, 1.00, 1.8, 2.0, 2.2, 2.2 };
    const char* name[] = { "TR", "K_AB", "RE_X", "INSTALL", "CD0_SUB_SCALE", "CD0_SUP_SCALE", "K_SCALE", "K_SUP_SCALE" };
    constexpr int NP = 8;
    std::mt19937 rng(1);
    double cur = error(all());
    std::printf("start err %.2f\n", cur);
    double step = 0.10;
    for (int it = 0; it < 3000; ++it) {
        double old[NP]; for (int i = 0; i < NP; ++i) old[i] = *P[i];
        std::normal_distribution<double> nd(0.0, step);
        int k = rng() % NP;
        for (int i = 0; i < NP; ++i) if (i == k || rng() % 3 == 0) *P[i] = clamp(*P[i] + nd(rng) * (hi[i] - lo[i]), lo[i], hi[i]);
        double e = error(all());
        if (e < cur) { cur = e; } else { for (int i = 0; i < NP; ++i) *P[i] = old[i]; }
        if (it % 500 == 499) { step *= 0.6; std::printf("iter %d err %.3f\n", it + 1, cur); }
    }
    Metrics m = all();
    std::printf("FIT err %.3f\n", cur);
    for (int i = 0; i < NP; ++i) std::printf("  %s = %.3f\n", name[i], *P[i]);
    return 0;
}

int main(int argc, char** argv) {
    g_log_enabled = false;
    // optional rating study: perf_check [fit] --ab <lbf> --mil <lbf>
    for (int i = 1; i + 1 < argc; ++i) {
        if (!std::strcmp(argv[i], "--ab")) T_AB_SLS = std::atof(argv[i + 1]) * 4.44822;
        if (!std::strcmp(argv[i], "--mil")) T_MIL_SLS = std::atof(argv[i + 1]) * 4.44822;
    }
    if (argc > 1 && std::strcmp(argv[1], "fit") == 0) return fit();

    Metrics m = all();
    std::printf("F-20A EFM vs Northrop published performance (combat weight 16,015 lb unless noted)\n");
    std::printf("  %-46s %10s %10s %8s  %s\n", "", "model", "target", "error", "source");
    auto row = [](const char* n, double v, double t, const char* src) {
        std::printf("  %-46s %10.2f %10.2f %+7.1f%%  %s\n", n, v, t, 100.0 * (v - t) / t, src);
    };
    row("Sea-level climb, ft/min (MAX)", m.climb, 53800, "Northrop");
    row("Sustained turn M0.8 / 15,000 ft, deg/s", m.sturn, 13.1, "Northrop");
    row("Sustained turn M0.9 / 30,000 ft, deg/s", m.sturn30, 7.6, "Northrop");
    row("Sustained turn M1.2 / 30,000 ft, deg/s", m.sturn30s, 5.3, "Northrop");
    row("Accel M0.3 -> M0.9 @ 10,000 ft, s", m.accel, 28, "Northrop");
    row("Accel M0.9 -> M1.2 @ 30,000 ft, s", m.accel30, 28, "Northrop");
    row("Time to 40,000 ft from brake release, min", m.t40, 2.3, "Northrop (18,005 lb)");
    row("Max Mach @ 36,000 ft", m.v36, 2.1, "secondary");
    row("Combat ceiling (500 fpm), ft", m.ceil, 54700, "secondary");
    std::printf("  -- not fitted (model outputs only) --\n");
    std::printf("  %-46s %10.1f %12s\n", "Instantaneous turn M0.75 / 15,000 ft, deg/s", m_inst_turn(4572, 0.75, W_COMBAT), "~20");
    std::printf("  %-46s %10.2f %12s\n", "Max Mach @ sea level (MAX)", m.vsl, "(~1.2)");
    std::printf("  %-46s %10.2f %12s\n", "Max Mach @ sea level (MIL)", m_vmax(0, false, W_COMBAT), "");
    std::printf("  %-46s %10.0f %12s\n", "Service ceiling (100 fpm), ft", m_ceiling(100), "");
    std::printf("  %-46s %10.2f %12s\n", "Combat T/W (installed MAX SLS / weight)", thrust_at(0, 0, true) / W_COMBAT, "");
    for (double flap : { 0.0, 1.0 }) {
        double W = 6120.0 * G0, vs = 0;   // ~13,500 lb landing weight
        for (double V = 30; V < 120; V += 0.25) {
            double mach = V / 340.3, q = 0.5 * RHO0 * V * V;
            double c = cl_of_alpha(alpha_max(mach), mach, flap, flap) - 0.30 * stab_for_alpha(alpha_max(mach), mach);
            if (c * q * S_REF >= W) { vs = V; break; }
        }
        std::printf("  1-g stall speed, 13,500 lb, flaps %-4s, kt         %10.0f\n", flap > 0 ? "DOWN" : "UP", vs * 1.94384);
    }
    for (double kt : { 300.0, 500.0 }) {
        double V = kt / 1.94384, q = 0.5 * RHO0 * V * V;
        double ail_max = 25.0 * DEG * clamp(std::sqrt(15000.0 / q), 0.30, 1.0);
        std::printf("  Steady roll rate %3.0f kt SL, deg/s                    %10.0f\n", kt, 0.085 * ail_max / (0.40 * B_REF / (2 * V)) / DEG);
    }
    return 0;
}
