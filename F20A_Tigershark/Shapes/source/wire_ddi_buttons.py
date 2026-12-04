"""Prepare the hand-edited cockpit .blend (MFDButton meshes separated) for DCS:
 * names the 40 DDI bezel buttons PNT_DDI_L_PB01..20 / PNT_DDI_R_PB01..20 by their position
   (NTM fig 1-63: PB-1..5 left column bottom-to-top, PB-6..10 top row left-to-right, PB-11..15 right column
   top-to-bottom, PB-16..20 bottom row right-to-left; pilot's left = +Y, up = +Z in this model)
 * puts the PNT_MFD_L/R_* display connectors on the real screen faces (centre, half width, just in front)
 * adds PNT_RWR_CENTER / _DOWN / _RIGHT on the RWR scope mesh (copies of an existing connector)
The caps get their push-in animation (args 1500..1539, see clickabledata.lua) and their origin on the front face.
usage: blender --background in.blend --python wire_ddi_buttons.py -- out.blend   (or python3 with the bpy module)
Then export Cockpit_F20A.edm with ED's EDM exporter as usual."""
import bpy, sys
from mathutils import Vector, Matrix

DDI_PB_ARG0 = dict(L=1499, R=1519)   # push-in args pressed by Cockpit/Scripts/clickabledata.lua: left PB-n = 1499+n, right = 1519+n
DDI_PB_TRAVEL = 0.0015               # 1.5 mm into the bezel (+X, pilot looks along +X)


def origin_to_front(o):
    """Bake the transform, then put the origin on the centre of the pilot-facing (-X) face so the node sits on the cap."""
    o.data.transform(o.matrix_world)
    o.matrix_world.identity()
    vs = [v.co.copy() for v in o.data.vertices]
    xf = min(v.x for v in vs)
    front = [v for v in vs if v.x < xf + 0.0002]
    p = Vector((xf, (min(v.y for v in front) + max(v.y for v in front)) / 2, (min(v.z for v in front) + max(v.z for v in front)) / 2))
    o.data.transform(Matrix.Translation(-p))
    o.location = p


def animate_push(o, arg):
    """Action '<arg>_<name>_push' (EDM convention: frame = 100 + arg*100), linear, X moves 1.5 mm at arg 1."""
    o.animation_data_clear()
    o.animation_data_create()
    x0 = o.location.x
    for av, x in ((0, x0), (1, x0 + DDI_PB_TRAVEL)):
        o.location.x = x
        o.keyframe_insert("location", index=0, frame=100 + av * 100)
    o.location.x = x0
    act = o.animation_data.action
    act.name = "%d_%s_push" % (arg, o.name.lower())
    fcs = act.fcurves if hasattr(act, "fcurves") else [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]
    for f in fcs:
        for kp in f.keyframe_points:
            kp.interpolation = "LINEAR"

