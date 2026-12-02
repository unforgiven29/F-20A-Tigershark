// F-20A Tigershark External Flight Model (EFM) for DCS World
// ---------------------------------------------------------------------------
// 6-DOF aerodynamics + single General Electric F404-GE-100.
//
// EVIDENCE STATUS (see Docs/FM_AUDIT.md for the full parameter inventory):
//   * No original Northrop / AEDC 16T force-and-moment tables are publicly available.
//     The CL/CD/Cm tables below are ENGINEERING ESTIMATES for the F-20 planform
//     (S = 200 ft^2, F-5-family wing with enlarged LEX), not measured data.
//   * Only a small set of scale factors (thrust lapse, installation loss, CD0 and
//     induced-drag scales) is fitted, by EFM/test/perf_check, to Northrop-published
//     performance points (Reagan Library / NB 83-486 facts summary):
//       sea-level climb 53,800 ft/min        time to 40,000 ft 2.3 min
//       sustained turn 13.1 deg/s M0.8/15k, 7.6 deg/s M0.9/30k, 5.3 deg/s M1.2/30k
//       acceleration M0.3-0.9 @10k in 28 s, M0.9-1.2 @30k in 28 s
//       combat weight 16,015 lb (50 % fuel, 2 x AIM-9)
//     Test conditions (stores, atmosphere, thrust rating) for those points are not
//     published; standard day, clean + 2 AIM-9 (drag neglected) is assumed.
//   * AoA above +16 deg is outside the publicly reported AEDC 16T test range and
//     is EXTRAPOLATED (marked "EXTRAPOLATION" below).
//   * Engine: 17,000 lbf class max AB / ~10,600 lbf MIL, SL static, uninstalled.
// Geometry: S = 18.6 m^2 (200 ft^2), b = 8.13 m, MAC = 2.36 m.
//
// Body axes (DCS): X forward, Y up, Z right.
//   +Mx = roll right, +Mz = pitch nose-up, +My = yaw nose-LEFT.
// ---------------------------------------------------------------------------
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <set>
#include <string>

#define EXPORT_ED_FM_PHYSICS_IMP extern "C" __declspec(dllexport)
#include "FM/wHumanCustomPhysicsAPI_ImplementationDeclare.h"

