// Dumps CSV curves from the real EFM source for Docs/fm_plots (run: plot_data <outdir>).
// All curves are MODEL OUTPUT (estimated tables x fitted scales), not measured data.
#define main perf_main
#include "perf_check.cpp"
#undef main
#include <string>

int main(int argc, char** argv) {
    g_log_enabled = false;
    std::string d = argc > 1 ? argv[1] : ".";
    FILE* f = std::fopen((d + "/aero.csv").c_str(), "w");
    std::fprintf(f, "mach,alpha_deg,CL,CD,Cm_stab0\n");
    for (double m : { 0.3, 0.8, 0.9, 1.2, 1.6 })
        for (double a = -4; a <= 40.01; a += 0.5) {
            g_p = isa(4572).p;   // 15,000 ft: flap schedule as flown at the turn benchmark
            double al = a * DEG, te, le; flaps_auto(al, m, te, le);
            double cl = cl_of_alpha(al, m, te, le);
            std::fprintf(f, "%.2f,%.1f,%.4f,%.4f,%.4f\n", m, a, cl, cd_total(cl, al, m, 0, te, 0, le), cm_static(al, m, 0));
        }
    std::fclose(f);
    f = std::fopen((d + "/thrust.csv").c_str(), "w");
    std::fprintf(f, "alt_ft,mach,T_mil_kN,T_max_kN\n");
    for (double h : { 0.0, 10000.0, 20000.0, 30000.0, 40000.0, 50000.0 })
        for (double m = 0; m <= 2.21; m += 0.05)
            std::fprintf(f, "%.0f,%.2f,%.2f,%.2f\n", h, m, thrust_at(h * 0.3048, m, false) / 1000, thrust_at(h * 0.3048, m, true) / 1000);
    std::fclose(f);
    f = std::fopen((d + "/turn.csv").c_str(), "w");
    std::fprintf(f, "alt_ft,mach,sustained_dps,instant_dps\n");
    for (double h : { 5000.0, 15000.0, 30000.0 })
        for (double m = 0.3; m <= 1.61; m += 0.05)
            std::fprintf(f, "%.0f,%.2f,%.2f,%.2f\n", h, m, m_sustained_turn(h * 0.3048, m, W_COMBAT), m_inst_turn(h * 0.3048, m, W_COMBAT));
    std::fclose(f);
    f = std::fopen((d + "/ps.csv").c_str(), "w");
    std::fprintf(f, "alt_ft,mach,Ps_fpm_1g_max\n");
    for (double h = 0; h <= 55000; h += 5000)
        for (double m = 0.2; m <= 2.3; m += 0.05)
            std::fprintf(f, "%.0f,%.2f,%.0f\n", h, m, std::max(-20000.0, excess_power(h * 0.3048, m, W_COMBAT, 1, true) * 196.85));
    std::fclose(f);
    return 0;
}
