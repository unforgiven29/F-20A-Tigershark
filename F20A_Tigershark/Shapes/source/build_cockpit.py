# F-20A basic cockpit shell -> Cockpit/Shape/Cockpit_F20A.edm
# Run: blender --background --python build_cockpit.py
#
# Placeholder shell (tub, panel, glareshield, HUD, two MFDs, seat, stick, throttle,
# canopy) to be replaced by a hand-made cockpit later. The HUD and both MFDs are
# live indicators drawn by Cockpit/Scripts (HUD/, MFD/) on the PNT_* connectors below.
#
# Frame: +X forward, +Y left, +Z up. Origin = pilot eye = CockpitLocalPoint in Views.lua
# (aircraft x 2.20, z 0.80). The canopy/windscreen match the external model exactly.
#
# Cockpit animation arguments (Cockpit/Scripts/mainpanel_init.lua):
#   100 airspeed  101 altimeter  102 VVI  103/104 alternate ADI pitch/roll  105/106 standby ADI pitch/roll
#   107 fuel qty  108 hyd utility  109 hyd flight  110 pitch trim  111 flaps  112 gear lever
#   113 stick pitch  114 stick roll  115 throttle  118 canopy
#   119 gear lights  120 master caution  121 fire  122 hot air leak  123 nosewheel steering
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import f20lib as L

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.abspath(os.path.join(HERE, "..", "..", "Cockpit", "Shape"))
os.makedirs(OUT_DIR, exist_ok=True)
L.new_scene(os.path.join(HERE, "Cockpit_F20A.blend"))
COL = L.collection("Cockpit")

EYE = Vector((2.20, 0.0, 0.80))          # eye point in aircraft coordinates


def rel(sections):
    """Shift exterior loft sections (aircraft coords) into eye-relative coords."""
    return [(x - EYE.x, yc, zc - EYE.z, hw, ht, hb, sq) for (x, yc, zc, hw, ht, hb, sq) in sections]


# ------------------------------------------------------------------ materials
GREY = L.edm_material("f20c_panel", rgb=(0.20, 0.21, 0.22), rough=0.7, metal=0.1)
TUB = L.edm_material("f20c_tub", rgb=(0.30, 0.31, 0.32), rough=0.75, metal=0.1)
BLACK = L.edm_material("f20c_black", rgb=(0.03, 0.03, 0.03), rough=0.85, metal=0.0)
METAL = L.edm_material("f20c_metal", rgb=(0.45, 0.45, 0.46), rough=0.35, metal=0.9)
SEAT = L.edm_material("f20c_seat", rgb=(0.12, 0.14, 0.11), rough=0.9, metal=0.0)
CUSHION = L.edm_material("f20c_cushion", rgb=(0.32, 0.30, 0.20), rough=0.95, metal=0.0)
YELLOW = L.edm_material("f20c_yellow", rgb=(0.85, 0.70, 0.05), rough=0.6, metal=0.0)
SCREEN = L.edm_material("f20c_screen", rgb=(0.01, 0.02, 0.015), rough=0.15, metal=0.0)
GLASS = L.glass_material("f20c_canopy_glass", rgb=(0.55, 0.6, 0.65), alpha=0.18)
HUDGLASS = L.glass_material("f20c_hud_glass", rgb=(0.85, 0.95, 0.88), alpha=0.06)

# ------------------------------------------------------------------ geometry constants (eye-relative)
SILL_Z = 0.40 - EYE.z          # canopy sill / fuselage cut height (-0.40)
FLOOR_Z = -1.00
PX = 0.70                      # instrument panel top edge x
TILT = math.radians(15)
PANEL_N = Vector((-math.cos(TILT), 0, math.sin(TILT)))   # faces the pilot
PANEL_UP = Vector((math.sin(TILT), 0, math.cos(TILT)))
PANEL_RIGHT = Vector((0, -1, 0))                         # pilot's right = -Y


def on_panel(y, z):
    return Vector((PX + (z + 0.18) * math.tan(TILT), y, z))


