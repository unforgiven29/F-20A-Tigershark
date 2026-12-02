// Checks the wing-flap logic against NTM 1F-20A-1 figure 1-22 / 1-23 (flap shift schedule).
#include "../src/F20A_EFM.cpp"
#include <cstdio>
using namespace f20;
static int fails = 0;
static const char* N[] = { "UP", "1/4", "1/2", "3/4", "FULL" };
static void expect(const char* what, int got, int want) {
    if (got != want) { ++fails; std::printf("FAIL %-58s got %-4s want %s\n", what, N[got], N[want]); }
    else std::printf("ok   %-58s %s\n", what, N[got]);
}
// Sweep AoA from a0 to a1 (deg) at fixed KIAS, return final position (hysteresis carried along the sweep).
static int sweep(int thumb, double kias, double a0, double a1, double alt = 10000, bool gear = false, double imn = 0.6) {
    FlapLogic m; int pos = 0;
    double step = a1 > a0 ? 0.1 : -0.1;
    for (double a = a0; (step > 0) ? a <= a1 + 1e-9 : a >= a1 - 1e-9; a += step)
        pos = flap_schedule(LEVER_THUMB_SW, thumb, kias, imn, a, alt, gear, m);
    return pos;
}
int main() {
    g_log_enabled = false;
    // AUTO, increasing AoA
    expect("AUTO 150 KIAS, AoA 0->3 (below 4.3)", sweep(THUMB_AUTO, 150, 0, 3), FLAP_UP);
    expect("AUTO 150 KIAS, AoA 0->6", sweep(THUMB_AUTO, 150, 0, 6), FLAP_3QTR);
    expect("AUTO 150 KIAS, AoA 0->10", sweep(THUMB_AUTO, 150, 0, 10), FLAP_FULL);
    expect("AUTO 250 KIAS, AoA 0->6", sweep(THUMB_AUTO, 250, 0, 6), FLAP_HALF);
    expect("AUTO 250 KIAS, AoA 0->10", sweep(THUMB_AUTO, 250, 0, 10), FLAP_3QTR);
    expect("AUTO 400 KIAS, AoA 0->10", sweep(THUMB_AUTO, 400, 0, 10), FLAP_HALF);
    expect("AUTO 560 KIAS, AoA 0->10 (above 550)", sweep(THUMB_AUTO, 560, 0, 10), FLAP_UP);
    expect("AUTO 400 KIAS 0.96 IMN, AoA 0->10", sweep(THUMB_AUTO, 400, 0, 10, 30000, false, 0.96), FLAP_UP);
    // AUTO, decreasing AoA (hysteresis)
    expect("AUTO 150 KIAS, AoA 10->7.5 (stays FULL until 6.9)", sweep(THUMB_AUTO, 150, 10, 7.5), FLAP_FULL);
    expect("AUTO 150 KIAS, AoA 10->6.0", sweep(THUMB_AUTO, 150, 10, 6.0), FLAP_3QTR);
    expect("AUTO 250 KIAS, AoA 10->3 (stays HALF until 1.4)", sweep(THUMB_AUTO, 250, 10, 3), FLAP_HALF);
    expect("AUTO 250 KIAS, AoA 10->1", sweep(THUMB_AUTO, 250, 10, 1), FLAP_UP);
    // gear down
    expect("AUTO gear down, 160 KIAS AoA 2", sweep(THUMB_AUTO, 160, 2, 2, 1000, true), FLAP_FULL);
    // FXD altitude schedule
    expect("FXD 300 KIAS, 20,000 ft", sweep(THUMB_FXD, 300, 3, 3, 20000), FLAP_HALF);
    expect("FXD 300 KIAS, 26,000 ft", sweep(THUMB_FXD, 300, 3, 3, 26000), FLAP_QTR);
    expect("FXD 600 KIAS", sweep(THUMB_FXD, 600, 3, 3, 10000), FLAP_UP);
    // lever / thumb overrides
    FlapLogic m;
    expect("lever FULL", flap_schedule(LEVER_FULL, THUMB_UP, 300, 0.5, 2, 1000, false, m), FLAP_FULL);
    expect("lever EMERG UP with gear down", flap_schedule(LEVER_EMERG_UP, THUMB_AUTO, 150, 0.3, 10, 1000, true, m), FLAP_UP);
    expect("thumb UP", flap_schedule(LEVER_THUMB_SW, THUMB_UP, 150, 0.3, 10, 1000, false, m), FLAP_UP);
    // deflections (fig 1-22)
    bool defl = FLAP_LE_DEG[FLAP_HALF] == 12 && FLAP_TE_DEG[FLAP_HALF] == 8 && FLAP_LE_DEG[FLAP_FULL] == 24 &&
                FLAP_TE_DEG[FLAP_FULL] == 20 && FLAP_LE_DEG[FLAP_3QTR] == 18 && FLAP_TE_DEG[FLAP_3QTR] == 16 &&
                FLAP_LE_DEG[FLAP_QTR] == 0 && FLAP_TE_DEG[FLAP_QTR] == 8;
    std::printf("%s deflection table LE/TE matches fig 1-22\n", defl ? "ok  " : "FAIL");
    if (!defl) ++fails;
    // KIAS conversion sanity (isentropic, hand-computed): M0.8 at 15,000 ft = 410.1 KIAS; M0.5 SL = 330.7 KIAS
    double k1 = kias_of(0.8, 57182.0), k2 = kias_of(0.5, 101325.0);
    bool kok = std::fabs(k1 - 410.1) < 0.5 && std::fabs(k2 - 330.7) < 1;
    std::printf("%s KIAS: M0.8/15k = %.1f, M0.5/SL = %.1f\n", kok ? "ok  " : "FAIL", k1, k2);
    if (!kok) ++fails;
    std::printf("%d failure(s)\n", fails);
    return fails ? 1 : 0;
}