def add_connector(cap, pnt_name):
    """DCS clickables are EDM *connectors* (Empty objects of type CONNECTOR), never plain meshes. The connector is a child
    of the cap so it follows the push-in animation; its scale is the half extent of the hit box (cube display size 1)."""
    vs = [v.co for v in cap.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c, half = (mn + mx) / 2, (mx - mn) / 2
    e = bpy.data.objects.new(pnt_name, None)
    e.empty_display_type = "CUBE"
    e.empty_display_size = 1.0
    for col in cap.users_collection:
        col.objects.link(e)
    e.parent = cap
    e.location = c
    e.scale = (max(half.x, 0.005), max(half.y, 0.004) * 1.25, max(half.z, 0.004) * 1.25)   # a little generous: easier to hit
    e.EDMProps.SPECIAL_TYPE = "CONNECTOR"
    return e


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[-2:]
src, out = (args[0], args[1]) if len(args) >= 2 else (None, args[0])
if src:
    bpy.ops.wm.open_mainfile(filepath=src)
objs = bpy.data.objects

# ---- remove exact duplicate meshes (same vertices, faces, materials at the same place): they z-fight
import numpy as np
_seen, _dead = {}, []
for _o in list(objs):
    if _o.type != "MESH" or len(_o.data.vertices) == 0 or _o.name.startswith(("MFDButton", "UFCButton", "MasterArm", "Stick", "Throttle", "LeftMFD", "RightMFD", "RWR")):
        continue
    _n = len(_o.data.vertices)
    _co = np.empty(_n * 3); _o.data.vertices.foreach_get("co", _co); _co = _co.reshape(-1, 3)
    _M = np.array(_o.matrix_world); _co = _co @ _M[:3, :3].T + _M[:3, 3]
    _key = (_n, len(_o.data.polygons), tuple(_co.min(0).round(4)), tuple(_co.max(0).round(4)), round(float(_co.sum()), 2),
            tuple(m.name if m else "" for m in _o.data.materials))
    if _key in _seen:
        _dead.append(_o)
    else:
        _seen[_key] = _o
for _o in _dead:
    bpy.data.objects.remove(_o, do_unlink=True)
print("removed %d duplicate (z-fighting) meshes" % len(_dead))


def bbox(o):
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return mn, mx


report = []
for side, screen in (("L", "LeftMFD"), ("R", "RightMFD")):
    mn, mx = bbox(objs[screen])
    cy, cz = (mn.y + mx.y) / 2, (mn.z + mx.z) / 2
    half = ((mx.y - mn.y) + (mx.z - mn.z)) / 4
    face_x = mn.x - 0.0005                                  # just in front of the glass (pilot looks along +X)
    # display connectors on the screen face
    objs["PNT_MFD_%s_CENTER" % side].location = (face_x, cy, cz)
    objs["PNT_MFD_%s_DOWN" % side].location = (face_x, cy, cz - half)
    objs["PNT_MFD_%s_RIGHT" % side].location = (face_x, cy - half, cz)
    report.append("PNT_MFD_%s centre (%.4f, %.4f, %.4f) half %.4f" % (side, face_x, cy, cz, half))
    # buttons around this screen
    btn = []
    for o in objs:
        if o.type == "MESH" and (o.name.startswith("MFDButton") or o.name.startswith("PNT_DDI_%s_" % side)
                                 or o.name.startswith("BTN_DDI_%s_" % side)):
            a, b = bbox(o)
            c = (a + b) / 2
            if abs(c.y - cy) < 0.12 and abs(c.z - cz) < 0.12:
                btn.append((o, c.y - cy, c.z - cz))
    assert len(btn) == 20, "%s DDI: found %d buttons" % (side, len(btn))
    left = sorted([b for b in btn if b[1] > half * 0.9], key=lambda b: b[2])            # bottom -> top
    top = sorted([b for b in btn if b[2] > half * 0.9 and abs(b[1]) <= half * 0.9], key=lambda b: -b[1])   # left -> right
    right = sorted([b for b in btn if b[1] < -half * 0.9], key=lambda b: -b[2])         # top -> bottom
    bottom = sorted([b for b in btn if b[2] < -half * 0.9 and abs(b[1]) <= half * 0.9], key=lambda b: b[1])  # right -> left
    assert [len(left), len(top), len(right), len(bottom)] == [5, 5, 5, 5], (side, len(left), len(top), len(right), len(bottom))
    for n, b in enumerate(left + top + right + bottom, start=1):
        name = "BTN_DDI_%s_PB%02d" % (side, n)          # the visible cap mesh; the clickable connector is PNT_DDI_*
        b[0].name = name
        b[0].data.name = name
        origin_to_front(b[0])
        animate_push(b[0], DDI_PB_ARG0[side] + n)
        add_connector(b[0], "PNT_DDI_%s_PB%02d" % (side, n))
    report.append("%s DDI: 20 caps BTN_DDI_%s_PB01..20 + connectors PNT_DDI_%s_PB01..20" % (side, side, side))

# RWR scope connectors (azimuth indicator face)
if "PNT_RWR_CENTER" not in objs and "RWR" in objs:
    mn, mx = bbox(objs["RWR"])
    cy, cz = (mn.y + mx.y) / 2, (mn.z + mx.z) / 2
    half = min(mx.y - mn.y, mx.z - mn.z) / 2 * 0.97          # the CRT is inside the bezel
    fx = mn.x - 0.0005
    for suffix, loc in (("CENTER", (fx, cy, cz)), ("DOWN", (fx, cy, cz - half)), ("RIGHT", (fx, cy - half, cz))):
        e = objs["PNT_MFD_L_CENTER"].copy()                  # keeps the EDM connector type
        e.name = "PNT_RWR_" + suffix
        e.location = loc
        for col in objs["PNT_MFD_L_CENTER"].users_collection:
            col.objects.link(e)
    report.append("PNT_RWR centre (%.4f, %.4f, %.4f) half %.4f (RWR mesh %s..%s)" % (fx, cy, cz, half,
                  [round(v, 3) for v in mn], [round(v, 3) for v in mx]))

# ---- master arm toggle (arg 1700: 0 = SAFE, 1 = ARM; PNT_MASTER_ARM -> devices.WEAPONS MASTER_ARM_SET)
import math
MASTER_ARM_ARG = 1700
if "MasterArm" in objs:
    ma = objs["MasterArm"]
    ma.data.transform(ma.matrix_world); ma.matrix_world.identity()
    vs = [v.co.copy() for v in ma.data.vertices]
    pivot = Vector((max(v.x for v in vs), (min(v.y for v in vs) + max(v.y for v in vs)) / 2, (min(v.z for v in vs) + max(v.z for v in vs)) / 2))
    ma.data.transform(Matrix.Translation(-pivot)); ma.location = pivot      # origin at the base of the lever
    ma.name = "SW_MASTER_ARM"; ma.data.name = "SW_MASTER_ARM"
    ma.rotation_mode = "XYZ"
    ma.animation_data_clear(); ma.animation_data_create()
    for av, ang in ((0, -25.0), (1, 25.0)):          # lever tips about the lateral (Y) axis: down = SAFE, up = ARM
        ma.rotation_euler = (0.0, math.radians(ang), 0.0)
        ma.keyframe_insert("rotation_euler", frame=100 + av * 100)     # all three channels: the EDM exporter needs a complete rotation
    ma.rotation_euler = (0.0, math.radians(-25.0), 0.0)
    ma.animation_data.action.name = "%d_sw_master_arm_tumb" % MASTER_ARM_ARG
    fcs = ma.animation_data.action.fcurves if hasattr(ma.animation_data.action, "fcurves") else [f for l in ma.animation_data.action.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]
    for f in fcs:
        for kp in f.keyframe_points:
            kp.interpolation = "LINEAR"
    _c = add_connector(ma, "PNT_MASTER_ARM")
    _c.scale = (max(_c.scale.x, 0.015), max(_c.scale.y, 0.015), max(_c.scale.z, 0.015))   # easy to hit: a 1 cm lever
    report.append("master arm switch wired: SW_MASTER_ARM arg %d + PNT_MASTER_ARM" % MASTER_ARM_ARG)

bpy.context.scene.frame_set(100)
bpy.ops.wm.save_as_mainfile(filepath=out)
print("\n".join(report))
print("saved", out)
