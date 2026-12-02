"""Render Docs/fm_plots/*.png from plot_data CSVs. Usage: python plots.py <csvdir> <outdir>"""
import csv, sys, collections
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
src, out = sys.argv[1], sys.argv[2]
def load(n):
    with open(f"{src}/{n}") as f: return list(csv.DictReader(f))
def group(rows, key):
    g = collections.OrderedDict()
    for r in rows: g.setdefault(r[key], []).append(r)
    return g
NOTE = "MODEL OUTPUT - estimated tables x fitted scales (no measured coefficients public)"
aero = group(load("aero.csv"), "mach")
for col, lab in (("CL", "CL"), ("CD", "CD"), ("Cm_stab0", "Cm (stab 0)")):
    plt.figure(figsize=(7, 4.5))
    for m, rs in aero.items():
        plt.plot([float(r["alpha_deg"]) for r in rs], [float(r[col]) for r in rs], label=f"M{m}")
    plt.axvspan(16, 40, color="grey", alpha=0.15, label="beyond AEDC 16T range (extrapolated)")
    plt.xlabel("alpha, deg"); plt.ylabel(lab); plt.title(f"F-20A EFM {lab} vs alpha\n{NOTE}", fontsize=9)
    plt.grid(alpha=.3); plt.legend(fontsize=8); plt.tight_layout(); plt.savefig(f"{out}/{col.split('_')[0]}_alpha.png", dpi=110); plt.close()
th = group(load("thrust.csv"), "alt_ft")
plt.figure(figsize=(7, 4.5))
for h, rs in th.items():
    p = plt.plot([float(r["mach"]) for r in rs], [float(r["T_max_kN"]) for r in rs], label=f"{h} ft MAX")
    plt.plot([float(r["mach"]) for r in rs], [float(r["T_mil_kN"]) for r in rs], "--", color=p[0].get_color())
plt.xlabel("Mach"); plt.ylabel("installed thrust, kN"); plt.title("F404-GE-100 installed thrust (solid MAX, dashed MIL)\nMattingly lapse form, fitted - no GE deck available", fontsize=9)
plt.grid(alpha=.3); plt.legend(fontsize=7); plt.tight_layout(); plt.savefig(f"{out}/thrust.png", dpi=110); plt.close()
tn = group(load("turn.csv"), "alt_ft")
plt.figure(figsize=(7, 4.5))
for h, rs in tn.items():
    p = plt.plot([float(r["mach"]) for r in rs], [float(r["sustained_dps"]) for r in rs], label=f"{h} ft sustained")
    plt.plot([float(r["mach"]) for r in rs], [float(r["instant_dps"]) for r in rs], ":", color=p[0].get_color(), label=f"{h} ft instantaneous (9 g / CLmax)")
for m, v, lab in ((0.8, 13.1, "15k"), (0.9, 7.6, "30k"), (1.2, 5.3, "30k")):
    plt.plot(m, v, "k*", ms=12); plt.annotate(f"Northrop {v} ({lab})", (m, v), textcoords="offset points", xytext=(6, 4), fontsize=8)
plt.xlabel("Mach"); plt.ylabel("turn rate, deg/s"); plt.title("Turn performance, 16,015 lb, MAX AB (stars = published anchors)", fontsize=9)
plt.grid(alpha=.3); plt.legend(fontsize=7); plt.tight_layout(); plt.savefig(f"{out}/turn.png", dpi=110); plt.close()
ps = load("ps.csv")
import numpy as np
hs = sorted({float(r["alt_ft"]) for r in ps}); ms = sorted({float(r["mach"]) for r in ps})
Z = np.full((len(hs), len(ms)), np.nan)
for r in ps: Z[hs.index(float(r["alt_ft"])), ms.index(float(r["mach"]))] = float(r["Ps_fpm_1g_max"])
plt.figure(figsize=(7, 4.5))
cs = plt.contour(ms, hs, Z, levels=[0, 5000, 10000, 20000, 30000, 40000, 50000]); plt.clabel(cs, fontsize=7, fmt="%d")
plt.xlabel("Mach"); plt.ylabel("altitude, ft"); plt.title("1 g specific excess power, ft/min, 16,015 lb, MAX AB", fontsize=9)
plt.grid(alpha=.3); plt.tight_layout(); plt.savefig(f"{out}/ps_envelope.png", dpi=110); plt.close()
print("ok")
