// Dynamic stability check for the F-20A EFM.
// Flies the real EFM code through a simple 6-DOF rigid-body integrator (same
// inertias as entry.lua), applies a 3 deg sideslip kick and a short pitch
// doublet, and reports damping of the lateral-directional (Dutch roll) and
// short-period modes at several flight conditions.
#include "../src/F20A_EFM.cpp"
#include <cstdio>
#include <vector>
#include <cstring>

using namespace f20;

struct Atm { double rho, a, p, T; };
static Atm isa(double h) {
    double T, p;
    if (h < 11000.0) { T = 288.15 - 0.0065 * h; p = 101325.0 * std::pow(T / 288.15, 5.2559); }
    else { T = 216.65; p = 22632.0 * std::exp(-G0 * (h - 11000.0) / (287.05 * T)); }
    return { p / (287.05 * T), std::sqrt(1.4 * 287.05 * T), p, T };
}

struct V3 { double x, y, z; };
static V3 cross(V3 a, V3 b) { return { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; }

// inertia from entry.lua: { Ixx roll, Iyy yaw, Izz pitch }
constexpr double IXX = 5500.0, IYY = 62000.0, IZZ = 58000.0;
constexpr double MASS = 7264.0;   // combat weight 16,015 lb

struct Result { double beta_ratio, beta_period, q_ratio; bool diverged; };

// R: body->world rotation (columns = body axes in world). World Y up.
struct Mat { double m[3][3]; };
static V3 mulT(const Mat& R, V3 v) {  // R^T v
    return { R.m[0][0] * v.x + R.m[1][0] * v.y + R.m[2][0] * v.z,
             R.m[0][1] * v.x + R.m[1][1] * v.y + R.m[2][1] * v.z,
             R.m[0][2] * v.x + R.m[1][2] * v.y + R.m[2][2] * v.z };
}
static void orthonormalize(Mat& R) {
    // Gram-Schmidt on columns
    for (int c = 0; c < 3; ++c) {
        for (int k = 0; k < c; ++k) {
            double d = 0; for (int r = 0; r < 3; ++r) d += R.m[r][c] * R.m[r][k];
            for (int r = 0; r < 3; ++r) R.m[r][c] -= d * R.m[r][k];
        }
        double n = 0; for (int r = 0; r < 3; ++r) n += R.m[r][c] * R.m[r][c];
        n = std::sqrt(n); for (int r = 0; r < 3; ++r) R.m[r][c] /= n;
    }
}

struct Step { double n_peak, n_final, n_cmd, t_bank90; double phi; };
int g_test = 0;            // 0 = sideslip kick / pitch pulse, 1 = pitch step, 2 = full roll
bool g_cas = true;
Step g_step;

Result run(double alt, double mach, bool verbose) {
    Atm at = isa(alt);
    double V = mach * at.a;
    ed_fm_release();
    ed_fm_hot_start_in_air();
    s.cas_on = g_cas;
    g_step = { 0, 0, 1, -1, 0 };
    ed_fm_set_atmosphere(alt, at.T, at.a, at.rho, at.p, 0, 0, 0);
    ed_fm_set_current_mass_state(MASS, 0, 0, 0, IXX, IYY, IZZ);

    // initial 1 g trim alpha (neutral stick gives the 1 g stabilator schedule)
    double q = 0.5 * at.rho * V * V;
    double cla = table(M_BP, CLA_T, NM, mach);
    double alpha = (MASS * G0 / (q * S_REF)) / cla;
    V3 v = { V * std::cos(alpha), -V * std::sin(alpha), 0 };
    V3 w = { 0, 0, 0 };
    Mat R = { { { std::cos(alpha), -std::sin(alpha), 0 }, { std::sin(alpha), std::cos(alpha), 0 }, { 0, 0, 1 } } };  // pitch = alpha (level)
    // throttle: crude speed hold to keep the test condition
    double thr = 0.75;

    const double dt = 0.004;
    std::vector<double> betas, qs;
    double t = 0;
    bool diverged = false;
    for (int i = 0; i < int(30.0 / dt); ++i, t += dt) {
        // perturbations
        double pitch_in = 0.0, roll_in = 0.0;
        if (g_test == 0) {
            if (std::fabs(t - 8.0) < dt / 2) v.z += V * std::sin(3.0 * DEG);   // sideslip kick
            pitch_in = (t > 20.0 && t < 20.5) ? 0.3 : 0.0;                     // pitch pulse
        } else if (g_test == 1) {
            pitch_in = (t > 5.0) ? 0.5 : 0.0;                                  // half-stick pull, held
            if (t > 5.0) {
                g_step.n_peak = std::max(g_step.n_peak, s.nz);
                if (t < 12.0) { g_step.n_final = s.nz; g_step.n_cmd = s.n_cmd; }
            }
        } else if (g_test == 2) {
            roll_in = (t > 5.0) ? 1.0 : 0.0;                                   // full right stick
            g_step.phi += (t > 5.0 ? w.x * dt : 0.0);
            double phi = g_step.phi / DEG;
            if (t > 5.0 && g_step.t_bank90 < 0 && phi >= 90.0) g_step.t_bank90 = t - 5.0;
            if (std::getenv("ROLLDBG") && int(t / dt) % int(0.25 / dt) == 0) std::printf("    t %.2f phi %.1f p %.1f ail %.1f\n", t, phi, w.x / DEG, s.ail / DEG);
            if (t > 9.0) break;
        }
        ed_fm_set_command(2001, float(pitch_in));   // EFM: +axis = stick back (verified in game)
        ed_fm_set_command(2002, float(roll_in));
        ed_fm_set_command(2004, float(1.0 - 2.0 * thr));

        ed_fm_set_current_state_body_axis(0, 0, 0, v.x, v.y, v.z, 0, 0, 0, 0, 0, 0, w.x, w.y, w.z, 0, 0, 0, 0, 0);
        ed_fm_simulate(dt);
        double fx, fy, fz, px, py, pz, mx, my, mz;
        ed_fm_add_local_force(fx, fy, fz, px, py, pz);
        ed_fm_add_local_moment(mx, my, mz);

        V3 g = mulT(R, { 0, -G0, 0 });
        V3 cw = cross(w, v);
        v.x += dt * (fx / MASS + g.x - cw.x);
        v.y += dt * (fy / MASS + g.y - cw.y);
        v.z += dt * (fz / MASS + g.z - cw.z);
        V3 Iw = { IXX * w.x, IYY * w.y, IZZ * w.z };
        V3 gy = cross(w, Iw);
        w.x += dt * (mx - gy.x) / IXX;
        w.y += dt * (my - gy.y) / IYY;
        w.z += dt * (mz - gy.z) / IZZ;
        // dR = R * skew(w)
        Mat dR{};
        for (int r = 0; r < 3; ++r) {
            dR.m[r][0] = R.m[r][1] * w.z - R.m[r][2] * w.y;
            dR.m[r][1] = R.m[r][2] * w.x - R.m[r][0] * w.z;
            dR.m[r][2] = R.m[r][0] * w.y - R.m[r][1] * w.x;
        }
        for (int r = 0; r < 3; ++r) for (int c = 0; c < 3; ++c) R.m[r][c] += dt * dR.m[r][c];
        orthonormalize(R);

        double Vn = std::sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
        thr = clamp(thr + 0.02 * (V - Vn) * dt, 0.0, 0.85);    // gentle auto-throttle
        double beta = std::asin(clamp(v.z / Vn, -1.0, 1.0));
        if (t >= 8.0 && t < 20.0) betas.push_back(beta / DEG);
        if (t >= 20.5 && t < 28.0) qs.push_back(w.z / DEG);
        if (std::fabs(beta) > 40 * DEG || !std::isfinite(beta)) { diverged = true; break; }
        if (verbose && i % int(0.5 / dt) == 0)
            std::printf("  t %5.1f  beta %6.2f  p %7.2f  r %7.2f  q %7.2f  V %5.0f\n", t, beta / DEG, w.x / DEG, -w.y / DEG, w.z / DEG, Vn);
    }
    Result res{ 0, 0, 0, diverged };
    if (diverged) return res;
    // Dutch roll: ratio of successive |beta| peaks, and period
    std::vector<std::pair<int, double>> peaks;
    for (size_t i = 1; i + 1 < betas.size(); ++i)
        if (std::fabs(betas[i]) > std::fabs(betas[i - 1]) && std::fabs(betas[i]) >= std::fabs(betas[i + 1]) && std::fabs(betas[i]) > 0.02)
            peaks.push_back({ int(i), std::fabs(betas[i]) });
    if (peaks.size() >= 3) {
        res.beta_ratio = peaks[2].second / peaks[0].second;          // one full cycle
        res.beta_period = (peaks[2].first - peaks[0].first) * dt;
    } else res.beta_ratio = peaks.size() ? 0.0 : 0.0;
    double qmax1 = 0, qmax2 = 0;
    for (size_t i = 0; i < qs.size(); ++i) { double a = std::fabs(qs[i]); if (i * dt < 2.0) qmax1 = std::max(qmax1, a); else if (i * dt < 6.0) qmax2 = std::max(qmax2, a); }
    res.q_ratio = qmax1 > 0 ? qmax2 / qmax1 : 0;
    return res;
}

double pitch_cost(bool print);
int main(int argc, char** argv) {
    if (argc > 1 && std::strcmp(argv[1], "tune") == 0) {
        g_log_enabled = false;
        double best = 1e9, bp = 0, bi = 0, bq = 0;
        for (double kq : { 0.3, 0.45, 0.6, 0.8, 1.0, 1.3, 1.6 })
        for (double kp : { 0.0, 0.01, 0.02, 0.04, 0.08 })
        for (double ki : { 0.01, 0.02, 0.04, 0.08, 0.15, 0.25 }) {
            CAS_KQ = kq; CAS_KP = kp; CAS_KI = ki;
            double c = pitch_cost(false);
            if (c < best) { best = c; bp = kp; bi = ki; bq = kq; std::printf("cost %.2f  KP %.3f KI %.3f KQ %.2f\n", c, kp, ki, kq); }
        }
        CAS_KP = bp; CAS_KI = bi; CAS_KQ = bq; pitch_cost(true);
        return 0;
    }
    g_log_enabled = false;
    bool verbose = argc > 1 && std::strcmp(argv[1], "v") == 0;
    // ---- CAS handling tests
    std::printf("Pitch step (half stick, 10,000 ft M0.7) and full-stick roll to 90 deg bank\n");
    for (int cas = 1; cas >= 0; --cas) {
        g_cas = cas != 0;
        for (auto c : { std::pair<double, double>{ 10000, 0.5 }, { 10000, 0.7 }, { 20000, 0.9 } }) {
            g_test = 1; run(c.first * 0.3048, c.second, false);
            Step ps = g_step;
            // time to 90 % of the settled g from the pitch log is approximated by the peak ratio
            g_test = 2; run(c.first * 0.3048, c.second, false);
            std::printf("  CAS %-3s %5.0f ft M%.1f : pitch step  peak %.2f g, settled %.2f g, overshoot %3.0f %% | roll 90 deg in %.2f s\n",
                        cas ? "ON" : "OFF", c.first, c.second, ps.n_peak, ps.n_final,
                        ps.n_final > 1.01 ? 100.0 * (ps.n_peak - ps.n_final) / (ps.n_final - 1.0) : 0.0, g_step.t_bank90);
        }
    }
    g_cas = true; g_test = 0;
    struct Cond { double alt_ft, mach; };
    Cond cs[] = { { 5000, 0.35 }, { 5000, 0.5 }, { 10000, 0.7 }, { 20000, 0.9 }, { 30000, 1.2 }, { 36000, 1.6 }, { 36000, 2.0 } };
    std::printf("Dutch roll: amplitude ratio after one cycle (<0.5 = well damped, >1 = divergent)\n");
    for (auto c : cs) {
        if (verbose) std::printf("--- %5.0f ft M%.2f\n", c.alt_ft, c.mach);
        Result r = run(c.alt_ft * 0.3048, c.mach, verbose);
        if (r.diverged) { std::printf("%6.0f ft M%.2f : DIVERGED\n", c.alt_ft, c.mach); continue; }
        double zeta = r.beta_ratio > 0 ? -std::log(r.beta_ratio) / std::sqrt(4 * PI * PI + std::pow(std::log(r.beta_ratio), 2)) : 1.0;
        std::printf("%6.0f ft M%.2f : beta cycle ratio %.2f  period %.1f s  zeta %.2f | pitch residual %.2f\n",
                    c.alt_ft, c.mach, r.beta_ratio, r.beta_period, zeta, r.q_ratio);
    }
    return 0;
}

// ---- pitch CAS gain search: dyn_check tune
struct PitchScore { double cost; };
double pitch_cost(bool print) {
    double cost = 0;
    for (auto c : { std::pair<double, double>{ 10000, 0.5 }, { 10000, 0.7 }, { 20000, 0.9 }, { 30000, 1.2 } }) {
        g_test = 1; g_cas = true; run(c.first * 0.3048, c.second, false);
        Step ps = g_step;
        double ov = ps.n_final > 1.05 ? (ps.n_peak - ps.n_final) / (ps.n_final - 1.0) : 1.0;
        double track = (ps.n_final - ps.n_cmd) / std::max(ps.n_cmd - 1.0, 0.5);
        cost += std::pow(std::max(0.0, ov - 0.10) / 0.10, 2) + std::pow(track / 0.10, 2);
        if (print) std::printf("    %5.0f ft M%.1f  cmd %.2f g  settled %.2f g  peak %.2f g  overshoot %.0f %%\n",
                               c.first, c.second, ps.n_cmd, ps.n_final, ps.n_peak, 100 * ov);
    }
    return cost;
}
