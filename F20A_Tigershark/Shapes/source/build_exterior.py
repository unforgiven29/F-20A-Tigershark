# F-20A Tigershark external model -> Shapes/F20A.edm
# Run: blender --background --python build_exterior.py
#
# Geometry measured station-by-station from the Northrop F-20A 3-view
# (the-blueprints.com sheet), scaled to the published length 14.17 m,
# span 8.13 m and height 4.22 m.  See verify_overlay.py for the overlay check.
#
# Blender frame (ED's EDM exporter converts to DCS axes on export):
#   +X forward (nose), +Z up, +Y LEFT wing.  Origin = CG.  Ground (gear down) z = -1.55.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector
import f20lib as L

HERE = os.path.dirname(os.path.abspath(__file__))
SHAPES = os.path.abspath(os.path.join(HERE, ".."))

ARGS = dict(nose_gear=0, right_gear=3, left_gear=5, nose_steer=2, flap_r=9, flap_l=10,
            ail_r=11, ail_l=12, slat_r=13, slat_l=14, stab_r=15, stab_l=16, rudder=17,
            speedbrake=21, afterburner=28, canopy=38, nozzle=89,
            wheel_nose=101, wheel_r=102, wheel_l=103)

GROUND = -1.55
# ---- wing (measured) --------------------------------------------------------------
WING_Z = -0.22
TE_X = -2.82                    # straight trailing edge
HINGE_X = -2.09                 # flap / aileron hinge line, straight and unswept
LE_REF = (-0.38, 1.47)          # wing LE at the LERX junction (x, y)
LE_TIP = (-1.70, 3.98)          # wing LE at the tip
WING_ROOT_Y, WING_TIP_Y = 0.93, 3.98
FLAP_Y = (0.93, 2.14)
AIL_Y = (2.14, 3.75)
SLAT_Y = (1.47, 3.75)
U_SLAT = 0.15                   # LE manoeuvre-flap hinge, chord fraction


def wing_le(y):
    s = (LE_TIP[0] - LE_REF[0]) / (LE_TIP[1] - LE_REF[1])
    return LE_REF[0] + s * (y - LE_REF[1])


def u_at_x(y, x):
    """chord fraction of a fixed x position at span y"""
    le = wing_le(y)
    return (le - x) / (le - TE_X)


# =============================================================== scene & materials
L.new_scene(os.path.join(HERE, "F20A.blend"))
COL = L.collection("F20A")
CLS = L.collection("Collision", COL)

M = dict(
    skin=L.edm_material("f20a_skin", rgb=(0.46, 0.50, 0.55), rough=0.55, metal=0.15),
    skin_d=L.edm_material("f20a_skin_dark", rgb=(0.38, 0.42, 0.47), rough=0.55, metal=0.15),
    radome=L.edm_material("f20a_radome", rgb=(0.40, 0.43, 0.47), rough=0.45, metal=0.0),
    metal=L.edm_material("f20a_metal", rgb=(0.30, 0.29, 0.28), rough=0.35, metal=0.9),
    burnt=L.edm_material("f20a_nozzle", rgb=(0.20, 0.17, 0.15), rough=0.5, metal=0.8),
    black=L.edm_material("f20a_black", rgb=(0.03, 0.03, 0.035), rough=0.8, metal=0.0),
    tire=L.edm_material("f20a_tire", rgb=(0.05, 0.05, 0.05), rough=0.95, metal=0.0),
    gear=L.edm_material("f20a_gear", rgb=(0.80, 0.80, 0.78), rough=0.45, metal=0.3),
    flame=L.edm_material("f20a_flame", rgb=(1.0, 0.55, 0.15), emissive=(1.0, 0.55, 0.2)),
    glass=L.glass_material("f20a_canopy_glass", rgb=(0.50, 0.56, 0.62), alpha=0.22),
    shell=L.edm_material("f20a_shell", rgb=(1, 0, 1)),
)