# ------------------------------------------------------------------ tub
L.box("Floor", (-0.10, 0, FLOOR_Z), (2.10, 0.90, 0.03), TUB, COL)
for side, tag in ((1, "L"), (-1, "R")):
    L.box("Sidewall_" + tag, (-0.10, side * 0.46, (FLOOR_Z + SILL_Z) / 2), (2.10, 0.03, SILL_Z - FLOOR_Z), TUB, COL)
    L.box("Console_" + tag, (-0.25, side * 0.37, -0.50), (1.00, 0.15, 0.04), GREY, COL)
    L.box("ConsoleBody_" + tag, (-0.25, side * 0.37, -0.75), (1.00, 0.15, 0.48), TUB, COL)
    L.box("Sill_" + tag, (-0.10, side * 0.47, SILL_Z), (2.10, 0.05, 0.04), GREY, COL)

# ------------------------------------------------------------------ instrument panel (layout from F-20A flight manual Fig. 1-3)
# Figure pixel coordinates (fx, fy) are mapped onto the tilted panel plane; S = metres per figure pixel,
# chosen so the digital display faces are the real 5-inch (0.137 m) screens. Item numbers = Fig. 1-3 keys.
S = 0.00088


def fig(fx, fy, out=0.0):
    """panel-surface point for figure pixel (fx, fy); out = offset toward the pilot"""
    return Vector((PX, (600 - fx) * S, -0.18)) + PANEL_UP * ((300 - fy) * S) + PANEL_N * out


ROT = (0, TILT, 0)
L.box("Panel", fig(607, 475, -0.02), (0.04, 905 * S, 380 * S), GREY, COL, rot=ROT)
for side, y0, y1 in ((1, 0.10, 0.40), (-1, -0.40, -0.10)):      # glareshield either side of the HUD pedestal
    L.box("Glareshield_%d" % side, (PX + 0.06, (y0 + y1) / 2, -0.155), (0.34, y1 - y0, 0.035), BLACK, COL)
L.box("Coaming", (PX + 0.32, 0, -0.18), (0.30, 0.80, 0.05), BLACK, COL)


def spinner(name, center):
    """empty whose local Z is the panel normal; animate rotation_euler Z (needles, ADI roll)"""
    frame = L.empty(name + "_frame", center, COL)
    frame.rotation_mode = "QUATERNION"
    frame.rotation_quaternion = PANEL_N.to_track_quat("Z", "Y")
    frame.rotation_mode = "XYZ"
    bpy.context.view_layer.update()
    sp_ = bpy.data.objects.new(name, None)
    COL.objects.link(sp_)
    sp_.parent = frame
    sp_.location = (0, 0, 0)
    bpy.context.view_layer.update()
    return sp_


def face_mat(name, **kw):
    return L.edm_material(name, tex_path=L.dial_texture(name, **kw), rough=0.6, metal=0.0)


def label_mat(name, lines, w=256, h=128, bg=(18, 18, 20, 255), ink=(235, 235, 235, 255), size=None, emissive=None):
    cv = L.Canvas(w, h, bg)
    n = len(lines)
    for i, s_ in enumerate(lines):
        if s_:
            cv.text(s_, w / 2, h * (i + 0.5) / n, size or min(h / n * 0.55, w / max(len(s_), 1) * 1.1), ink)
    return L.edm_material(name, tex_path=cv.save(name), rough=0.6, metal=0.0, emissive=emissive)


def plate(name, fx, fy, wpx, hpx, mat, out=0.004):
    return L.quad(name, fig(fx, fy, out), wpx * S, hpx * S, PANEL_N, PANEL_UP, mat, COL)


NEEDLE = L.edm_material("f20c_needle", rgb=(0.95, 0.95, 0.92), rough=0.5, metal=0.0, emissive=(0.35, 0.35, 0.3))