namespace f20 {

constexpr double PI = 3.14159265358979323846;
constexpr double DEG = PI / 180.0;
constexpr double RHO0 = 1.225;
constexpr double G0 = 9.80665;

// ---------------- Airframe geometry ----------------
constexpr double S_REF = 18.6;
constexpr double B_REF = 8.13;
constexpr double C_REF = 2.36;

// ---------------- Engine: F404-GE-100 ----------------
double T_AB_SLS = 75600.0;    // N, 17,000 lbf
double T_MIL_SLS = 47200.0;   // N, ~10,600 lbf
constexpr double T_IDLE_SLS = 3200.0;  // N
constexpr double TSFC_MIL = 2.30e-5;   // kg/(N s)  (0.81 lb/lbf/h)
constexpr double TSFC_AB = 5.00e-5;    // kg/(N s)  (1.77 lb/lbf/h)
constexpr double EMPTY_MASS = 5965.0;          // 13,150 lb incl. pilot (Config/aircraft.lua, derived from manual p 1-2)
constexpr double GUN_AMMO_MASS = 145.0;        // 2 x 280 rds M39 20 mm
constexpr double AIM9_PAIR_MASS = 172.0;       // 2 x AIM-9 on the tips: inside the fitted clean drag (combat config)
// Internal fuel system (NTM 1F-20A-1 p 1-19, fig 1-12): forward tank 1,747 lb, aft tank (4 cells) 2,768 lb.
// AUTO feed: 1,500 lb from the aft tank first, then both tanks to 150 lb in the aft tank; 30 s later the aft
// shutoff valve closes and the forward tank feeds the rest. Aft low-level light 10 s after 150 lb aft; forward
// low-level light at 700 lb forward. Tank centroid stations are ESTIMATES (body x, m).
constexpr double FWD_CAP = 1747.0 * 0.45359237, AFT_CAP = 2768.0 * 0.45359237;
constexpr double FWD_TANK_X = 0.40, AFT_TANK_X = -1.90;
constexpr double AFT_FIRST = 1500.0 * 0.45359237, AFT_RESERVE = 150.0 * 0.45359237, FWD_LOW = 700.0 * 0.45359237;
constexpr double MAX_INTERNAL_FUEL = 2048.0;   // 4,515 lb fully serviced (NTM 1F-20A-1 fig 1-12; 4,400 lb usable)

template <class T> T clamp(T v, T lo, T hi) { return std::max(lo, std::min(hi, v)); }
inline double lerp(double a, double b, double t) { return a + (b - a) * t; }

double table(const double* xs, const double* ys, int n, double x) {
    if (x <= xs[0]) return ys[0];
    if (x >= xs[n - 1]) return ys[n - 1];
    for (int i = 1; i < n; ++i)
        if (x < xs[i]) return lerp(ys[i - 1], ys[i], (x - xs[i - 1]) / (xs[i] - xs[i - 1]));
    return ys[n - 1];
}

double approach(double v, double target, double rate, double dt) {
    double d = target - v, s = rate * dt;
    return (std::fabs(d) <= s) ? target : v + (d > 0 ? s : -s);
}

// ======================= Air data =======================
// Calibrated airspeed (kt) from Mach and static pressure (subsonic isentropic / Rayleigh pitot).
double kias_of(double mach, double p) {
    double qc;
    if (mach <= 1.0) qc = p * (std::pow(1.0 + 0.2 * mach * mach, 3.5) - 1.0);
    else qc = p * (166.92158 * std::pow(mach, 7.0) / std::pow(7.0 * mach * mach - 1.0, 2.5) - 1.0);
    return 661.4786 * std::sqrt(5.0 * (std::pow(qc / 101325.0 + 1.0, 2.0 / 7.0) - 1.0));
}
double press_alt_ft(double p) { return (1.0 - std::pow(p / 101325.0, 0.190263)) * 145366.45; }

// ======================= Wing flaps (NTM 1F-20A-1 figs 1-22 / 1-23, pp 1-40..1-43) =======================
// Positions UP, 1/4, 1/2, 3/4, FULL with leading/trailing edge deflections in degrees.
enum FlapPos { FLAP_UP = 0, FLAP_QTR, FLAP_HALF, FLAP_3QTR, FLAP_FULL };
const double FLAP_LE_DEG[5] = { 0, 0, 12, 18, 24 };
const double FLAP_TE_DEG[5] = { 0, 8, 8, 16, 20 };
constexpr double LE_MAX_DEG = 24.0, TE_MAX_DEG = 20.0;
// Flap lever (throttle quadrant): EMERG UP / THUMB SW / FULL.  Thumb switch: UP / FXD / AUTO.
enum FlapLever { LEVER_EMERG_UP = 0, LEVER_THUMB_SW, LEVER_FULL };
enum FlapThumb { THUMB_UP = 0, THUMB_FXD, THUMB_AUTO };
struct FlapLogic { bool l1 = false, l2 = false, high_alt = false; };   // hysteresis memory

// AUTO schedule (fig 1-23, read from the chart): true AoA thresholds with hysteresis
//   flaps out:  >= 4.3 deg increasing, retract below 1.4 deg decreasing
//   high level: >= 8.5 deg increasing, back below 6.9 deg decreasing
//   speed bands: < 200 KIAS, 200-325 KIAS, 325-550 KIAS; UP at/above 550 KIAS or 0.95 IMN
// FXD: HALF below 25,000 ft (increasing) / 23,000 ft (decreasing), else 1/4; UP above 550 KIAS / 0.95 IMN.
// AUTO goes FULL whenever the landing gear is down.
int flap_schedule(int lever, int thumb, double kias, double imn, double alpha_deg, double alt_ft, bool gear_down, FlapLogic& m) {
    if (lever == LEVER_EMERG_UP) return FLAP_UP;
    if (lever == LEVER_FULL) return FLAP_FULL;
    if (thumb == THUMB_UP) return FLAP_UP;
    m.l1 = m.l1 ? alpha_deg > 1.4 : alpha_deg >= 4.3;
    m.l2 = m.l2 ? alpha_deg > 6.9 : alpha_deg >= 8.5;
    m.high_alt = m.high_alt ? alt_ft > 23000.0 : alt_ft >= 25000.0;
    bool fast = kias >= 550.0 || imn >= 0.95;
    if (thumb == THUMB_FXD) return fast ? FLAP_UP : (m.high_alt ? FLAP_QTR : FLAP_HALF);
    if (gear_down) return FLAP_FULL;
    if (fast || !m.l1) return FLAP_UP;
    if (!m.l2) return kias < 200.0 ? FLAP_3QTR : FLAP_HALF;
    return kias < 200.0 ? FLAP_FULL : (kias < 325.0 ? FLAP_3QTR : FLAP_HALF);
}

// ======================= Aerodynamic data (per Mach) =======================
const double M_BP[] = { 0.0, 0.4, 0.6, 0.8, 0.9, 0.95, 1.0, 1.05, 1.1, 1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.5 };
constexpr int NM = sizeof(M_BP) / sizeof(M_BP[0]);
// zero-lift drag (clean), incl. wave drag of the area-ruled F-20 fuselage
double CD0_T[NM] = { 0.0175, 0.0175, 0.0176, 0.0182, 0.0200, 0.0245, 0.0330, 0.0375, 0.0385, 0.0380,
                     0.0360, 0.0340, 0.0322, 0.0306, 0.0300, 0.0300 };
// lift-curve slope, per rad
const double CLA_T[NM] = { 3.50, 3.55, 3.65, 3.90, 4.05, 4.10, 4.00, 3.80, 3.60, 3.30, 2.90, 2.55, 2.30, 2.10, 1.95, 1.75 };
// induced-drag factor k (CD = CD0 + k CL^2)
const double K_T[NM] = { 0.120, 0.120, 0.122, 0.128, 0.135, 0.145, 0.165, 0.185, 0.200, 0.225, 0.265, 0.305,
                         0.345, 0.385, 0.425, 0.48 };
// static pitch stability Cm_alpha (per rad), aft shift of the aerodynamic centre when supersonic
const double CMA_T[NM] = { -0.30, -0.30, -0.31, -0.34, -0.38, -0.44, -0.55, -0.68, -0.78, -0.85, -0.88, -0.86,
                           -0.82, -0.78, -0.74, -0.70 };
// stabilator pitch effectiveness Cm_de (per rad)
const double CMDE_T[NM] = { -1.10, -1.10, -1.12, -1.15, -1.15, -1.10, -0.95, -0.85, -0.80, -0.74, -0.66, -0.58,
                            -0.52, -0.47, -0.43, -0.40 };
// max lift coefficient (clean) - F-20 LE/TE manoeuvre flaps scheduled automatically
const double CLMAX_T[NM] = { 1.55, 1.55, 1.46, 1.30, 1.18, 1.10, 1.05, 1.02, 1.00, 0.98, 0.95, 0.92, 0.90, 0.88,
                             0.86, 0.84 };

// ======================= Engine thrust model =======================
// Mattingly installed-thrust lapse for an afterburning low-bypass turbofan:
//   theta0 = (T/T_SL)(1 + 0.2 M^2),  delta0 = (p/p_SL)(1 + 0.2 M^2)^3.5
//   MAX: T/T_SLS = delta0 * (1 - K_AB  * (theta0 - TR)/theta0)   for theta0 > TR, else delta0
//   MIL: T/T_SLS = delta0 * (1 - K_MIL * (theta0 - TR)/theta0)   for theta0 > TR, else delta0
// TR (throttle ratio), K_* and the installation factor are calibrated by EFM/test/perf_check.
double TR = 0.980, K_AB = 2.049, K_MIL = 3.8, INSTALL = 0.945;   // fitted by perf_check (Northrop data)
double RE_X = 0.258;   // extra high-altitude (low-Reynolds) loss above the tropopause: (p/p11)^RE_X
double CD0_SUB_SCALE = 0.800, CD0_SUP_SCALE = 1.283;   // fitted by perf_check (Northrop data)
double CAS_KP = 0.0, CAS_KI = 0.020, CAS_KQ = 1.30;   // pitch CAS gains (tuned by dyn_check)
// Induced-drag scales (subsonic <= M0.85, supersonic >= M1.1, blended between), fitted to the
// three Northrop sustained-turn points (values printed by `perf_check fit`).
double K_SCALE = 0.945, K_SUP_SCALE = 0.741;

double thrust_ratio(double mach, double p, double T, bool ab) {
    double tt = 1.0 + 0.2 * mach * mach;
    double theta0 = (T / 288.15) * tt;
    double delta0 = (p / 101325.0) * std::pow(tt, 3.5);
    double k = ab ? K_AB : K_MIL;
    double r = (theta0 > TR) ? delta0 * (1.0 - k * (theta0 - TR) / theta0) : delta0;
    double re = (p < 22632.0) ? std::pow(p / 22632.0, RE_X) : 1.0;
    return std::max(0.0, r) * INSTALL * re;
}

// ======================= State =======================
struct Vec3 { double x = 0, y = 0, z = 0; };

struct State {
    double rho = RHO0, a = 340.3, alt = 0, temp = 288.15, press = 101325.0, ground_h = 0;
    Vec3 v_body, wind_body, omega;
    double alpha = 0, beta = 0, V = 0, mach = 0, qbar = 0;
    double mass = 7300;
    Vec3 cg;

    double in_pitch = 0, in_roll = 0, in_yaw = 0, in_throttle = 0;
    double trim_pitch = 0, trim_roll = 0, trim_yaw = 0;
    double kb_pitch = 0, kb_roll = 0, kb_yaw = 0;
    double brake_l = 0, brake_r = 0, brake_kb = 0;

    double stab = 0, ail = 0, rud = 0, lef = 0;   // lef = leading-edge flap, fraction of 24 deg
    double gear_cmd = 1, gear = 1;
    double flap = 0;                     // trailing-edge flap, fraction of 20 deg
    int flap_lever = LEVER_THUMB_SW, flap_thumb = THUMB_AUTO, flap_pos = FLAP_UP;
    FlapLogic flap_logic;
    double rud_trim = 0;                 // rudder trim through the yaw CAS, rad (+/-4 deg)
    // electric stick trim (NTM p 1-45: trim button moves the neutral stick position) and YAW TRIM knob:
    // direction held (-1/0/+1) and the time since the last trim command (keys repeat while held)
    int trim_p_dir = 0, trim_r_dir = 0, trim_y_dir = 0;
    double trim_p_age = 1, trim_r_age = 1, trim_y_age = 1;
    double sbrake_cmd = 0, sbrake = 0;
    bool engine_on = true, starting = false;
    double rpm = 0.70, ab = 0;
    double thrust = 0, fuel_flow = 0;
    double fuel = MAX_INTERNAL_FUEL, ext_fuel = 0, fuel_burned_pending = 0;
    double fuel_fwd = FWD_CAP, fuel_aft = AFT_CAP, aft_used = 0, aft_reserve_t = 0;
    double pend_fwd = 0, pend_aft = 0;
    bool aft_closed = false, aft_low = false, fwd_low = false, manual_aft = false;
    // external tanks by DCS station index; is_cl marks the centreline tank (fed last, manual p 1-19)
    static constexpr int MAX_ST = 16;
    double ext[MAX_ST] = {};
    bool ext_cl[MAX_ST] = {};
    bool wow = true;
    double wow_timer = 0;
    bool unlimited_fuel = false, immortal = false;
    double nz = 1.0;
    // Control Augmentation System (dual-channel digital CAS, mixed with the mechanical controls)
    bool cas_on = true;
    double cas_pitch_int = 0.0, cas_pitch = 0.0, cas_roll = 0.0, cas_yaw = 0.0;
    double r_washout = 0.0;
    double n_cmd = 1.0;