def rot_keys(piv, arg, label, keys):
    """keys: {arg_value: degrees about the pivot's hinge axis (right-hand rule)}"""
    L.animate_rot(piv, arg, label, "Y", keys)


# =============================================================== fuselage
def build_fuselage():
    # (x, y_c, z_c, half_width, half_height_top, half_height_bottom, squareness)
    # z_c / heights from the side view (top line & keel line), widths from the plan view.
    keys = [
        (7.25, 0, -0.275, 0.004, 0.004, 0.004, 2.0),
        (7.00, 0, -0.25, 0.09, 0.06, 0.06, 2.4),       # shark nose: flattened, chined
        (6.40, 0, -0.21, 0.24, 0.17, 0.17, 2.5),
        (6.02, 0, -0.20, 0.29, 0.25, 0.25, 2.5),
        (5.17, 0, -0.13, 0.36, 0.34, 0.34, 2.6),
        (4.57, 0, -0.09, 0.41, 0.41, 0.41, 2.7),
        (3.95, 0, -0.04, 0.46, 0.46, 0.46, 2.8),
        (3.60, 0, 0.00, 0.50, 0.50, 0.51, 3.0),
        (2.74, 0, 0.02, 0.55, 0.52, 0.53, 3.2),
        (1.51, 0, 0.04, 0.62, 0.56, 0.55, 3.4),
        (-0.26, 0, 0.06, 0.70, 0.58, 0.55, 3.6),
        (-2.15, 0, 0.10, 0.80, 0.58, 0.55, 3.8),       # wide, flat-sided engine bay
        (-3.37, 0, 0.12, 0.77, 0.58, 0.56, 3.8),
        (-4.59, 0, 0.12, 0.68, 0.58, 0.56, 3.5),
        (-5.82, 0, 0.12, 0.56, 0.57, 0.53, 3.0),
        (-6.30, 0, 0.12, 0.50, 0.52, 0.48, 2.6),
    ]
    fus = L.loft("Fuselage", L.interp_sections(keys, 5), M["skin"], COL, n=56, cap_end=False)
    # cockpit opening under the canopy (the cockpit EDM supplies the tub)
    b = bmesh.new(); b.from_mesh(fus.data)
    cut = [f for f in b.faces if 0.99 < f.calc_center_median().x < 3.60
           and f.calc_center_median().z > 0.40 and abs(f.calc_center_median().y) < 0.50]
    bmesh.ops.delete(b, geom=cut, context="FACES")
    b.to_mesh(fus.data); b.free()
    L.loft("Cockpit_tub_ext", [(3.60, 0, -0.25, 0.48, 0.10, 0.05, 3.0), (0.99, 0, -0.25, 0.48, 0.10, 0.05, 3.0)],
           M["black"], COL, n=24)                      # below the cockpit floor (z -0.20)
    L.loft("Radome", L.interp_sections(keys[:4], 5), M["radome"], COL, n=56, cap_end=False)
    L.cylinder("Pitot", (7.22, 0, -0.275), (7.62, 0, -0.275), 0.022, 0.008, M["metal"], COL, n=10)
    # dorsal spine: canopy fairing -> fin root
    spine = [(0.99, 0, 0.62, 0.36, 0.24, 0.05, 2.4), (0.20, 0, 0.62, 0.32, 0.24, 0.05, 2.4),
             (-1.50, 0, 0.62, 0.28, 0.26, 0.05, 2.4), (-3.00, 0, 0.62, 0.25, 0.27, 0.05, 2.4),
             (-3.62, 0, 0.62, 0.22, 0.26, 0.05, 2.4), (-5.00, 0, 0.62, 0.18, 0.22, 0.05, 2.2)]
    L.loft("Spine", L.interp_sections(spine, 4), M["skin"], COL, n=32)
    # drag-chute fairing on top of the tail, ending over the nozzle
    L.loft("ChuteFairing", [(-4.90, 0, 0.74, 0.12, 0.08, 0.06, 2.2), (-5.80, 0, 0.74, 0.17, 0.12, 0.06, 2.2),
                            (-6.25, 0, 0.74, 0.15, 0.10, 0.06, 2.2), (-6.44, 0, 0.74, 0.05, 0.04, 0.03, 2.0)],
           M["skin_d"], COL, n=24)
    # gun ports (2 x M39 20 mm, upper nose sides)
    for s, t in ((1, "L"), (-1, "R")):
        L.cylinder("GunPort_" + t, (5.30, s * 0.30, 0.02), (5.00, s * 0.34, 0.05), 0.028, 0.036, M["black"], COL, n=12)


