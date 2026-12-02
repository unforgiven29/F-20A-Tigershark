// Offline performance check / calibration for the F-20A EFM.
// Compiles the real EFM source, evaluates trimmed performance in the ISA
// atmosphere and compares with Northrop's published F-20A figures:
//   sea-level climb            52,800 ft/min        (combat weight 15,820 lb)
//   max speed                  Mach 2.1 @ 36,000 ft
//   combat ceiling (500 fpm)   54,700 ft
//   sustained turn             11.1 deg/s, M0.8 @ 15,000 ft
//   acceleration               M0.3 -> M0.9 @ 10,000 ft in 28 s
//   time to 40,000 ft          2.3 min from brake release (clean T/O weight 18,005 lb)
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

const double W_COMBAT = 7176.0 * G0;   // 15,820 lb: 50 % fuel, 2 x AIM-9
const double W_TO = 8167.0 * G0;       // 18,005 lb clean take-off

double lef_sched(double a, double mach) { return mach < 0.95 ? clamp((a - 4 * DEG) / (8 * DEG), 0.0, 1.0) : 0.0; }
double trim_cl(double a, double mach) { return cl_of_alpha(a, mach, 0.0, lef_sched(a, mach)) - 0.30 * stab_for_alpha(a, mach); }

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
    Atm at = isa(h);
    double V = mach * at.a, q = 0.5 * at.rho * V * V, alpha, cl;
    if (!trim(n, W, q, mach, alpha, cl)) return -1e9;
    double D = cd_total(cl, alpha, mach, 0, 0, 0) * q * S_REF;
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
    Atm at = isa(h); double V = mach * at.a, q = 0.5 * at.rho * V * V;
    double n = std::min(9.0, trim_cl(alpha_max(mach), mach) * q * S_REF / W);
    return std::sqrt(std::max(0.0, n * n - 1)) * G0 / V / DEG;
}
double m_accel(double h, double m0, double m1, double W) {
    Atm at = isa(h); double V = m0 * at.a, t = 0, dt = 0.05;
    while (V < m1 * at.a && t < 300) {
        double mach = V / at.a, q = 0.5 * at.rho * V * V, a, cl;
        if (!trim(1, W, q, mach, a, cl)) { a = alpha_max(mach); cl = trim_cl(a, mach); }
        double D = cd_total(cl, a, mach, 0, 0, 0) * q * S_REF;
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

struct Metrics { double climb, v36, vsl, ceil, sturn, accel, t40; };
Metrics all() { return { m_climb(), m_vmax(10973, true, W_COMBAT), m_vmax(0, true, W_COMBAT), m_ceiling(500),
                         m_sustained_turn(4572, 0.8, W_COMBAT), m_accel(3048, 0.3, 0.9, W_COMBAT), m_time_to_40k() }; }
double error(const Metrics& m) {
    auto sq = [](double x) { return x * x; };
    return sq((m.climb - 52800) / 1500) + sq((m.v36 - 2.10) / 0.03) + sq((m.ceil - 54700) / 1000) +
           sq((m.sturn - 11.1) / 0.25) + sq((m.accel - 28) / 1.5) + sq((m.t40 - 2.3) / 0.1) +
           0.5 * sq((m.vsl - 1.20) / 0.06) + 0.5 * sq((INSTALL - 0.92) / 0.04);
}

int fit() {
    double* P[] = { &TR, &K_AB, &RE_X, &INSTALL, &CD0_SUB_SCALE, &CD0_SUP_SCALE, &K_SCALE };
    const double lo[] = { 0.98, 1.8, 0.0, 0.80, 0.8, 0.8, 0.7 };
    const double hi[] = { 1.30, 4.0, 1.2, 1.00, 1.8, 2.0, 2.2 };
    const char* name[] = { "TR", "K_AB", "RE_X", "INSTALL", "CD0_SUB_SCALE", "CD0_SUP_SCALE", "K_SCALE" };
    std::mt19937 rng(1);
    double cur = error(all());
    std::printf("start err %.2f\n", cur);
    double step = 0.10;
    for (int it = 0; it < 1500; ++it) {
        double old[7]; for (int i = 0; i < 7; ++i) old[i] = *P[i];
        std::normal_distribution<double> nd(0.0, step);
        int k = rng() % 7;
        for (int i = 0; i < 7; ++i) if (i == k || rng() % 3 == 0) *P[i] = clamp(*P[i] + nd(rng) * (hi[i] - lo[i]), lo[i], hi[i]);
        double e = error(all());
        if (e < cur) { cur = e; } else { for (int i = 0; i < 7; ++i) *P[i] = old[i]; }
        if (it % 300 == 299) { step *= 0.6; std::printf("iter %d err %.3f\n", it + 1, cur); }
    }
    Metrics m = all();
    std::printf("FIT err %.3f | climb %.0f  M36k %.2f  MSL %.2f  ceil %.0f  turn %.2f  accel %.1f  t40 %.2f\n",
                cur, m.climb, m.v36, m.vsl, m.ceil, m.sturn, m.accel, m.t40);
    for (int i = 0; i < 7; ++i) std::printf("  %s = %.3f\n", name[i], *P[i]);
    return 0;
}

int main(int argc, char** argv) {
    g_log_enabled = false;
    if (argc > 1 && std::strcmp(argv[1], "fit") == 0) return fit();

    Metrics m = all();
    std::printf("F-20A EFM vs Northrop published performance\n");
    std::printf("  %-46s %10s %12s\n", "", "model", "published");
    std::printf("  %-46s %10.0f %12s\n", "Sea-level climb, ft/min (15,820 lb, MAX)", m.climb, "52,800");
    std::printf("  %-46s %10.2f %12s\n", "Max Mach @ 36,000 ft", m.v36, "2.1");
    std::printf("  %-46s %10.0f %12s\n", "Combat ceiling (500 fpm), ft", m.ceil, "54,700");
    std::printf("  %-46s %10.1f %12s\n", "Sustained turn M0.8 / 15,000 ft, deg/s", m.sturn, "11.1");
    std::printf("  %-46s %10.1f %12s\n", "Accel M0.3 -> M0.9 @ 10,000 ft, s", m.accel, "28");
    std::printf("  %-46s %10.2f %12s\n", "Time to 40,000 ft from brake release, min", m.t40, "2.3");
    std::printf("  %-46s %10.1f %12s\n", "Instantaneous turn M0.75 / 15,000 ft, deg/s", m_inst_turn(4572, 0.75, W_COMBAT), "~20");
    std::printf("  %-46s %10.2f %12s\n", "Max Mach @ sea level (MAX)", m.vsl, "(~1.2)");
    std::printf("  %-46s %10.2f %12s\n", "Max Mach @ sea level (MIL)", m_vmax(0, false, W_COMBAT), "");
    std::printf("  %-46s %10.0f %12s\n", "Service ceiling (100 fpm), ft", m_ceiling(100), "");
    std::printf("  %-46s %10.2f %12s\n", "Combat T/W (installed MAX SLS / weight)", thrust_at(0, 0, true) / W_COMBAT, "1.1");
    for (double flap : { 0.0, 1.0 }) {
        double W = 6120.0 * G0, vs = 0;   // ~13,500 lb landing weight
        for (double V = 30; V < 120; V += 0.25) {
            double mach = V / 340.3, q = 0.5 * RHO0 * V * V;
            double c = cl_of_alpha(alpha_max(mach), mach, flap, 1.0) - 0.30 * stab_for_alpha(alpha_max(mach), mach);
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