    Vec3 force, moment;
};
State s;
#include "F20A_Systems.h"

// ======================= Input logging (diagnostics) =======================
FILE* g_log = nullptr;
bool g_log_enabled = true;   // test programs switch this off
std::set<int> g_seen;
int g_axis_log_budget = 60;

void log_open() {
    if (g_log || !g_log_enabled) return;
    const char* up = std::getenv("USERPROFILE");
    if (!up) return;
    char path[512];
    std::snprintf(path, sizeof(path), "%s\\Saved Games\\DCS\\Logs\\F20A_EFM.log", up);
    g_log = std::fopen(path, "w");
    if (g_log) { std::fprintf(g_log, "F-20A EFM log opened\n"); std::fflush(g_log); }
}
void log_cmd(int command, float value) {
    log_open();
    if (!g_log) return;
    bool first = g_seen.insert(command).second;
    bool axis = command >= 2000 && command < 3000;
    if (first || (axis && g_axis_log_budget > 0 && std::fabs(value) > 0.05f)) {
        if (!first && axis) --g_axis_log_budget;
        std::fprintf(g_log, "cmd %d value %.3f%s\n", command, value, first ? "  (first)" : "");
        std::fflush(g_log);
    }
}

// ======================= Aerodynamics =======================
// Max usable AoA per Mach (deg). EXTRAPOLATION: the only public wind-tunnel range is
// AEDC 16T, alpha -4..+16 deg, beta +/-2 deg (10 % F-5G model). Values above 16 deg are
// estimates based on the qualitative Northrop claim of departure resistance (enlarged LEX,
// shark nose). "Unrestricted AoA" marketing is NOT taken to mean unlimited AoA.
const double AMAX_T[NM] = { 33, 33, 31, 26, 22, 20, 18, 17, 16, 16, 15, 15, 15, 15, 15, 15 };

double alpha_max(double mach) { return table(M_BP, AMAX_T, NM, mach) * DEG; }

// Lift: linear up to half of max AoA, then LERX vortex lift rounds off to CLmax
// at alpha_max; beyond it lift decays slowly (no abrupt stall).
// le, te = leading / trailing edge flap deflection as a fraction of 24 / 20 deg.
// Flap lift/drag increments are ESTIMATES (no F-20 flap aero data public); the deflections are from the manual.
double cl_of_alpha(double alpha, double mach, double te, double le) {
    double cla = table(M_BP, CLA_T, NM, mach);
    double clmax = table(M_BP, CLMAX_T, NM, mach) + 0.12 * le + 0.25 * te;
    double am = alpha_max(mach);
    double a = std::fabs(alpha), sgn = alpha >= 0 ? 1.0 : -1.0;
    double al = std::min(0.5 * am, 0.85 * clmax / cla);   // end of the linear range
    double cl_lin = cla * al;
    double cl;
    if (a < al) cl = cla * a;
    else if (a < am) {
        double tt = (a - al) / (am - al);
        cl = cl_lin + (clmax - cl_lin) * (1.0 - (1.0 - tt) * (1.0 - tt));
    } else {
        double tt = clamp((a - am) / (25.0 * DEG), 0.0, 1.0);
        cl = lerp(clmax, 1.05 * std::sin(2.0 * a), tt);
    }
    return sgn * cl + 0.18 * te * (a < am ? 1.0 : 0.5);
}

double cd_total(double cl, double alpha, double mach, double gear, double te, double sbrake, double le = 0.0) {
    double cd0 = table(M_BP, CD0_T, NM, mach) * lerp(CD0_SUB_SCALE, CD0_SUP_SCALE, clamp((mach - 0.85) / 0.25, 0.0, 1.0));
    double k = table(M_BP, K_T, NM, mach) * lerp(K_SCALE, K_SUP_SCALE, clamp((mach - 0.85) / 0.25, 0.0, 1.0))
               * (1.0 - 0.12 * le);   // LE flap delays leading-edge separation (estimate)
    double sep = std::max(0.0, std::fabs(alpha) - alpha_max(mach));
    return cd0 + k * cl * cl + 1.2 * sep * sep + 0.020 * gear + 0.040 * te * te + 0.005 * le + 0.055 * sbrake;
}

double cm_static(double alpha, double mach, double stab) {
    double cma = table(M_BP, CMA_T, NM, mach);
    double cmde = table(M_BP, CMDE_T, NM, mach);
    double cm = 0.008 + cma * alpha + cmde * stab;
    double am = alpha_max(mach);
    if (std::fabs(alpha) > am) cm -= 0.15 * (alpha - (alpha > 0 ? am : -am));  // mild, departure-resistant
    return cm;
}

// Stabilator angle that trims a given alpha (used for control-authority scheduling).
double stab_for_alpha(double alpha, double mach) {
    double cma = table(M_BP, CMA_T, NM, mach);
    double cmde = table(M_BP, CMDE_T, NM, mach);
    return -(0.008 + cma * alpha) / cmde;
}

void compute_aero(double dt) {
    double pitch_cmd = clamp(s.in_pitch + s.kb_pitch + s.trim_pitch, -1.0, 1.0);
    double roll_cmd = clamp(s.in_roll + s.kb_roll + s.trim_roll, -1.0, 1.0);
    double yaw_cmd = clamp(s.in_yaw + s.kb_yaw + s.trim_yaw, -1.0, 1.0);

    Vec3 v{ s.v_body.x - s.wind_body.x, s.v_body.y - s.wind_body.y, s.v_body.z - s.wind_body.z };
    s.V = std::sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
    s.mach = s.V / s.a;
    s.qbar = 0.5 * s.rho * s.V * s.V;
    if (s.V > 1.0) {
        s.alpha = std::atan2(-v.y, v.x);
        s.beta = std::asin(clamp(v.z / s.V, -1.0, 1.0));
    } else { s.alpha = s.beta = 0; }

    double q = s.omega.z, p = s.omega.x, r = -s.omega.y;

    // =====================================================================================
    // Flight controls. Per Northrop documentation the F-20 flew "through a combination of
    // pilot-commanded mechanical inputs and the dual digital three-axis Control Augmentation
    // System (CAS) commanded by the Flight Control Electronics Set (FCES)". The airframe stayed
    // conventionally stable and had no AoA/g limiter. The mechanical path below is the
    // F-5-family stabilator/aileron/rudder linkage; the CAS adds authority-limited commands on
    // top of it (it was introduced to cure the F-5E's sluggish pitch response). Gains are not
    // published; they are tuned to MIL-F-8785C level-1 targets (see EFM/test/dyn_check).
    // =====================================================================================
    double W = s.mass * G0;
    double cla = table(M_BP, CLA_T, NM, s.mach);
    bool airborne = !s.wow && s.qbar > 3000.0;
    double qsched = clamp(20000.0 / std::max(s.qbar, 1.0), 0.25, 3.0);   // gain schedule with dynamic pressure

    // ---- Pitch, mechanical path: q-scheduled gearing (ratio changer); full aft stick ~10 g / max AoA.
    double a_lim = std::min(alpha_max(s.mach) + 2.0 * DEG, s.qbar > 50.0 ? (10.0 * W / (s.qbar * S_REF)) / cla : 1.0);
    double stab_nose_up = clamp(stab_for_alpha(a_lim, s.mach), -25.0 * DEG, 0.0);   // negative = TE up
    double stab_nose_dn = 10.0 * DEG;
    double a_trim0 = s.qbar > 50.0 ? (W / (s.qbar * S_REF)) / cla : 0.0;
    double stab_1g = clamp(stab_for_alpha(a_trim0, s.mach), -25.0 * DEG, 10.0 * DEG);
    if (!airborne) { stab_nose_up = -25.0 * DEG; stab_1g = 0.0; }
    double stab_mech = pitch_cmd >= 0 ? lerp(stab_1g, stab_nose_up, pitch_cmd)
                                      : lerp(stab_1g, stab_nose_dn, -pitch_cmd);
    // NTM 1F-20A-1 p 1-45: "Full rudder deflection, 50% of aileron, and 60% of horizontal tail authority
    // are available from the hydromechanical system. The remainder ... is provided by the CAS."
    // Horizontal tail travel +10/-25 deg (35 deg, ESTIMATE) -> mechanical 60 % = 21 deg, CAS 40 % = 14 deg.
    constexpr double STAB_MECH_UP = -15.0 * DEG, STAB_MECH_DN = 6.0 * DEG, STAB_CAS_AUTH = 14.0 * DEG;
    stab_mech = clamp(stab_mech, STAB_MECH_UP, STAB_MECH_DN);

    // ---- Pitch CAS: C* law (blend of normal load factor and pitch rate), PI, 40 % (14 deg) authority.
    // Manual: acceleration feedback, little or no trim needed gear-up (integrator), lateral-stick crossfeed
    // limits load-factor excursions in high roll-rate manoeuvres. Gains are tuned (dyn_check), not published.
    if (s.cas_on && airborne && pitch_cas_ok()) {
        constexpr double VCO = 120.0;                              // C* crossover speed, m/s
        double n_up = std::min(9.0, clamp(s.qbar * S_REF * table(M_BP, CLMAX_T, NM, s.mach) / W, 1.0, 9.0));
        n_up = 1.0 + (n_up - 1.0) * (1.0 - 0.25 * clamp((std::fabs(p) - 90.0 * DEG) / (90.0 * DEG), 0.0, 1.0));   // roll crossfeed
        double n_cmd = pitch_cmd >= 0 ? 1.0 + pitch_cmd * (n_up - 1.0) : 1.0 + pitch_cmd * 4.0;   // -3 g full forward
        double cstar = s.nz + VCO / G0 * q;
        double cstar_cmd = n_cmd + VCO / G0 * (G0 * (n_cmd - 1.0) / std::max(s.V, 50.0));   // steady-pull pitch rate
        s.n_cmd = n_cmd;
        double err = cstar_cmd - cstar;
        s.cas_pitch_int = clamp(s.cas_pitch_int + CAS_KI * qsched * err * dt, -STAB_CAS_AUTH, STAB_CAS_AUTH);
        s.cas_pitch = clamp(-(CAS_KP * qsched * err + s.cas_pitch_int) + CAS_KQ * qsched * q, -STAB_CAS_AUTH, STAB_CAS_AUTH);   // nose-up = negative stab
    } else { s.cas_pitch_int = 0.0; s.cas_pitch = 0.0; }
    double stab_target = stab_mech + s.cas_pitch + 0.06 * q;      // + mechanical pitch damper
    const double hf = hyd_ctrl_factor();                       // hydraulic power available to the actuators
    s.stab = approach(s.stab, clamp(stab_target, -25 * DEG, 10 * DEG), 40 * DEG * hf, dt);

    // ---- Roll: hydromechanical ailerons = 50 % of authority; "high authority" series roll CAS supplies the
    // other 50 % (feed-forward of stick + roll-rate feedback). CAS off: half authority (manual p 1-47:
    // sufficient for manoeuvring and landing, not for maximum roll rates). Total travel 25 deg = ESTIMATE.
    double ail_max = 25.0 * DEG * clamp(std::sqrt(15000.0 / std::max(s.qbar, 1.0)), 0.30, 1.0);
    double ail_mech = 0.5 * roll_cmd * ail_max;
    if (s.cas_on && airborne && roll_cas_ok()) {
        double p_cmd = roll_cmd * 200.0 * DEG;                     // ~200 deg/s full stick (ESTIMATE)
        s.cas_roll = clamp(0.5 * roll_cmd * ail_max + 0.03 * qsched * (p_cmd - p), -0.5 * ail_max, 0.5 * ail_max);
    } else s.cas_roll = 0.0;
    s.ail = approach(s.ail, clamp(ail_mech + s.cas_roll, -25 * DEG, 25 * DEG), 90 * DEG * hf, dt);

    // ---- Yaw: full rudder from the hydromechanical system; series yaw CAS (manual p 1-47) uses pedal position,
    // yaw rate and lateral acceleration feedback, roll-stick -> rudder interconnect, and limits total rudder
    // deflection as a function of airspeed (vertical tail loads). It also carries rudder trim (+/-4 deg).
    double rud_max = 30.0 * DEG * clamp(std::sqrt(30000.0 / std::max(s.qbar, 1.0)), 0.25, 1.0);
    s.r_washout += (r - s.r_washout) * clamp(dt / 1.0, 0.0, 1.0);   // 1 s washout: steady turns are not opposed
    double r_hp = r - s.r_washout;
    if (s.cas_on && airborne && yaw_cas_ok()) {
        double ari = 0.20 * roll_cmd * ail_max * clamp(s.alpha / (10.0 * DEG), 0.0, 2.0);   // roll stick -> rudder at AoA
        s.cas_yaw = clamp(-0.35 * qsched * r_hp + 0.60 * s.beta + ari + s.rud_trim, -10.0 * DEG, 10.0 * DEG);
    } else s.cas_yaw = airborne ? clamp(-0.30 * r, -10.0 * DEG, 10.0 * DEG) : 0.0;   // CAS off: basic damper
    double rud_cmd = yaw_cmd * 30.0 * DEG + s.cas_yaw;
    if (s.cas_on && airborne && yaw_cas_ok()) rud_cmd = clamp(rud_cmd, -rud_max, rud_max);   // yaw CAS airspeed limit
    s.rud = approach(s.rud, clamp(rud_cmd, -30 * DEG, 30 * DEG), 60 * DEG * hf, dt);

    // ---- wing flaps: DADU schedule (manual figs 1-22/1-23). Actuator rate ~8 deg/s is an ESTIMATE.
    {
        double kias = kias_of(s.mach, s.press);
        s.flap_pos = flap_schedule(s.flap_lever, s.flap_thumb, kias, s.mach, s.alpha / DEG,
                                   press_alt_ft(s.press), s.gear_cmd > 0.5, s.flap_logic);
        s.lef = approach(s.lef, FLAP_LE_DEG[s.flap_pos] / LE_MAX_DEG, 8.0 / LE_MAX_DEG, dt);
        s.flap = approach(s.flap, FLAP_TE_DEG[s.flap_pos] / TE_MAX_DEG, 8.0 / TE_MAX_DEG, dt);
    }
    // speed brake: 45 deg full (30 deg with a centreline store), variable position (manual p 1-40)
    if (util_ok()) s.sbrake = approach(s.sbrake, s.sbrake_cmd, 0.5, dt);   // utility hydraulics

    s.force = {}; s.moment = {};
    if (s.V < 1.0) return;

    double cl = cl_of_alpha(s.alpha, s.mach, s.flap, s.lef) - 0.30 * s.stab;
    double hag = s.alt - s.ground_h;
    double ge = (hag < B_REF) ? 1.0 - 0.45 * std::exp(-4.0 * hag / B_REF) : 1.0;
    double cd = cd_total(cl, s.alpha, s.mach, s.gear, s.flap, s.sbrake, s.lef);
    // External stores: DCS does not apply store drag to an EFM. ESTIMATE: +0.0040 CD0 per 1,000 kg of
    // stores beyond the 2 x AIM-9 combat configuration (order of a 275 gal tank / Mk-82 Cx_pil), x1.5 supersonic.
    {
        double stores = std::max(0.0, s.mass - EMPTY_MASS - s.fuel - GUN_AMMO_MASS - AIM9_PAIR_MASS);
        cd += 0.0040 * stores / 1000.0 * (s.mach > 1.0 ? 1.5 : 1.0);
    }
    cd -= (1.0 - ge) * table(M_BP, K_T, NM, s.mach) * cl * cl;
    double cy = -0.95 * s.beta + 0.18 * s.rud;

    double hat = C_REF / (2.0 * s.V), hatb = B_REF / (2.0 * s.V);
    // flaps and speed brake are interconnected with the horizontal tail to minimise trim change (manual
    // pp 1-40, 1-41), so only small residual pitching moments remain.
    double cm = cm_static(s.alpha, s.mach, s.stab) - 7.0 * q * hat - 0.005 * s.flap + 0.005 * s.sbrake;

    double ail_eff = (1.0 - clamp((std::fabs(s.alpha) - 20 * DEG) / (15 * DEG), 0.0, 0.7)) * (s.mach > 1.0 ? 0.70 : 1.0);
    double cl_roll = -0.08 * s.beta + 0.085 * s.ail * ail_eff - 0.40 * p * hatb + 0.02 * s.rud;
    double cnb = 0.13 * (s.mach > 1.6 ? 0.75 : 1.0) * (1.0 - clamp((std::fabs(s.alpha) - 22 * DEG) / (15 * DEG), 0.0, 0.8));
    double cn = cnb * s.beta + 0.11 * s.rud - 0.30 * r * hatb - 0.01 * s.ail;

    double L = cl * s.qbar * S_REF, D = cd * s.qbar * S_REF, Y = cy * s.qbar * S_REF;
    double ca = std::cos(s.alpha), sa = std::sin(s.alpha), cb = std::cos(s.beta);
    s.force.x = -D * ca * cb + L * sa;
    s.force.y = L * ca + D * sa;
    s.force.z = Y - D * std::sin(s.beta);
    s.moment.x = cl_roll * s.qbar * S_REF * B_REF;
    s.moment.z = cm * s.qbar * S_REF * C_REF;
    s.moment.y = -cn * s.qbar * S_REF * B_REF;
    s.nz = s.force.y / std::max(W, 1.0);
}

// ======================= Engine =======================
double engine_thrust(double thr, double rpm, double ab_frac, double mach, double p, double T, bool on) {
    if (!on) return 0.0;
    double n = clamp((rpm - 0.70) / 0.30, 0.0, 1.0);
    double mil = T_MIL_SLS * thrust_ratio(mach, p, T, false);
    double idle = T_IDLE_SLS * (p / 101325.0);
    double dry = lerp(idle, mil, std::pow(n, 1.5));
    double wet = T_AB_SLS * thrust_ratio(mach, p, T, true);
    return dry + ab_frac * std::max(0.0, wet - mil);
}

void compute_engine(double dt) {
    double thr = clamp(s.in_throttle, 0.0, 1.0);
    // fuel starvation: the engine flames out when no tank can feed it (trapped aft reserve in AUTO)
    bool feed_ok = s.fuel_fwd > 0.0 || (s.fuel_aft > 0.0 && (!s.aft_closed || s.manual_aft));
    if (!feed_ok && !s.unlimited_fuel) s.engine_on = false;
    double rpm_target;
    if (s.engine_on) rpm_target = 0.70 + 0.30 * std::min(thr / 0.80, 1.0);
    else if (s.starting) rpm_target = 0.72;
    else rpm_target = std::min(0.15, s.V / 400.0);
    if (s.starting && s.rpm >= 0.60) { s.engine_on = true; s.starting = false; }
    double spool = (s.rpm < 0.70) ? 0.035 : (rpm_target > s.rpm ? 0.12 : 0.18);   // F404: idle->MIL ~4 s
    s.rpm = approach(s.rpm, rpm_target, spool, dt);

    double ab_target = (s.engine_on && thr > 0.82 && s.rpm > 0.97) ? clamp((thr - 0.82) / 0.18, 0.0, 1.0) : 0.0;
    s.ab = approach(s.ab, ab_target, ab_target > s.ab ? 0.7 : 2.0, dt);

    s.thrust = engine_thrust(thr, s.rpm, s.ab, s.mach, s.press, s.temp, s.engine_on);
    double dry_part = engine_thrust(thr, s.rpm, 0.0, s.mach, s.press, s.temp, s.engine_on);
    double ab_part = s.thrust - dry_part;
    s.fuel_flow = s.engine_on ? std::max(0.07, dry_part * TSFC_MIL + ab_part * TSFC_AB) : 0.0;
    if (!s.unlimited_fuel) {
        double burn = s.fuel_flow * dt;
        // AUTO feed sequencing between the forward and aft tanks
        double from_aft;
        if (s.aft_closed || s.fuel_aft <= 0.0) from_aft = 0.0;
        else if (s.aft_used < AFT_FIRST) from_aft = burn;                      // aft tank first
        else if (s.fuel_aft > AFT_RESERVE) from_aft = 0.5 * burn;              // then both tanks
        else from_aft = 0.0;                                                    // aft at reserve: forward only
        from_aft = std::min(from_aft, s.fuel_aft);
        double from_fwd = std::min(burn - from_aft, s.fuel_fwd);
        // forward tank empty: the aft reserve is only usable with MANUAL aft feed selected (p 1-19, 1-21)
        if (from_fwd < burn - from_aft && (!s.aft_closed || s.manual_aft)) from_aft = std::min(s.fuel_aft, burn - from_fwd);
        if (s.manual_aft && s.fuel_aft > 0.0) { from_aft = std::min(s.fuel_aft, burn); from_fwd = 0.0; }
        s.fuel_aft -= from_aft; s.aft_used += from_aft; s.fuel_fwd -= from_fwd;
        s.pend_aft += from_aft; s.pend_fwd += from_fwd;
        if (s.fuel_aft <= AFT_RESERVE) {
            s.aft_reserve_t += dt;
            if (s.aft_reserve_t > 10.0) s.aft_low = true;                       // AFT FUEL LOW light
            if (s.aft_reserve_t > 30.0) s.aft_closed = true;                    // aft shutoff valve closes
        }
        s.fwd_low = s.fuel_fwd <= FWD_LOW;                                       // FWD FUEL LOW light
        s.fuel = s.fuel_fwd + s.fuel_aft;
        s.fuel_burned_pending += burn;
    }
    // External fuel transfer by bleed-air pressure (manual p 1-19): pylon tanks first, then centreline.
    // Transfer rate ~15 kg/s (ESTIMATE); internal tanks are topped up to full.
    if (s.ext_fuel > 0.0 && s.engine_on && s.fuel < MAX_INTERNAL_FUEL - 1.0) {
        double room = std::min(MAX_INTERNAL_FUEL - s.fuel, 15.0 * dt);
        bool pylons_left = false;
        for (int i = 0; i < State::MAX_ST; ++i) if (s.ext[i] > 0.0 && !s.ext_cl[i]) pylons_left = true;
        int n = 0;   // feeding tanks share the flow (both pylon valves open together)
        for (int i = 0; i < State::MAX_ST; ++i) if (s.ext[i] > 0.0 && s.ext_cl[i] != pylons_left) ++n;
        for (int i = 0; i < State::MAX_ST && n > 0; ++i) {
            if (s.ext[i] <= 0.0 || s.ext_cl[i] == pylons_left) continue;
            double take = std::min(room / n, s.ext[i]);
            s.ext[i] -= take; s.fuel += take;
            // external fuel refills the internal cells, forward tank first (ESTIMATE)
            double tf = std::min(take, FWD_CAP - s.fuel_fwd); s.fuel_fwd += tf; s.fuel_aft = std::min(AFT_CAP, s.fuel_aft + take - tf);
            s.pend_fwd -= tf; s.pend_aft -= (take - tf);
        }
        s.ext_fuel = 0; for (double f : s.ext) s.ext_fuel += f;
    }
    if (!s.engine_on) s.thrust = -0.002 * s.qbar * S_REF;   // windmill drag
}

void update_systems(double dt) {
    if (s.wow && s.gear_cmd < 0.5) s.gear_cmd = 1.0;
    double rate = 1.0 / 6.0;   // manual p 1-37: extension 6 s, retraction 6 s (9 s with nose strut hiked)
    if (!s.wow && s.gear_cmd > 0.5 && s.V > 150.0) rate *= 0.5;
    // utility hydraulics move the gear; without it only alternate (gravity / airload) extension, ~20 s (ESTIMATE)
    if (!sy.f_gear_jam) {
        if (util_ok()) s.gear = approach(s.gear, s.gear_cmd, rate, dt);
        else if (s.gear_cmd > 0.5) s.gear = approach(s.gear, 1.0, 1.0 / 20.0, dt);
    }
    s.wow_timer = std::max(0.0, s.wow_timer - dt);
    s.wow = s.wow_timer > 0.0;
}

void reset_controls() {
    s.in_pitch = s.in_roll = s.in_yaw = 0;
    s.trim_pitch = s.trim_roll = s.trim_yaw = 0;
    s.kb_pitch = s.kb_roll = s.kb_yaw = 0;
}

} // namespace f20