def build_intakes():
    # tall, narrow D-section intakes: lip x 1.96 (top) .. 1.67 (bottom), outer edge y 0.93
    for s, t in ((1, "L"), (-1, "R")):
        ik = [(1.96, s * 0.80, -0.19, 0.12, 0.32, 0.32, 2.6),
              (1.60, s * 0.80, -0.19, 0.14, 0.33, 0.33, 2.6),
              (0.60, s * 0.79, -0.17, 0.14, 0.34, 0.34, 2.6),
              (-0.60, s * 0.76, -0.12, 0.12, 0.34, 0.36, 2.6),
              (-1.60, s * 0.72, -0.05, 0.06, 0.30, 0.36, 2.4)]
        L.loft("Intake_" + t, L.interp_sections(ik, 4), M["skin"], COL, n=32, cap_start=False)
        L.loft("Intake_lip_" + t, [(2.00, s * 0.80, -0.19, 0.13, 0.33, 0.33, 2.6),
                                   (1.95, s * 0.80, -0.19, 0.105, 0.29, 0.29, 2.6)], M["metal"], COL, n=32,
               cap_start=False, cap_end=False)
        L.loft("Intake_duct_" + t, [(1.96, s * 0.80, -0.19, 0.105, 0.29, 0.29, 2.6),
                                    (1.50, s * 0.79, -0.19, 0.10, 0.27, 0.27, 2.6)], M["black"], COL, n=32,
               cap_start=False)
        L.airfoil_slice("Splitter_" + t, [(-0.50, 2.08, 1.30, s * 0.655), (0.12, 2.08, 1.30, s * 0.655)],
                        0.0, 1.0, M["skin_d"], COL, tc=0.03, n=6, vertical=True)


# =============================================================== canopy (long sloped windscreen)
def build_canopy():
    ws = [(3.60, 0, 0.48, 0.10, 0.03, 0.01, 2.0), (3.20, 0, 0.48, 0.40, 0.30, 0.01, 2.0),
          (2.82, 0, 0.48, 0.47, 0.50, 0.01, 2.0)]
    L.loft("Windscreen_glass", L.interp_sections(ws, 4), M["glass"], COL, n=32, cap_start=False, cap_end=False, upper_only=True)
    L.loft("Windscreen_bow", [(2.84, 0, 0.48, 0.48, 0.51, 0.01, 2.0), (2.78, 0, 0.48, 0.48, 0.51, 0.01, 2.0)],
           M["skin_d"], COL, n=32, cap_start=False, cap_end=False, upper_only=True)
    piv = L.hinge("Canopy_hinge", (1.00, 0.4, 0.70), (1.00, -0.4, 0.70), COL)   # aft hinge, axis -Y
    cp = [(2.78, 0, 0.48, 0.48, 0.51, 0.01, 2.0), (2.30, 0, 0.48, 0.48, 0.56, 0.01, 2.0),
          (1.92, 0, 0.48, 0.47, 0.565, 0.01, 2.0), (1.40, 0, 0.48, 0.42, 0.50, 0.01, 2.0),
          (0.99, 0, 0.48, 0.36, 0.38, 0.01, 2.0)]
    g = L.loft("Canopy_glass", L.interp_sections(cp, 4), M["glass"], COL, n=32, cap_start=False, cap_end=False, upper_only=True)
    f = L.loft("Canopy_frame", [(1.10, 0, 0.48, 0.38, 0.41, 0.01, 2.0), (0.99, 0, 0.48, 0.36, 0.38, 0.01, 2.0)],
               M["skin_d"], COL, n=32, cap_start=False, cap_end=False, upper_only=True)
    for o in (g, f):
        L.set_parent(o, piv)
    rot_keys(piv, ARGS["canopy"], "canopy", {0: 0.0, 1: 30.0})


