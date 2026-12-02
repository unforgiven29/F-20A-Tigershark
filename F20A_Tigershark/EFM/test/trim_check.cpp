// Stick / yaw trim checks: rate-based, frame-rate independent, electrically powered (NTM p 1-45).
#include "../src/F20A_EFM.cpp"
#include <cstdio>
#include <cmath>
using namespace f20;
static int fails = 0;
static void check(const char* w, bool c) { std::printf("%s %s\n", c ? "ok  " : "FAIL", w); if (!c) ++fails; }
// hold a trim command for sec seconds at fps frames per second (DCS repeats the command every frame)
static double hold(int cmd, double sec, double fps, double* var) {
    double dt = 1.0 / fps;
    for (int i = 0; i < int(sec * fps + 0.5); ++i) { ed_fm_set_command(cmd, 1); trim_update(dt); }
    for (int i = 0; i < int(fps); ++i) trim_update(dt);          // released: must stop
    return *var;
}
int main() {
    g_log_enabled = false;
    sy = Systems{}; sy.ess_dc = true;
    s.trim_pitch = 0; double a = hold(TrimUp, 2.0, 30, &s.trim_pitch);
    s.trim_pitch = 0; double b = hold(TrimUp, 2.0, 120, &s.trim_pitch);
    std::printf("     pitch trim after 2 s: %.4f (30 fps) %.4f (120 fps)\n", a, b);
    check("pitch trim rate independent of frame rate", std::fabs(a - b) < 0.01 && a > 0.1);
    check("full pitch trim travel takes ~8 s", std::fabs(a - 0.15) < 0.02);
    double before = s.trim_pitch; trim_update(1.0);
    check("trim stops when the button is released", s.trim_pitch == before);
    s.rud_trim = 0; hold(TrimRudRight, 10.0, 60, &s.rud_trim);
    check("YAW TRIM knob limited to +4 deg", std::fabs(s.rud_trim - 4.0 * DEG) < 1e-9);
    sy.ess_dc = false; s.trim_roll = 0; hold(TrimRight, 2.0, 60, &s.trim_roll);
    check("no stick trim without essential DC power", s.trim_roll == 0);
    std::printf("%d failure(s)\n", fails); return fails ? 1 : 0;
}