using namespace f20;

// =========================== DCS EFM exports ===========================
void ed_fm_add_local_force(double& x, double& y, double& z, double& px, double& py, double& pz) {
    x = s.force.x + s.thrust; y = s.force.y; z = s.force.z;
    px = s.cg.x; py = s.cg.y; pz = s.cg.z;
}
void ed_fm_add_local_moment(double& x, double& y, double& z) { x = s.moment.x; y = s.moment.y; z = s.moment.z; }
void ed_fm_add_global_force(double&, double&, double&, double&, double&, double&) {}
void ed_fm_add_global_moment(double&, double&, double&) {}
bool ed_fm_add_local_force_component(double&, double&, double&, double&, double&, double&) { return false; }
bool ed_fm_add_global_force_component(double&, double&, double&, double&, double&, double&) { return false; }
bool ed_fm_add_local_moment_component(double&, double&, double&) { return false; }
bool ed_fm_add_global_moment_component(double&, double&, double&) { return false; }

// Electric stick trim actuators (pitch / aileron) and the YAW TRIM knob. Rates are ESTIMATES (manual gives
// none): full pitch trim travel in ~8 s, aileron ~6 s, yaw knob 1 deg/s. Stick trim needs essential DC.
static void trim_update(double dt) {
    const double HOLD = 0.15;                       // a held key repeats faster than this
    bool pwr = sy.ess_dc;
    s.trim_p_age += dt; s.trim_r_age += dt; s.trim_y_age += dt;
    if (pwr && s.trim_p_age < HOLD) s.trim_pitch = clamp(s.trim_pitch + s.trim_p_dir * 0.6 / 8.0 * dt, -0.3, 0.3);
    if (pwr && s.trim_r_age < HOLD) s.trim_roll = clamp(s.trim_roll + s.trim_r_dir * 0.4 / 6.0 * dt, -0.2, 0.2);
    if (s.trim_y_age < HOLD) s.rud_trim = clamp(s.rud_trim + s.trim_y_dir * 1.0 * DEG * dt, -4.0 * DEG, 4.0 * DEG);
}