def gauge(name, fx, fy, rpx, fmat, needles):
    """needles: (arg, label, length_frac, width_m, deg_at_min, deg_at_max, arg_min)  (clockwise from 12)"""
    c = fig(fx, fy)
    r = rpx * S
    L.cylinder(name + "_bezel", c + PANEL_N * 0.002, c + PANEL_N * 0.022, r + 0.006, r + 0.006, BLACK, COL, n=28)
    L.disc(name + "_face", c + PANEL_N * 0.023, r, PANEL_N, fmat, COL)
    for (arg, lab, lf, wdt, a0, a1, amin) in needles:
        piv = spinner(name + "_" + lab, c + PANEL_N * 0.026)
        tip = c + PANEL_N * 0.026 + PANEL_UP * (r * lf)
        nd = L.box(name + "_" + lab, (c + PANEL_N * 0.026 + tip) / 2, (0.0015, wdt, r * lf), NEEDLE, COL, rot=ROT)
        L.set_parent(nd, piv)
        L.animate_rot(piv, arg, name + "_" + lab, "Z", {amin: -a0, 1: -a1})
    L.disc(name + "_glass", c + PANEL_N * 0.030, r, PANEL_N, HUDGLASS, COL)


ADI_BALL = []


def adi(name, fx, fy, rpx, arg_pitch, arg_roll):
    if not ADI_BALL:
        cv = L.Canvas(256, 512)
        for yy in range(512):
            cv.rect(0, yy, 256, yy + 1, (70, 130, 200, 255) if yy < 256 else (40, 40, 40, 255))
        cv.rect(0, 253, 256, 259, (255, 255, 255, 255))
        for deg in range(-80, 90, 10):
            if deg:
                yy = 256 - deg * (256 / 90.0)
                cv.rect(0, yy - 1, 256, yy + 1, (255, 255, 255, 255))
                for xx in (32, 96, 160, 224):
                    cv.text(str(abs(deg)), xx, yy - 8, 10, (255, 255, 255, 255))
        ADI_BALL.append(L.edm_material("f20c_adi_ball", tex_path=cv.save("f20c_adi_ball"), rough=0.4, metal=0.0))
    c = fig(fx, fy)
    r = rpx * S
    L.cylinder(name + "_bezel", c + PANEL_N * 0.002, c + PANEL_N * 0.024, r + 0.007, r + 0.007, BLACK, COL, n=28)
    roll = spinner(name + "_roll", c)
    pitch = bpy.data.objects.new(name + "_pitch", None)
    COL.objects.link(pitch)
    pitch.parent = roll
    pitch.location = (0, 0, 0)
    bpy.context.view_layer.update()
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=r * 0.92, location=c)
    ball = bpy.context.active_object
    ball.name = name + "_ball"
    for c_ in ball.users_collection:
        c_.objects.unlink(ball)
    COL.objects.link(ball)
    ball.data.materials.append(ADI_BALL[0])
    L.set_parent(ball, pitch)
    L.animate_rot(roll, arg_roll, name + "_roll", "Z", {-1: -180.0, 0: 0.0, 1: 180.0})
    L.animate_rot(pitch, arg_pitch, name + "_pitch", "X", {-1: -90.0, 0: 0.0, 1: 90.0})
    L.box(name + "_wings", c + PANEL_N * 0.026, (0.002, r * 1.1, 0.004), YELLOW, COL, rot=ROT)
    L.disc(name + "_glass", c + PANEL_N * 0.025, r, PANEL_N, HUDGLASS, COL)


def light(name, fx, fy, wpx, hpx, text, rgb, arg):
    """annunciator: dark legend always, bright legend scaled in by arg"""
    off = label_mat(name.lower() + "_off", text, bg=(25, 25, 25, 255), ink=(90, 90, 90, 255))
    on = label_mat(name.lower() + "_on", text, bg=(int(rgb[0] * 255), int(rgb[1] * 255), int(rgb[2] * 255), 255),
                   ink=(20, 20, 20, 255), emissive=rgb)
    plate(name + "_off", fx, fy, wpx, hpx, off, 0.004)
    root = L.empty(name + "_root", fig(fx, fy, 0.006), COL)
    q = plate(name, fx, fy, wpx, hpx, on, 0.006)
    L.set_parent(q, root)
    L.animate_scale(root, arg, name, {0: (0.001, 0.001, 0.001), 1: (1, 1, 1)})