# =============================================================== wings, LERX, slats, flaps, ailerons
def wing_stations(y0, y1, side, steps=2):
    ys = [y0 + (y1 - y0) * i / steps for i in range(steps + 1)]
    st = [(side * y, wing_le(y), TE_X, WING_Z) for y in ys]
    return (st if side > 0 else list(reversed(st))), (ys if side > 0 else list(reversed(ys)))


def hinge_line(name, y0, y1, xfun, side):
    pa = (xfun(y0), side * y0, WING_Z); pb = (xfun(y1), side * y1, WING_Z)
    if side < 0:
        pa, pb = pb, pa
    return L.hinge(name, pa, pb, COL)          # axis always points to +Y


def build_wing(side, tag):
    s = "l" if side > 0 else "r"
    slat_x = lambda y: wing_le(y) - U_SLAT * (wing_le(y) - TE_X)
    # ---- fixed structure
    st, ys = wing_stations(WING_ROOT_Y, SLAT_Y[0], side)
    parts = [L.airfoil_slice("WingRoot_" + tag, st, 0.0, [u_at_x(y, HINGE_X) for y in ys], M["skin"], COL)]
    st, ys = wing_stations(SLAT_Y[0], SLAT_Y[1], side, 4)
    parts.append(L.airfoil_slice("WingBox_" + tag, st, U_SLAT, [u_at_x(y, HINGE_X) for y in ys], M["skin"], COL))
    st, ys = wing_stations(SLAT_Y[1], WING_TIP_Y, side)
    parts.append(L.airfoil_slice("WingTip_" + tag, st, 0.0, 1.0, M["skin"], COL))
    L.join(parts, "Wing_" + tag)
    # ---- LE manoeuvre flap
    piv = hinge_line("Slat_%s_hinge" % tag, SLAT_Y[0], SLAT_Y[1], slat_x, side)
    st, ys = wing_stations(SLAT_Y[0], SLAT_Y[1], side, 4)
    L.set_parent(L.airfoil_slice("Slat_" + tag, st, 0.0, U_SLAT, M["skin_d"], COL), piv)
    rot_keys(piv, ARGS["slat_" + s], "slat_" + tag, {0: 0.0, 1: 18.0})        # LE down
    # ---- TE flap and aileron on the straight hinge line x = HINGE_X
    for part, (y0, y1), arg, keys in (("Flap", FLAP_Y, ARGS["flap_" + s], {0: 0.0, 1: -20.0}),
                                      ("Aileron", AIL_Y, ARGS["ail_" + s], {-1: 25.0, 0: 0.0, 1: -25.0})):
        piv = hinge_line("%s_%s_hinge" % (part, tag), y0, y1, lambda y: HINGE_X, side)
        st, ys = wing_stations(y0, y1, side, 3)
        L.set_parent(L.airfoil_slice("%s_%s" % (part, tag), st, [u_at_x(y, HINGE_X) for y in ys], 1.0, M["skin_d"], COL), piv)
        rot_keys(piv, arg, part.lower() + "_" + tag, keys)                       # +1 = TE down
    # ---- LERX: long strake outboard of the intake, sharp outer edge
    lerx = [(side * 0.93, 1.51, wing_le(0.93) + 0.01, WING_Z + 0.03),
            (side * 1.32, 1.51, wing_le(1.32) + 0.01, WING_Z + 0.01),
            (side * 1.40, 0.30, wing_le(1.40) + 0.01, WING_Z),
            (side * 1.47, wing_le(1.47) + 0.05, wing_le(1.47) + 0.01, WING_Z)]
    if side < 0:
        lerx = list(reversed(lerx))
    L.airfoil_slice("LERX_" + tag, lerx, 0.0, 1.0, M["skin"], COL, tc=0.03, n=8)
    # ---- wingtip AIM-9 launch rail
    ry = side * 4.06
    L.loft("Rail_" + tag, [(-0.55, ry, WING_Z - 0.03, 0.005, 0.005, 0.005, 2.0),
                           (-0.85, ry, WING_Z - 0.03, 0.045, 0.06, 0.05, 2.4),
                           (-2.70, ry, WING_Z - 0.03, 0.045, 0.06, 0.05, 2.4),
                           (-2.90, ry, WING_Z - 0.03, 0.02, 0.03, 0.02, 2.0)], M["skin_d"], COL, n=16)