void ed_fm_simulate(double dt) {
    if (dt <= 0.0) return;
    trim_update(dt);
    systems_update(dt, s.rpm, s.wow);
    if (sy.f_engine) s.engine_on = false;
    update_systems(dt);
    compute_engine(dt);
    compute_aero(dt);
}

void ed_fm_set_atmosphere(double h, double t, double a, double ro, double p, double, double, double) {
    s.alt = h; s.temp = t; s.a = a > 1.0 ? a : 340.3; s.rho = ro; s.press = p > 1.0 ? p : ro * 287.05 * t;
}
void ed_fm_set_surface(double h, double, unsigned, double, double, double) { s.ground_h = h; }
void ed_fm_set_current_mass_state(double mass, double cx, double cy, double cz, double, double, double) {
    s.mass = mass; s.cg = { cx, cy, cz };
}
void ed_fm_set_current_state(double, double, double, double, double, double, double, double, double, double,
                             double, double, double, double, double, double, double, double, double) {}
void ed_fm_set_current_state_body_axis(double, double, double, double vx, double vy, double vz,
                                       double wvx, double wvy, double wvz, double, double, double,
                                       double ox, double oy, double oz, double, double, double, double, double) {
    s.v_body = { vx, vy, vz };
    s.wind_body = { wvx, wvy, wvz };
    s.omega = { ox, oy, oz };
}