# ---- (4) / (9) left & right digital display indicators: bezel with option-select buttons + live screen
MFD_W = 155 * S                                   # 0.136 m screen
cv = L.Canvas(256, 256, (14, 14, 16, 255))
for k in range(5):
    for (x0, y0) in ((40 + k * 40, 6), (40 + k * 40, 232), (6, 40 + k * 40), (232, 40 + k * 40)):
        cv.rect(x0, y0, x0 + 18, y0 + 18, (70, 70, 72, 255))
        cv.rect(x0 + 3, y0 + 3, x0 + 15, y0 + 15, (40, 40, 42, 255))
BEZEL = L.edm_material("f20c_mfd_bezel_osb", tex_path=cv.save("f20c_mfd_bezel_osb"), rough=0.6, metal=0.0)
for tag, fx in (("L", 412), ("R", 807)):
    fy = 415
    L.box("MFD_body_" + tag, fig(fx, fy, 0.012), (0.024, 190 * S, 210 * S), BLACK, COL, rot=ROT)
    plate("MFD_bezel_" + tag, fx, fy, 190, 210, BEZEL, 0.0245)
    face = fig(fx, fy, 0.026)
    L.quad("MFD_screen_" + tag, face, MFD_W, MFD_W, PANEL_N, PANEL_UP, SCREEN, COL)
    sym = face + PANEL_N * 0.001
    L.make_connector("PNT_MFD_%s_CENTER" % tag, sym, COL)
    L.make_connector("PNT_MFD_%s_DOWN" % tag, sym - PANEL_UP * (MFD_W / 2), COL)
    L.make_connector("PNT_MFD_%s_RIGHT" % tag, sym + PANEL_RIGHT * (MFD_W / 2), COL)

# ---- (6) HUD on its pedestal, (7) data entry panel
HUD_X, HUD_Z = PX - 0.12, -0.06
L.box("HUD_body", (PX + 0.04, 0, -0.085), (0.16, 0.16, 0.045), BLACK, COL)
for side in (1, -1):
    L.box("HUD_post_%d" % side, (HUD_X, side * 0.075, HUD_Z), (0.015, 0.012, 0.10), METAL, COL)
L.box("HUD_combiner", (HUD_X, 0, HUD_Z + 0.005), (0.004, 0.14, 0.11), HUDGLASS, COL, rot=(0, math.radians(-25), 0))
L.make_connector("PNT_HUD_CENTER", (HUD_X, 0.0, HUD_Z), COL)
L.make_connector("PNT_HUD_DOWN", (HUD_X, 0.0, HUD_Z - 0.05), COL)
L.make_connector("PNT_HUD_RIGHT", (HUD_X, -0.05, HUD_Z), COL)
cv = L.Canvas(256, 192, (30, 30, 32, 255))
keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "CLR"]]
for r_, row in enumerate(keys):
    for c_, k in enumerate(row):
        x0, y0 = 14 + c_ * 52, 10 + r_ * 42
        cv.rect(x0, y0, x0 + 44, y0 + 34, (200, 200, 200, 255))
        cv.rect(x0 + 2, y0 + 2, x0 + 42, y0 + 32, (25, 25, 25, 255))
        cv.text(k, x0 + 22, y0 + 17, 14 if len(k) == 1 else 10, (235, 235, 235, 255))
for r_, k in enumerate(["UP", "DCL", "", "NAV"]):
    if k:
        x0, y0 = 190, 10 + r_ * 42
        cv.rect(x0, y0, x0 + 52, y0 + 34, (200, 200, 200, 255))
        cv.rect(x0 + 2, y0 + 2, x0 + 50, y0 + 32, (25, 25, 25, 255))
        cv.text(k, x0 + 26, y0 + 17, 10, (235, 235, 235, 255))
cv.text("HUD INT", 50, 184, 9, (220, 220, 220, 255))
cv.text("STBY SET", 200, 184, 9, (220, 220, 220, 255))
DEP = L.edm_material("f20c_dep", tex_path=cv.save("f20c_dep"), rough=0.6, metal=0.0)
L.box("DEP_body", fig(605, 290, 0.02), (0.04, 150 * S, 112 * S), BLACK, COL, rot=ROT)
plate("DEP_face", 605, 290, 150, 112, DEP, 0.041)