# =============================================================== empennage
STAB_Z = -0.17


def build_tail():
    for side, tag, arg in ((1, "L", ARGS["stab_l"]), (-1, "R", ARGS["stab_r"])):
        p0, p1 = (-4.85, 0.70, STAB_Z), (-4.85, 2.28, STAB_Z)
        if side < 0:
            p0, p1 = (-4.85, -2.28, STAB_Z), (-4.85, -0.70, STAB_Z)
        piv = L.hinge("Stab_%s_pivot" % tag, p0, p1, COL)
        st = [(side * 0.70, -4.32, -5.82, STAB_Z), (side * 1.50, -4.78, -5.82, STAB_Z), (side * 2.28, -5.20, -5.82, STAB_Z)]
        if side < 0:
            st = list(reversed(st))
        L.set_parent(L.airfoil_slice("Stab_" + tag, st, 0.0, 1.0, M["skin"], COL, tc=0.04), piv)
        rot_keys(piv, arg, "stab_" + tag, {-1: 20.0, 0: 0.0, 1: -20.0})

    Z0, Z1 = 0.86, 2.665
    def fin_le(z): return -3.62 + (z - Z0) / (Z1 - Z0) * (-4.56 + 3.62)
    def fin_te(z): return -5.82 + (z - Z0) / (Z1 - Z0) * (-5.47 + 5.82)
    RUD_X = -5.10                                   # vertical rudder hinge line
    zr0, zr1 = 1.00, 2.35
    def st(z0, z1, n=2):
        zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]
        return [(z, fin_le(z), fin_te(z), 0.0) for z in zs], zs
    u_rud = lambda z: (fin_le(z) - RUD_X) / (fin_le(z) - fin_te(z))
    a, _ = st(Z0 - 0.02, zr0); b, zb = st(zr0, zr1, 3); c, _ = st(zr1, Z1)
    parts = [L.airfoil_slice("FinLow", a, 0.0, 1.0, M["skin"], COL, tc=0.045, vertical=True),
             L.airfoil_slice("FinMid", b, 0.0, [u_rud(z) for z in zb], M["skin"], COL, tc=0.045, vertical=True),
             L.airfoil_slice("FinTop", c, 0.0, 1.0, M["skin"], COL, tc=0.045, vertical=True)]
    L.join(parts, "Fin")
    L.airfoil_slice("DorsalFillet", [(0.84, -2.50, -3.90, 0.0), (1.05, -3.55, -3.90, 0.0)], 0.0, 1.0,
                    M["skin"], COL, tc=0.05, vertical=True)
    L.loft("FinCap", [(-4.50, 0, Z1, 0.03, 0.03, 0.02, 2.0), (-5.47, 0, Z1, 0.035, 0.035, 0.02, 2.0)],
           M["skin_d"], COL, n=12)
    piv = L.hinge("Rudder_hinge", (RUD_X, 0.0, zr0), (RUD_X, 0.0, zr1), COL)          # axis +Z
    L.set_parent(L.airfoil_slice("Rudder", b, [u_rud(z) for z in zb], 1.0, M["skin_d"], COL, tc=0.045, vertical=True), piv)
    rot_keys(piv, ARGS["rudder"], "rudder", {-1: 30.0, 0: 0.0, 1: -30.0})              # +1 = TE left