// ---- DCS input command ids (Config/Input/Aircrafts/common_*_binding.lua) ----
enum Cmd {
    PitchAxis = 2001, RollAxis = 2002, RudderAxis = 2003, ThrottleAxis = 2004,
    LeftEngineThrottleAxis = 2005, RightEngineThrottleAxis = 2006,
    WheelBrakeL = 2112, WheelBrakeR = 2113,
    PitchUpStart = 193, PitchUpStop = 194, PitchDownStart = 195, PitchDownStop = 196,
    RollLeftStart = 197, RollLeftStop = 198, RollRightStart = 199, RollRightStop = 200,
    RudLeftStart = 201, RudLeftStop = 202, RudRightStart = 203, RudRightStop = 204,
    ThrottleUp = 1032, ThrottleDown = 1033, ThrottleUpStop = 1034, ThrottleDownStop = 1035,
    ThrottleUpCont = 1060, ThrottleDownCont = 1061,
    GearToggle = 68, GearUp = 430, GearDown = 431,
    FlapsToggle = 72, FlapsOn = 145, FlapsOff = 146,
    AirBrakeToggle = 73, AirBrakeOn = 147, AirBrakeOff = 148,
    WheelBrakeOn = 74, WheelBrakeOff = 75,
    EngineStart = 309, EngineStop = 310,
    TrimUp = 95, TrimDown = 96, TrimLeft = 93, TrimRight = 94,
    TrimRudLeft = 98, TrimRudRight = 99, TrimCancel = 97,
    FuelManualAft = 4801,
    ElecMainGen = 4820, ElecBackupGen = 4821, ElecMainBatt = 4822, ElecHydBatt = 4823,    // fuel feed mode MANUAL - aft tank (custom input command, Input/f20a_bindings.lua)
};