# ---- centre column: (8) alternate attitude, (5) pitch trim, (24) master caution, (21) fire
adi("AltADI", 600, 520, 48, 103, 104)
gauge("PitchTrim", 525, 490, 16, face_mat("f20c_trim", labels=["DN", "", "UP"], start_deg=-120, end_deg=120, major=2, minor_per_major=2),
      [(110, "needle", 0.85, 0.002, -120, 120, -1)])
light("MasterCaution", 523, 538, 24, 50, ["MSTR", "CAUT"], (1.0, 0.65, 0.0), 120)
light("Fire", 668, 520, 22, 60, ["F", "I", "R", "E"], (1.0, 0.1, 0.05), 121)

# ---- lower left: (26) airspeed-Mach, (25) altimeter (needle + digital counter drawn by the panel indicator)
gauge("ASI", 345, 575, 60, face_mat("f20c_asi", labels=["0", "100", "200", "300", "400", "500", "600", "700", "800"],
                                    start_deg=0, end_deg=320, major=8, title="KNOTS"),
      [(100, "needle", 0.85, 0.004, 0, 320, 0)])
gauge("ALT", 455, 575, 60, face_mat("f20c_alt", labels=[str(i) for i in range(10)] + [""], start_deg=0, end_deg=360,
                                    major=10, minor_per_major=5, title="ALT"),
      [(101, "needle", 0.85, 0.004, 0, 360, 0)])
plate("ALT_counter_window", 432, 560, 50, 18, SCREEN, 0.024)

# ---- lower centre: (23) vertical velocity, (22) standby attitude
gauge("VVI", 553, 612, 45, face_mat("f20c_vvi", labels=["6", "4", "2", "0", "2", "4", "6"], start_deg=-170, end_deg=-10 + 180,
                                    major=6, title="CLIMB"), [(102, "needle", 0.85, 0.003, -170, -10 + 180, -1)])
adi("StbyADI", 643, 612, 42, 105, 106)

# ---- right column: (10) hot air leak, (11)(12)(13)(16)(17) digital engine windows, (14) hydraulics, (15) fuel
light("HotAirLeak", 940, 368, 36, 30, ["HOT", "AIR", "LEAK"], (1.0, 0.1, 0.05), 122)
for name, fy, lab in (("RPM", 412, "RPM %"), ("EGT", 447, "EGT C"), ("NOZ", 487, "NOZZLE %"), ("FF", 512, "FF PPH"), ("OIL", 549, "OIL PSI")):
    plate("Eng_%s_label" % name, 975, fy - 17, 62, 9, label_mat("f20c_lbl_" + name.lower(), [lab], w=192, h=28), 0.004)
    plate("Eng_%s_window" % name, 975, fy, 58, 24, SCREEN, 0.004)
gauge("HydUtil", 1030, 470, 18, face_mat("f20c_hyd_u", labels=["0", "", "2", "", "4"], start_deg=-135, end_deg=135, major=4,
                                        minor_per_major=1, title="UTIL"), [(108, "needle", 0.85, 0.0015, -135, 135, 0)])
gauge("HydFlt", 1030, 507, 18, face_mat("f20c_hyd_f", labels=["0", "", "2", "", "4"], start_deg=-135, end_deg=135, major=4,
                                       minor_per_major=1, title="FLT"), [(109, "needle", 0.85, 0.0015, -135, 135, 0)])
gauge("Fuel", 1010, 600, 48, face_mat("f20c_fuel", labels=["0", "1", "2", "3", "4", "5", "6"], start_deg=-135, end_deg=135,
                                      major=6, title="LBS X1000"), [(107, "needle", 0.80, 0.003, -135, 135, 0)])
plate("Fuel_totalizer_window", 1010, 628, 44, 14, SCREEN, 0.026)