# =============================================================== nozzle & afterburner
NOZ_Z = 0.12


def build_nozzle():
    root = L.empty("Nozzle_root", (-6.30, 0, NOZ_Z), COL)
    L.loft("Nozzle", [(-6.28, 0, NOZ_Z, 0.48, 0.48, 0.48, 2.0), (-6.60, 0, NOZ_Z, 0.43, 0.43, 0.43, 2.0),
                      (-6.92, 0, NOZ_Z, 0.33, 0.33, 0.33, 2.0)], M["burnt"], COL, n=36, cap_start=False,
           cap_end=False, parent=root)
    L.animate_scale(root, ARGS["nozzle"], "nozzle", {0: (1, 0.85, 0.85), 1: (1, 1.0, 1.0)})
    L.loft("Nozzle_inner", [(-6.40, 0, NOZ_Z, 0.40, 0.40, 0.40, 2.0), (-6.42, 0, NOZ_Z, 0.40, 0.40, 0.40, 2.0)],
           M["black"], COL, n=32)
    fl = L.empty("AB_flame_root", (-6.92, 0, NOZ_Z), COL)
    L.loft("AB_flame", [(-6.92, 0, NOZ_Z, 0.30, 0.30, 0.30, 2.0), (-8.1, 0, NOZ_Z, 0.16, 0.16, 0.16, 2.0),
                        (-9.1, 0, NOZ_Z, 0.01, 0.01, 0.01, 2.0)], M["flame"], COL, n=20, parent=fl)
    L.animate_scale(fl, ARGS["afterburner"], "afterburner", {0: (0.001, 0.001, 0.001), 1: (1, 1, 1)})


# =============================================================== speed brakes (belly, hinged at the front)
def build_speedbrakes():
    for side, tag in ((1, "L"), (-1, "R")):
        y0, y1 = (0.08, 0.42) if side > 0 else (-0.42, -0.08)
        piv = L.hinge("SpeedBrake_%s_hinge" % tag, (1.05, y0, -0.50), (1.05, y1, -0.50), COL)   # axis +Y
        st = [(side * 0.08, 1.05, 0.30, -0.505), (side * 0.42, 1.05, 0.30, -0.495)]
        if side < 0:
            st = list(reversed(st))
        L.set_parent(L.airfoil_slice("SpeedBrake_" + tag, st, 0.0, 1.0, M["skin_d"], COL, tc=0.02, n=6), piv)
        rot_keys(piv, ARGS["speedbrake"], "speedbrake_" + tag, {0: 0.0, 1: -45.0})   # TE down


# =============================================================== landing gear
def wheel(name, center, radius, width, parent, arg):
    c = Vector(center)
    hub = L.hinge(name + "_axle", c + Vector((0, -0.1, 0)), c + Vector((0, 0.1, 0)), COL, parent=parent)
    tire = L.cylinder(name, c + Vector((0, -width / 2, 0)), c + Vector((0, width / 2, 0)), radius, radius, M["tire"], COL, n=28)
    rim = L.cylinder(name + "_rim", c + Vector((0, -width / 2 - 0.004, 0)), c + Vector((0, width / 2 + 0.004, 0)),
                     radius * 0.58, radius * 0.58, M["gear"], COL, n=20)
    for o in (tire, rim):
        L.set_parent(o, hub)
    rot_keys(hub, arg, name + "_roll", {0: 0.0, 1: 360.0})
    return hub