void ed_fm_set_command(int command, float value) {
    log_cmd(command, value);
    switch (command) {
    // DCS pitch axis (verified in-game by user: was inverted): stick back = +value = nose up.
    case PitchAxis:    s.in_pitch = value; break;
    case RollAxis:     s.in_roll = value; break;
    case RudderAxis:   s.in_yaw = value; break;
    case ThrottleAxis:
    case LeftEngineThrottleAxis:
    case RightEngineThrottleAxis:
        s.in_throttle = clamp(0.5 * (1.0 - value), 0.0, 1.0); break;
    case WheelBrakeL:  s.brake_l = clamp(0.5 * (value + 1.0), 0.0, 1.0); break;
    case WheelBrakeR:  s.brake_r = clamp(0.5 * (value + 1.0), 0.0, 1.0); break;

    case PitchUpStart:   s.kb_pitch = 0.6; break;
    case PitchDownStart: s.kb_pitch = -0.6; break;
    case PitchUpStop: case PitchDownStop: s.kb_pitch = 0; break;
    case RollLeftStart:  s.kb_roll = -0.8; break;
    case RollRightStart: s.kb_roll = 0.8; break;
    case RollLeftStop: case RollRightStop: s.kb_roll = 0; break;
    case RudLeftStart:   s.kb_yaw = -0.8; break;
    case RudRightStart:  s.kb_yaw = 0.8; break;
    case RudLeftStop: case RudRightStop: s.kb_yaw = 0; break;
    case ThrottleUp: case ThrottleUpCont:     s.in_throttle = clamp(s.in_throttle + 0.02, 0.0, 1.0); break;
    case ThrottleDown: case ThrottleDownCont: s.in_throttle = clamp(s.in_throttle - 0.02, 0.0, 1.0); break;

    case GearToggle: s.gear_cmd = s.gear_cmd > 0.5 ? 0.0 : 1.0; break;
    case GearUp:     s.gear_cmd = 0.0; break;
    case GearDown:   s.gear_cmd = 1.0; break;
    // Flaps: toggle steps the throttle thumb switch AUTO -> FXD -> UP (lever at THUMB SW);
    // "flaps down" puts the lever to FULL, "flaps up" returns the lever to THUMB SW, thumb UP.
    case FlapsToggle:
        s.flap_lever = LEVER_THUMB_SW;
        s.flap_thumb = s.flap_thumb == THUMB_AUTO ? THUMB_FXD : (s.flap_thumb == THUMB_FXD ? THUMB_UP : THUMB_AUTO);
        break;
    case FlapsOn:  s.flap_lever = LEVER_FULL; break;
    case FlapsOff: s.flap_lever = LEVER_THUMB_SW; s.flap_thumb = THUMB_UP; break;
    case AirBrakeToggle: s.sbrake_cmd = s.sbrake_cmd > 0.5 ? 0.0 : 1.0; break;
    case AirBrakeOn:  s.sbrake_cmd = 1.0; break;
    case AirBrakeOff: s.sbrake_cmd = 0.0; break;
    case WheelBrakeOn:  s.brake_kb = 1.0; break;
    case WheelBrakeOff: s.brake_kb = 0.0; break;

    case EngineStart: if (!s.engine_on) s.starting = true; break;
    case EngineStop:  s.engine_on = false; s.starting = false; break;
    case FuelManualAft: s.manual_aft = !s.manual_aft; if (s.manual_aft) s.aft_closed = false; break;
    // electrical / hydraulic switches (NTM fig 1-17); custom input commands
    case ElecMainGen:   // MAIN -> OFF -> RESET (momentary, returns to MAIN and clears the protective trip)
        if (sy.main_gen_sw == 1) sy.main_gen_sw = 0; else { sy.main_gen_trip = false; ++sy.main_gen_resets; sy.main_gen_sw = 1; }
        break;
    case ElecBackupGen: sy.backup_gen_sw = !sy.backup_gen_sw; if (sy.backup_gen_sw) sy.backup_gen_trip = false; break;
    case ElecMainBatt:  sy.main_batt_sw = (sy.main_batt_sw + 1) % 3; break;          // OFF -> ON -> ORIDE
    case ElecHydBatt:   sy.hyd_batt_sw = (sy.hyd_batt_sw + 1) % 3; break;            // OFF -> ON -> ORIDE

    // trim runs at a fixed rate while the command keeps arriving (frame-rate independent, see trim_update)
    case TrimUp:    s.trim_p_dir = 1;  s.trim_p_age = 0; break;
    case TrimDown:  s.trim_p_dir = -1; s.trim_p_age = 0; break;
    case TrimLeft:  s.trim_r_dir = -1; s.trim_r_age = 0; break;
    case TrimRight: s.trim_r_dir = 1;  s.trim_r_age = 0; break;
    case TrimRudLeft:  s.trim_y_dir = -1; s.trim_y_age = 0; break;   // YAW TRIM knob +/-4 deg
    case TrimRudRight: s.trim_y_dir = 1;  s.trim_y_age = 0; break;
    case TrimCancel: s.trim_pitch = s.trim_roll = s.trim_yaw = 0; s.rud_trim = 0; break;
    default: break;
    }
}

bool ed_fm_change_mass(double& delta_mass, double& px, double& py, double& pz, double& ix, double& iy, double& iz) {
    // report the mass change per tank at the tank station, so the CG moves as the tanks empty
    if (std::fabs(s.pend_aft) > 1e-6) {
        delta_mass = -s.pend_aft; px = AFT_TANK_X; py = 0; pz = 0; ix = iy = iz = 0;
        s.pend_aft = 0; s.fuel_burned_pending = 0;
        return true;
    }
    if (std::fabs(s.pend_fwd) > 1e-6) {
        delta_mass = -s.pend_fwd; px = FWD_TANK_X; py = 0; pz = 0; ix = iy = iz = 0;
        s.pend_fwd = 0; s.fuel_burned_pending = 0;
        return true;
    }
    return false;
}
void ed_fm_set_internal_fuel(double fuel) {
    s.fuel = clamp(fuel, 0.0, MAX_INTERNAL_FUEL);
    // a partly fuelled aircraft has burned the aft-first fuel: fill the forward tank first, rest aft
    s.fuel_fwd = std::min(FWD_CAP, s.fuel);
    s.fuel_aft = s.fuel - s.fuel_fwd;
    s.aft_used = std::max(0.0, AFT_CAP - s.fuel_aft);
    s.aft_closed = false; s.aft_reserve_t = 0;
}
double ed_fm_get_internal_fuel() { return s.fuel; }
void ed_fm_set_external_fuel(int station, double fuel, double, double, double z) {
    if (station < 0 || station >= State::MAX_ST) return;
    s.ext[station] = std::max(0.0, fuel);
    s.ext_cl[station] = std::fabs(z) < 0.5;
    s.ext_fuel = 0; for (double f : s.ext) s.ext_fuel += f;
}
double ed_fm_get_external_fuel() { return s.ext_fuel; }
void ed_fm_refueling_add_fuel(double fuel) {
    double tf = std::min(fuel, FWD_CAP - s.fuel_fwd); s.fuel_fwd += tf;
    s.fuel_aft = std::min(AFT_CAP, s.fuel_aft + fuel - tf);
    s.fuel = s.fuel_fwd + s.fuel_aft;
}
void ed_fm_unlimited_fuel(bool v) { s.unlimited_fuel = v; }
void ed_fm_set_immortal(bool v) { s.immortal = v; }

void ed_fm_set_draw_args_v2(float* a, size_t n) {
    auto set = [&](size_t i, double v) { if (i < n) a[i] = static_cast<float>(v); };
    set(0, s.gear); set(3, s.gear); set(5, s.gear);
    set(2, s.wow ? clamp(s.in_yaw + s.kb_yaw, -1.0, 1.0) : 0.0);
    set(9, s.flap); set(10, s.flap);
    set(11, -s.ail / (25 * DEG)); set(12, s.ail / (25 * DEG));
    set(13, s.lef); set(14, s.lef);
    set(15, s.stab / (20 * DEG)); set(16, s.stab / (20 * DEG));
    set(17, -s.rud / (30 * DEG));
    set(21, s.sbrake);
    set(28, s.ab);
    set(89, clamp(1.0 - 0.6 * s.rpm + 0.6 * s.ab, 0.0, 1.0));
}
void ed_fm_set_fc3_cockpit_draw_args_v2(float* a, size_t n) {
    systems_cockpit_args(a, n);
    // trim positions for the pitch trim indicator / CAS trim light (Cockpit/Scripts/instruments.lua)
    if (n > 1632) {
        a[1630] = (float)(s.trim_pitch / 0.3);                  // -1 nose down .. +1 nose up
        a[1631] = (float)(s.trim_roll / 0.2);
        a[1632] = (float)(s.rud_trim / (4.0 * DEG));
    }
}

double ed_fm_get_shake_amplitude() {
    double buffet = clamp((std::fabs(s.alpha) - 18 * DEG) / (12 * DEG), 0.0, 1.0) * clamp(s.qbar / 15000.0, 0.0, 1.0);
    double trans = (s.mach > 0.95 && s.mach < 1.05) ? 0.12 : 0.0;
    return 0.6 * buffet + trans + 0.1 * s.sbrake * clamp(s.qbar / 20000.0, 0.0, 1.0);
}