# ---- under the right display: (20) data control / alphanumeric display, (19) clock, (18) nosewheel steering
plate("DCP_face", 752, 578, 98, 105, label_mat("f20c_dcp", ["MODE   RAW NO", "", "", "TAPE DPSE  FT PWR", "", "DATA ON   CAM PWR"],
                                               w=256, h=256, size=12), 0.004)
plate("DCP_win_mode", 728, 548, 20, 16, SCREEN, 0.006)
plate("DCP_win_raw", 765, 548, 22, 16, SCREEN, 0.006)
plate("Clock_face", 855, 548, 80, 40, label_mat("f20c_clock", ["TIME OF DAY", "", "START  STOP"], w=256, h=128, size=14), 0.004)
plate("Clock_window", 855, 548, 52, 14, SCREEN, 0.006)
plate("NWS_face", 885, 610, 150, 50, label_mat("f20c_nws", ["NOSEWHEEL", "STEERING", "FLIGHT TEST"], w=256, h=96, size=16), 0.004)
light("NWS", 830, 610, 26, 26, ["NWS"], (0.2, 1.0, 0.3), 123)

# ---- left: (1) gear lights, (2) drag chute handle, (3) flap indicator, (28) gear lever
plate("GearPanel", 198, 530, 90, 160, label_mat("f20c_gearpanel", ["LG UP", "", "", "", "", "", "LG DN"], w=128, h=224, size=12), 0.004)
for i, fx in enumerate((168, 198, 228)):
    light("GearLight_%d" % i, fx, 478, 18, 18, [""], (0.1, 1.0, 0.2), 119)
gl = spinner("GearLever", fig(198, 590, 0.01))
L.cylinder("GearLever_arm", fig(198, 590, 0.01), fig(198, 590, 0.08), 0.006, 0.006, METAL, COL, n=8, parent=gl)
L.cylinder("GearLever_wheel", fig(198, 590, 0.075), fig(198, 590, 0.095), 0.018, 0.018,
           L.edm_material("f20c_wheel_knob", rgb=(0.9, 0.9, 0.9)), COL, n=14, parent=gl)
L.animate_rot(gl, 112, "gear_lever", "X", {0: 25.0, 1: -25.0})
plate("DragChute", 262, 420, 60, 34, label_mat("f20c_chute", ["DRAG", "CHUTE"], w=128, h=64, bg=(200, 160, 20, 255), ink=(20, 20, 20, 255)), 0.01)
gauge("Flaps", 282, 352, 14, face_mat("f20c_flaps", labels=["UP", "", "DN"], start_deg=-90, end_deg=90, major=2, minor_per_major=1),
      [(111, "needle", 0.8, 0.0015, -90, 90, 0)])

# ---- panel-wide indicator (digital engine windows, fuel totalizer, altimeter counter, clock, data control):
#      FOV units, half-size PNL_H metres, centred on the panel; +x = pilot's right
PNL_C, PNL_H = (607, 470), 0.40
pc = fig(*PNL_C, out=0.0075)
L.make_connector("PNT_PNL_CENTER", pc, COL)
L.make_connector("PNT_PNL_DOWN", pc - PANEL_UP * PNL_H, COL)
L.make_connector("PNT_PNL_RIGHT", pc + PANEL_RIGHT * PNL_H, COL)

# ------------------------------------------------------------------ stick, throttle
stick_base = Vector((0.33, 0, FLOOR_Z + 0.02))
sr = L.empty("Stick_roll", stick_base, COL)
sp = L.empty("Stick_pitch", stick_base, COL, parent=sr)
L.cylinder("Stick_boot", stick_base, stick_base + Vector((0, 0, 0.10)), 0.06, 0.03, BLACK, COL, n=12, parent=sp)
L.cylinder("Stick_shaft", stick_base, stick_base + Vector((-0.03, 0, 0.42)), 0.012, 0.012, METAL, COL, n=10, parent=sp)
L.cylinder("Stick_grip", stick_base + Vector((-0.03, 0, 0.42)), stick_base + Vector((-0.05, 0, 0.55)), 0.02, 0.018,
           BLACK, COL, n=12, parent=sp)