def build_gear():
    # ---- nose gear (wheel x 3.55): retracts forward into the bay under the gun bay
    NX, NR = 3.55, 0.22
    nwc = (NX, 0.0, GROUND + NR)
    PIV = (3.80, -0.20)
    leg = L.hinge("NoseGear_pivot", (PIV[0], -0.2, PIV[1]), (PIV[0], 0.2, PIV[1]), COL)       # axis +Y
    for o in (L.cylinder("NoseGear_strut", (PIV[0], 0, PIV[1]), (NX + 0.03, 0, GROUND + NR + 0.22), 0.055, 0.05, M["gear"], COL, n=14),
              L.cylinder("NoseGear_oleo", (NX + 0.03, 0, GROUND + NR + 0.22), (NX, 0, GROUND + NR + 0.06), 0.04, 0.04, M["metal"], COL, n=12),
              L.cylinder("NoseGear_drag", (4.25, 0, -0.30), (NX + 0.05, 0, GROUND + NR + 0.34), 0.022, 0.022, M["gear"], COL, n=8)):
        L.set_parent(o, leg)
    steer = L.hinge("NoseGear_steer", (NX, 0, GROUND + NR + 0.4), (NX, 0, GROUND + NR + 0.5), COL, parent=leg)   # axis +Z
    L.set_parent(L.loft("NoseGear_fork", [(NX + 0.10, 0, GROUND + NR + 0.08, 0.09, 0.035, 0.035, 2.6),
                                          (NX - 0.06, 0, GROUND + NR + 0.02, 0.09, 0.035, 0.035, 2.6)], M["gear"], COL, n=16), steer)
    wheel("NoseWheel", nwc, NR, 0.16, steer, ARGS["wheel_nose"])
    sh = L.cylinder("WHEEL_F", Vector(nwc) + Vector((0, -0.08, 0)), Vector(nwc) + Vector((0, 0.08, 0)), NR, NR, M["shell"], CLS, n=12)
    L.set_parent(sh, steer); L.make_collision_shell(sh)
    rot_keys(steer, ARGS["nose_steer"], "nose_steer", {-1: 45.0, 0: 0.0, 1: -45.0})   # +1 (right pedal) = wheel right
    rot_keys(leg, ARGS["nose_gear"], "nose_gear", {0: -110.0, 1: 0.0})                # swings forward/up
    for side, tag in ((1, "L"), (-1, "R")):
        piv = L.hinge("NoseDoor_%s_hinge" % tag, (3.55, side * 0.15, -0.50), (5.05, side * 0.15, -0.50), COL)   # axis +X
        d = L.airfoil_slice("NoseDoor_" + tag, [(-0.50, 5.00, 3.60, side * 0.15), (-0.72, 5.00, 3.60, side * 0.15)],
                            0.0, 1.0, M["skin"], COL, tc=0.02, n=6, vertical=True)
        L.set_parent(d, piv)
        rot_keys(piv, ARGS["nose_gear"], "nose_door_" + tag, {0: -90.0 * side, 1: 0.0})

    # ---- main gear (wheel x -1.62, track 2 x 1.94): legs pivot under the wing root and fold inward
    MX, MR = -1.62, 0.29
    for side, tag, arg, rarg, shell in ((1, "L", ARGS["left_gear"], ARGS["wheel_l"], "WHEEL_L"),
                                        (-1, "R", ARGS["right_gear"], ARGS["wheel_r"], "WHEEL_R")):
        top = (MX, side * 1.45, WING_Z - 0.03)
        wc = (MX, side * 1.94, GROUND + MR)
        leg = L.hinge("MainGear_%s_pivot" % tag, (MX - 0.2, top[1], top[2]), (MX + 0.2, top[1], top[2]), COL)   # axis +X
        for o in (L.cylinder("MainGear_%s_strut" % tag, top, (MX, side * 1.86, GROUND + MR + 0.26), 0.07, 0.06, M["gear"], COL, n=14),
                  L.cylinder("MainGear_%s_oleo" % tag, (MX, side * 1.86, GROUND + MR + 0.26), (MX, side * 1.85, GROUND + MR), 0.05, 0.05, M["metal"], COL, n=12),
                  L.cylinder("MainGear_%s_axle" % tag, (MX, side * 1.85, GROUND + MR), wc, 0.035, 0.035, M["metal"], COL, n=10),
                  L.cylinder("MainGear_%s_brace" % tag, (MX + 0.45, side * 1.10, WING_Z - 0.05), (MX, side * 1.82, GROUND + MR + 0.48), 0.025, 0.025, M["gear"], COL, n=8)):
            L.set_parent(o, leg)
        wheel("MainWheel_" + tag, wc, MR, 0.20, leg, rarg)
        sh = L.cylinder(shell, Vector(wc) + Vector((0, -0.10, 0)), Vector(wc) + Vector((0, 0.10, 0)), MR, MR, M["shell"], CLS, n=12)
        L.set_parent(sh, leg); L.make_collision_shell(sh)
        door = L.airfoil_slice("MainDoor_" + tag, [(WING_Z - 0.06, MX + 0.33, MX - 0.33, side * 1.58), (GROUND + MR + 0.40, MX + 0.33, MX - 0.33, side * 1.88)],
                               0.0, 1.0, M["skin"], COL, tc=0.02, n=6, vertical=True)
        L.set_parent(door, leg)
        rot_keys(leg, arg, "main_gear_" + tag, {0: -116.0 * side, 1: 0.0})           # folds inward, wheel lies flat in the belly