double ed_fm_get_param(unsigned p) {
    switch (p) {
    case ED_FM_ENGINE_1_RPM:                 return s.rpm * 16810.0;
    case ED_FM_ENGINE_1_RELATED_RPM:         return s.rpm;
    case ED_FM_ENGINE_1_CORE_RPM:            return s.rpm * 16810.0;
    case ED_FM_ENGINE_1_CORE_RELATED_RPM:    return s.rpm;
    case ED_FM_ENGINE_1_THRUST:              return s.thrust;
    case ED_FM_ENGINE_1_RELATED_THRUST:      return s.thrust / T_MIL_SLS;
    case ED_FM_ENGINE_1_CORE_THRUST:         return s.thrust;
    case ED_FM_ENGINE_1_CORE_RELATED_THRUST: return s.thrust / T_MIL_SLS;
    case ED_FM_ENGINE_1_TEMPERATURE:         return s.engine_on ? 300.0 + 450.0 * s.rpm + 150.0 * s.ab : s.temp - 273.15;
    case ED_FM_ENGINE_1_FUEL_FLOW:           return s.fuel_flow;
    case ED_FM_ENGINE_1_COMBUSTION:          return s.engine_on ? 1.0 : 0.0;
    case ED_FM_ENGINE_1_OIL_PRESSURE:        return s.engine_on ? 2.5e5 : 0.0;

    case ED_FM_SUSPENSION_0_GEAR_POST_STATE:
    case ED_FM_SUSPENSION_1_GEAR_POST_STATE:
    case ED_FM_SUSPENSION_2_GEAR_POST_STATE: return s.gear;
    case ED_FM_SUSPENSION_0_DOWN_LOCK:
    case ED_FM_SUSPENSION_1_DOWN_LOCK:
    case ED_FM_SUSPENSION_2_DOWN_LOCK:       return s.gear >= 1.0 ? 1.0 : 0.0;
    case ED_FM_SUSPENSION_0_UP_LOCK:
    case ED_FM_SUSPENSION_1_UP_LOCK:
    case ED_FM_SUSPENSION_2_UP_LOCK:         return s.gear <= 0.0 ? 1.0 : 0.0;
    case ED_FM_SUSPENSION_0_WHEEL_YAW:
        return s.wow && util_ok() ? -clamp(s.in_yaw + s.kb_yaw, -1.0, 1.0) * 45.0 * DEG * clamp(1.0 - s.V / 40.0, 0.15, 1.0) : 0.0;
    // wheel brakes on utility hydraulics; without it a few applications from residual pressure (ESTIMATE 30 %)
    case ED_FM_SUSPENSION_1_RELATIVE_BRAKE_MOMENT: return std::max(s.brake_kb, s.brake_l) * (util_ok() ? 1.0 : 0.3);
    case ED_FM_SUSPENSION_2_RELATIVE_BRAKE_MOMENT: return std::max(s.brake_kb, s.brake_r) * (util_ok() ? 1.0 : 0.3);

    case ED_FM_FUEL_INTERNAL_FUEL: return s.fuel;
    case ED_FM_FUEL_TOTAL_FUEL:    return s.fuel + s.ext_fuel;
    case ED_FM_FUEL_LOW_SIGNAL:    return (s.fwd_low || s.aft_low) ? 1.0 : 0.0;
    case ED_FM_ANTI_SKID_ENABLE:   return 1.0;

    case ED_FM_FC3_GEAR_HANDLE_POS:        return s.gear_cmd;
    case ED_FM_FC3_FLAPS_HANDLE_POS:       return s.flap_lever * 0.5;
    case ED_FM_FC3_SPEED_BRAKE_HANDLE_POS: return s.sbrake_cmd;
    case ED_FM_FC3_STICK_PITCH:            return s.in_pitch;
    case ED_FM_FC3_STICK_ROLL:             return s.in_roll;
    case ED_FM_FC3_RUDDER_PEDALS:          return s.in_yaw;
    case ED_FM_FC3_THROTTLE_LEFT:
    case ED_FM_FC3_THROTTLE_RIGHT:         return s.in_throttle;
    default: return 0.0;
    }
}

void ed_fm_suspension_feedback(int idx, const ed_fm_suspension_info* info) {
    if ((idx == 1 || idx == 2) && info && info->struct_compression > 0.0) s.wow_timer = 0.2;
}

void ed_fm_cold_start() {
    reset_controls();
    sy = Systems{};
    s.engine_on = false; s.starting = false; s.rpm = 0.0; s.ab = 0.0; s.in_throttle = 0.0;
    s.gear = s.gear_cmd = 1.0; s.flap = 0.0; s.lef = 0.0; s.flap_lever = LEVER_THUMB_SW; s.flap_thumb = THUMB_AUTO; s.sbrake = s.sbrake_cmd = 0.0;
    s.wow = true; s.wow_timer = 0.5;
}
void ed_fm_hot_start() {
    reset_controls();
    s.engine_on = true; s.starting = false; s.rpm = 0.70; s.ab = 0.0; s.in_throttle = 0.0;
    s.gear = s.gear_cmd = 1.0; s.flap = 0.0; s.lef = 0.0; s.flap_lever = LEVER_THUMB_SW; s.flap_thumb = THUMB_AUTO; s.sbrake = s.sbrake_cmd = 0.0;
    s.wow = true; s.wow_timer = 0.5;
}
void ed_fm_hot_start_in_air() {
    reset_controls();
    s.engine_on = true; s.starting = false; s.rpm = 0.92; s.in_throttle = 0.70;
    s.gear = s.gear_cmd = 0.0; s.flap = 0.0; s.lef = 0.0; s.flap_lever = LEVER_THUMB_SW; s.flap_thumb = THUMB_AUTO;
    s.wow = false; s.wow_timer = 0.0;
}

bool ed_fm_make_balance(double&, double&, double&, double&, double&, double&, double&, double&, double&,
                        double&, double&, double&, double&, double&, double&, double&, double&, double&,
                        double&, double&, double&, double&, double&, double&) { return false; }
void ed_fm_configure(const char*) { log_open(); }
void ed_fm_release() {
    if (g_log) { std::fclose(g_log); g_log = nullptr; }
    g_seen.clear(); g_axis_log_budget = 60;
    s = State{};
}

bool ed_fm_enable_debug_info() { return true; }
size_t ed_fm_debug_watch(int level, char* buf, size_t maxlen) {
    if (level != 1) return 0;
    int n = std::snprintf(buf, maxlen,
        "F-20A EFM | M %.2f V %.0f AoA %.1f nz %.2f | stick P %.2f R %.2f Y %.2f thr %.2f | RPM %.0f%% AB %.0f%% T %.1f kN | fuel %.0f WoW %d",
        s.mach, s.V, s.alpha / DEG, s.nz, s.in_pitch + s.kb_pitch, s.in_roll + s.kb_roll, s.in_yaw + s.kb_yaw,
        s.in_throttle, s.rpm * 100.0, s.ab * 100.0, s.thrust / 1000.0, s.fuel, s.wow ? 1 : 0);
    return n > 0 ? static_cast<size_t>(n) : 0;
}
void ed_fm_set_plugin_data_install_path(const char*) {}
void ed_fm_on_damage(int element, double integrity) { systems_damage(element, integrity); }
void ed_fm_on_planned_failure(const char* id) { systems_failure(id); }
void ed_fm_repair() { systems_repair(); }
bool ed_fm_need_to_be_repaired() {
    const Systems& y = sy;
    return y.f_main_gen || y.f_backup_gen || y.f_tr1 || y.f_tr2 || y.f_main_batt || y.f_fc_pump || y.f_util_pump ||
           y.f_fc_leak || y.f_util_leak || y.f_pitch_cas || y.f_roll_cas || y.f_yaw_cas || y.f_radar || y.f_rwr || y.f_engine;
}
void ed_fm_set_easy_flight(bool) {}