L.animate_rot(sp, 113, "stick_pitch", "Y", {-1: 14.0, 0: 0.0, 1: -14.0})      # +1 = stick back
L.animate_rot(sr, 114, "stick_roll", "X", {-1: -14.0, 0: 0.0, 1: 14.0})       # +1 = stick right

thr_piv = L.empty("Throttle_pivot", (-0.30, 0.37, -0.62), COL)
L.box("Throttle_slot", (-0.25, 0.37, -0.478), (0.30, 0.02, 0.004), BLACK, COL)
L.cylinder("Throttle_arm", (-0.30, 0.37, -0.62), (-0.30, 0.37, -0.42), 0.012, 0.012, METAL, COL, n=8, parent=thr_piv)
L.box("Throttle_grip", (-0.30, 0.36, -0.39), (0.07, 0.05, 0.08), BLACK, COL, parent=thr_piv)
L.animate_rot(thr_piv, 115, "throttle", "Y", {0: 22.0, 1: -22.0})

# ------------------------------------------------------------------ ejection seat
L.box("Seat_pan", (-0.05, 0, -0.78), (0.42, 0.42, 0.08), SEAT, COL)
L.box("Seat_cushion", (-0.03, 0, -0.73), (0.38, 0.38, 0.04), CUSHION, COL)
L.box("Seat_back", (-0.30, 0, -0.38), (0.10, 0.44, 0.80), SEAT, COL, rot=(0, math.radians(-14), 0))
L.box("Seat_headbox", (-0.40, 0, 0.10), (0.16, 0.30, 0.26), SEAT, COL, rot=(0, math.radians(-14), 0))
L.cylinder("Seat_handle", (-0.05, 0.18, -0.70), (0.05, 0.18, -0.70), 0.01, 0.01, YELLOW, COL, n=8)

# ------------------------------------------------------------------ windscreen & canopy (same sections as the exterior)
ws = [(3.60, 0, 0.48, 0.10, 0.03, 0.01, 2.0), (3.20, 0, 0.48, 0.40, 0.30, 0.01, 2.0), (2.82, 0, 0.48, 0.47, 0.50, 0.01, 2.0)]
L.loft("WS_glass", L.interp_sections(rel(ws), 4), GLASS, COL, n=32, cap_start=False, cap_end=False, upper_only=True)
L.loft("WS_bow", rel([(2.84, 0, 0.48, 0.48, 0.51, 0.01, 2.0), (2.78, 0, 0.48, 0.48, 0.51, 0.01, 2.0)]),
       BLACK, COL, n=32, cap_start=False, cap_end=False, upper_only=True)
can = L.hinge("Canopy_hinge", (1.00 - EYE.x, 0.4, 0.70 - EYE.z), (1.00 - EYE.x, -0.4, 0.70 - EYE.z), COL)
cp = [(2.78, 0, 0.48, 0.48, 0.51, 0.01, 2.0), (2.30, 0, 0.48, 0.48, 0.56, 0.01, 2.0),
      (1.92, 0, 0.48, 0.47, 0.565, 0.01, 2.0), (1.40, 0, 0.48, 0.42, 0.50, 0.01, 2.0), (0.99, 0, 0.48, 0.36, 0.38, 0.01, 2.0)]
g = L.loft("Canopy_glass", L.interp_sections(rel(cp), 4), GLASS, COL, n=32, cap_start=False, cap_end=False, upper_only=True)
f = L.loft("Canopy_frame", rel([(1.10, 0, 0.48, 0.38, 0.41, 0.01, 2.0), (0.99, 0, 0.48, 0.36, 0.38, 0.01, 2.0)]),
           BLACK, COL, n=32, cap_start=False, cap_end=False, upper_only=True)
for o in (g, f):
    L.set_parent(o, can)
L.animate_rot(can, 118, "canopy", "Y", {0: 0.0, 1: 30.0})      # same hinge & travel as the exterior canopy

bpy.context.scene.frame_set(100)
L.export_edm(os.path.join(OUT_DIR, "Cockpit_F20A.edm"))