# =============================================================== collision shells / connectors
def build_shells():
    def box(name, x0, x1, y0, y1, z0, z1):
        L.make_collision_shell(L.box(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x0 - x1, y1 - y0, z1 - z0), M["shell"], CLS))
    box("NOSE_CENTER", 7.25, 4.4, -0.45, 0.45, -0.55, 0.35)
    box("COCKPIT", 4.4, 0.99, -0.62, 0.62, -0.52, 1.05)
    box("FUSELAGE_LEFT_SIDE", 0.99, -3.0, 0.0, 0.95, -0.52, 0.88)
    box("FUSELAGE_RIGHT_SIDE", 0.99, -3.0, -0.95, 0.0, -0.52, 0.88)
    box("ENGINE_L", -3.0, -6.92, -0.80, 0.80, -0.45, 0.72)
    box("TAIL", -2.5, -5.85, -0.12, 0.12, 0.86, 2.70)
    box("WING_L_IN", 1.5, TE_X, 0.93, 2.3, WING_Z - 0.1, WING_Z + 0.1)
    box("WING_L_OUT", -0.6, TE_X, 2.3, 4.10, WING_Z - 0.1, WING_Z + 0.1)
    box("WING_R_IN", 1.5, TE_X, -2.3, -0.93, WING_Z - 0.1, WING_Z + 0.1)
    box("WING_R_OUT", -0.6, TE_X, -4.10, -2.3, WING_Z - 0.1, WING_Z + 0.1)
    box("STABILIZER_L_IN", -4.3, -5.9, 0.70, 2.3, STAB_Z - 0.08, STAB_Z + 0.08)
    box("STABILIZER_R_IN", -4.3, -5.9, -2.3, -0.70, STAB_Z - 0.08, STAB_Z + 0.08)
    L.make_connector("Pilot", (2.20, 0.0, 0.40), COL)
    L.make_connector("Engine_1", (-6.92, 0.0, NOZ_Z), COL, rot=(0, 0, math.pi))


# =============================================================== build
build_fuselage()
build_intakes()
build_canopy()
build_wing(1, "L")
build_wing(-1, "R")
build_tail()
build_nozzle()
build_speedbrakes()
build_gear()
build_shells()

for ob in COL.all_objects:
    if ob.type == "MESH":
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        try:
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        except Exception:
            pass

tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in COL.all_objects
           if o.type == "MESH" and o.name not in CLS.all_objects)
print("F20A_TRIANGLES", tris)
bpy.context.scene.frame_set(100)
L.export_edm(os.path.join(SHAPES, "F20A.edm"))
