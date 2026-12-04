# F-20A external model  =  your F-20ANativeModel.blend  +  animation rig  ->  Shapes/F20A.edm
#
#   * the native meshes are converted to EDM materials (textures referenced by name),
#   * control surfaces / canopy are separated from the native skin (by loose part + region),
#     given real hinge pivots fitted to the model's own edges, and animated,
#   * the native model has NO landing gear, so a detailed gear set is built here and animated,
#   * collision shells / connectors are rebuilt for the damage cells + gear contact in the Lua.
# Your original file in Documents is only read, never written.
# Run: blender --background --python build_native_animated.py
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy, bmesh, addon_utils
from mathutils import Vector, Matrix
import f20lib as L

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "F20A.edm"))
SRC = os.path.join(HERE, "F-20ANativeModel.blend")
DEBUG_COLORS = os.environ.get("F20_DEBUG") == "1"

ARGS = dict(nose_gear=0, right_gear=3, left_gear=5, nose_steer=2, flap_r=9, flap_l=10,
            ail_r=11, ail_l=12, slat_r=13, slat_l=14, stab_r=15, stab_l=16, rudder=17,
            speedbrake=21, afterburner=28, canopy=38, nozzle=89,
            wheel_nose=101, wheel_r=102, wheel_l=103)
GROUND = -1.55

bpy.ops.wm.open_mainfile(filepath=SRC)
addon_utils.enable("io_scene_edm", default_set=True)
import io_scene_edm
data = os.path.join(os.path.dirname(io_scene_edm.__file__), "data")
for name in ("EDM_Default_Material", "EDM_Glass_Material"):
    with bpy.data.libraries.load(os.path.join(data, name + ".blend")) as (src, dst):
        dst.node_groups = [n for n in src.node_groups if n == name]
scene = bpy.context.scene
scene.render.fps = 30
scene.frame_start, scene.frame_end = 0, 200
scene.frame_set(100)


# ============================================================ native materials -> EDM
def tex_images(mat):
    base = norm = None
    for n in mat.node_tree.nodes:
        if n.bl_idname == "ShaderNodeTexImage" and n.image:
            if n.image.name.lower().rsplit(".", 1)[0].endswith("_n"):
                norm = n.image
            elif base is None:
                base = n.image
    return base, norm


def convert(mat):
    base, norm = tex_images(mat)
    is_glass = any(k in mat.name.lower() for k in ("glass", "mirror", "chrome"))
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if base is None:
        base = bpy.data.images.new(mat.name + "_flat", 8, 8)
        base.generated_color = (0.55, 0.62, 0.68, 0.25) if is_glass else (0.5, 0.5, 0.5, 1)
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = base
    if is_glass:
        g = nt.nodes.new("EdmGlassShaderNodeType"); g.node_tree = bpy.data.node_groups["EDM_Glass_Material"]
        for s in g.inputs:
            if s.name.startswith("Glass Color") or s.name.startswith("Diffuse Color"):
                nt.links.new(t.outputs["Color"], s)
        nt.links.new(g.outputs[0], out.inputs["Surface"])
        return
    e = nt.nodes.new("EdmDefaultShaderNodeType"); e.node_tree = bpy.data.node_groups["EDM_Default_Material"]
    nt.links.new(t.outputs["Color"], e.inputs["Base Color"])
    if norm:
        norm.colorspace_settings.name = "Non-Color"
        tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = norm
        nt.links.new(tn.outputs["Color"], e.inputs["Normal (Non-Color)"])
    rm = e.inputs.get("RoughMet (Non-Color)")
    if rm is not None:
        rm.default_value = (1.0, 0.55, 0.1, 1.0)
    nt.links.new(e.outputs["BSDF"], out.inputs["Surface"])


for m in list(bpy.data.materials):
    if m.users and m.node_tree:
        convert(m)

COL = bpy.data.collections.new("F20A")
scene.collection.children.link(COL)
CLS = bpy.data.collections.new("Collision")
COL.children.link(CLS)
M = dict(
    metal=L.edm_material("f20a_metal", rgb=(0.30, 0.29, 0.28), rough=0.35, metal=0.9),
    chrome=L.edm_material("f20a_chrome", rgb=(0.72, 0.72, 0.74), rough=0.15, metal=1.0),
    black=L.edm_material("f20a_black", rgb=(0.03, 0.03, 0.035), rough=0.8, metal=0.0),
    tire=L.edm_material("f20a_tire", rgb=(0.05, 0.05, 0.05), rough=0.95, metal=0.0),
    gear=L.edm_material("f20a_gear", rgb=(0.80, 0.80, 0.78), rough=0.45, metal=0.3),
    brake=L.edm_material("f20a_brake", rgb=(0.35, 0.22, 0.15), rough=0.6, metal=0.8),
    flame=L.edm_material("f20a_flame", rgb=(1.0, 0.55, 0.15), emissive=(1.0, 0.55, 0.2)),
    shell=L.edm_material("f20a_shell", rgb=(1, 0, 1)),
)

# ============================================================ low-detail cockpit for the EXTERNAL model
# The detailed cockpit lives in Cockpit/Shape/Cockpit_F20A.edm. From outside you only see through the canopy, so the
# HUD, DDIs, gauges, label sheets, lamps and mirror are dropped and the seat is decimated.
INTERIOR_DROP = ("002", "007", "010", "012", "013", "014", "015", "016", "018", "019", "020", "021", "022", "023", "024",
                 "025", "026", "027", "028", "030", "032", "033")
INTERIOR_DECIMATE = {"031": 0.12}                 # pilot seat: ratio of faces kept
for _suffix in INTERIOR_DROP:
    _ob = bpy.data.objects.get("f_20a_cockpit_0." + _suffix)
    if _ob is not None:
        _me = _ob.data
        bpy.data.objects.remove(_ob, do_unlink=True)
        if _me.users == 0:
            bpy.data.meshes.remove(_me)
for _suffix, _ratio in INTERIOR_DECIMATE.items():
    _ob = bpy.data.objects.get("f_20a_cockpit_0." + _suffix)
    if _ob is not None:
        _before = len(_ob.data.vertices)
        _mod = _ob.modifiers.new("lowdetail", "DECIMATE")
        _mod.ratio = _ratio
        _ev = _ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        _new = bpy.data.meshes.new_from_object(_ev)
        _ob.modifiers.remove(_mod)
        _old = _ob.data
        _ob.data = _new
        if _old.users == 0:
            bpy.data.meshes.remove(_old)
        print("COCKPIT LOW DETAIL", _ob.name, _before, "->", len(_new.vertices), "verts")

# ============================================================ native meshes: bake + part analysis
native = [o for o in bpy.data.objects if o.type == "MESH"]
for ob in native:
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    COL.objects.link(ob)
    ob.data.transform(ob.matrix_world)           # bake the import rotation into the vertices
    ob.matrix_world = Matrix.Identity(4)
for c in list(bpy.data.collections):
    if c.name == "Collection":
        scene.collection.children.unlink(c)
        bpy.data.collections.remove(c)
bpy.context.view_layer.update()


def components(n, e):
    lab = np.arange(n)
    while True:
        a = lab[e[:, 0]]; b = lab[e[:, 1]]; m = np.minimum(a, b)
        new = lab.copy()
        np.minimum.at(new, e[:, 0], m); np.minimum.at(new, e[:, 1], m)
        np.minimum.at(new, a, m); np.minimum.at(new, b, m)
        new = new[new]
        if (new == lab).all():
            return lab
        lab = new


class PartInfo:
    """Loose-part labelling of a mesh + per-part bounding boxes."""
    def __init__(self, ob):
        me = ob.data
        n = len(me.vertices)
        self.co = np.empty(n * 3); me.vertices.foreach_get("co", self.co); self.co = self.co.reshape(-1, 3)
        e = np.empty(len(me.edges) * 2, dtype=np.int64); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
        lab = components(n, e)
        _, self.vlab = np.unique(lab, return_inverse=True)
        k = self.vlab.max() + 1
        self.mn = np.full((k, 3), 1e9); self.mx = np.full((k, 3), -1e9)
        np.minimum.at(self.mn, self.vlab, self.co); np.maximum.at(self.mx, self.vlab, self.co)
        ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
        lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
        self.face_part = self.vlab[lv[ls]]
        self.k = k

    def contained(self, lo, hi, tol=0.03):
        lo = np.array(lo) - tol; hi = np.array(hi) + tol
        return ((self.mn >= lo).all(1)) & ((self.mx <= hi).all(1))


def extract_faces(src_me, face_mask, name):
    """New object holding the masked faces of the pristine mesh `src_me` (UVs/normals/material kept)."""
    out_me = src_me.copy(); out_me.name = name
    bm = bmesh.new(); bm.from_mesh(out_me); bm.faces.ensure_lookup_table()
    kill = [bm.faces[i] for i in np.nonzero(~face_mask)[0]]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(out_me); bm.free()
    new = bpy.data.objects.new(name, out_me)
    COL.objects.link(new)
    return new


def remove_faces(ob, face_mask):
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.faces.ensure_lookup_table()
    kill = [bm.faces[i] for i in np.nonzero(face_mask)[0]]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data); bm.free()


def part_vertices(ob):
    a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


# ---- gather classification on the two big skin meshes (+ canopy glass)
OB = {n: bpy.data.objects["f_20a_cockpit_0." + n] for n in ("001", "006", "008")}
INFO = {k: PartInfo(v) for k, v in OB.items()}
SIDES = ((1, "L"), (-1, "R"))
GROUPS = {}          # name -> list of (objkey, face mask)


CLAIMED = {k: np.zeros(INFO[k].k, dtype=bool) for k in INFO}
ORIG = {k: OB[k].data.copy() for k in OB}


def add_group(name, key, part_mask):
    part_mask = part_mask & ~CLAIMED[key]
    CLAIMED[key] |= part_mask
    GROUPS.setdefault(name, []).append((key, part_mask[INFO[key].face_part]))


def mirror_box(lo, hi, sy):                      # y range given for +Y (left), mirrored for the right wing
    lo = list(lo); hi = list(hi)
    if sy < 0:
        lo[1], hi[1] = -hi[1], -lo[1]
    return lo, hi


def fit_edge(pts, along, across, fwd, nbins=14):
    """Line `across = a + b*along` through the forward/aft-most edge of pts."""
    bins = np.linspace(pts[:, along].min(), pts[:, along].max(), nbins + 1)
    xs, ys = [], []
    for i in range(nbins):
        m = (pts[:, along] >= bins[i]) & (pts[:, along] <= bins[i + 1])
        if m.sum() < 3:
            continue
        sel = pts[m]
        v = sel[:, across].max() if fwd else sel[:, across].min()
        edge = sel[np.abs(sel[:, across] - v) < 0.03]
        xs.append(edge[:, along].mean()); ys.append(v)
    b, a = np.polyfit(xs, ys, 1)
    return a, b, pts[:, along].min(), pts[:, along].max()


HINGES = {}


def refine_surface(inf, cand, along, across, fwd, area_min, margin=0.02, flip_y=False):
    """Fit the hinge line to the big skin parts of `cand`, then drop parts that stick out past it."""
    ids = np.nonzero(cand)[0]
    ext = inf.mx[ids] - inf.mn[ids]
    area = ext[:, 0] * ext[:, 1]
    skin = ids[area >= area_min]
    pts = inf.co[np.isin(inf.vlab, skin)].copy()
    if flip_y:
        pts[:, 1] = np.abs(pts[:, 1])
    a, b, t0, t1 = fit_edge(pts, along, across, fwd)
    keep = cand.copy()
    for i in ids:
        c = (inf.mn[i] + inf.mx[i]) / 2
        cc = abs(c[along]) if (flip_y and along == 1) else c[along]
        h = a + b * cc
        if fwd and inf.mn[i, across] > h + margin:
            keep[i] = False
        if (not fwd) and inf.mx[i, across] < h - margin:
            keep[i] = False
    return keep, (a, b, t0, t1)


for sy, tag in SIDES:
    inf = INFO["008"]
    # trailing-edge surfaces share one box; the aileron/flap split is at |y| = 2.175
    lo, hi = mirror_box((-2.62, 0.84, -0.36), (-1.50, 3.05, -0.08), sy)
    box = inf.contained(lo, hi)
    cy = np.abs((inf.mn[:, 1] + inf.mx[:, 1]) / 2)
    for nm, cand in (("Aileron_", box & (cy > 2.175)), ("Flap_", box & (cy <= 2.175))):
        keep, fit = refine_surface(inf, cand, 1, 0, True, 0.15, flip_y=(sy < 0))
        add_group(nm + tag, "008", keep)
        HINGES[nm + tag] = fit
    lo, hi = mirror_box((-1.50, 1.30, -0.32), (0.25, 3.75, -0.10), sy)
    cand = inf.contained(lo, hi)
    keep, fit = refine_surface(inf, cand, 1, 0, False, 0.5, flip_y=(sy < 0))
    add_group("Slat_" + tag, "008", keep)
    HINGES["Slat_" + tag] = fit
    lo, hi = mirror_box((-6.30, 0.57, -0.45), (-3.80, 2.45, -0.12), sy)
    add_group("Stab_" + tag, "008", inf.contained(lo, hi))
# rudder = the hinged panel on the lower fin (forward edge is the model's panel line)
add_group("Rudder", "008", inf.contained((-5.70, -0.25, 1.03), (-4.76, 0.25, 1.90), tol=0.01))
# canopy (everything aft of the windscreen bow at x = 3.30)
for key, zmin in (("001", 0.75), ("008", 0.47)):
    inf = INFO[key]
    c = inf.contained((1.40, -0.47, 0.47), (3.30, 0.47, 1.06), tol=0.02) & (inf.mx[:, 2] > zmin)
    add_group("Canopy", key, c)
inf = INFO["006"]
add_group("Canopy", "006", ((inf.mn[:, 0] + inf.mx[:, 0]) / 2) < 3.30)

# ---- the model's own landing gear (stowed in the bays): doors, struts, wheels
inf = INFO["008"]
_ex = inf.mx - inf.mn
_ctr = (inf.mx + inf.mn) / 2
_area = np.maximum.reduce([_ex[:, 0] * _ex[:, 1], _ex[:, 0] * _ex[:, 2], _ex[:, 1] * _ex[:, 2]])
SHEET = (_ex.min(1) < 0.05) & (_area > 0.10)          # sheet-like bay walls / ceilings / door skins
_me = ORIG["008"]
_co = np.empty(len(_me.vertices) * 3); _me.vertices.foreach_get("co", _co); _co = _co.reshape(-1, 3)
_ls = np.empty(len(_me.polygons), dtype=np.int64); _me.polygons.foreach_get("loop_start", _ls)
_lt = np.empty(len(_me.polygons), dtype=np.int64); _me.polygons.foreach_get("loop_total", _lt)
_lv = np.empty(len(_me.loops), dtype=np.int64); _me.loops.foreach_get("vertex_index", _lv)
FACE_Y = np.add.reduceat(_co[_lv, 1], _ls) / _lt

# nose-gear doors (two halves, split on the centreline by face)
_pm = inf.contained((3.95, -0.13, -0.46), (5.40, 0.13, -0.40), tol=0.0) & ~CLAIMED["008"]
CLAIMED["008"] |= _pm
for _tag, _sgn in (("L", 1), ("R", -1)):
    GROUPS["NoseDoor_" + _tag] = [("008", _pm[inf.face_part] & ((FACE_Y * _sgn) > 0))]
add_group("NoseWheel", "008", inf.contained((4.80, -0.14, -0.40), (5.32, 0.14, 0.06), tol=0.0))
add_group("NoseStrut", "008", inf.contained((3.90, -0.13, -0.46), (4.85, 0.13, 0.00), tol=0.0)
          & ~SHEET & ~((_ex.min(1) < 0.07) & (_area > 0.04)) & ~((_ex[:, 0] < 0.1) & (_ex[:, 2] > 0.25) & (np.abs(_ctr[:, 1]) > 0.085)) & ~((_ctr[:, 2] > -0.13) & (_ex[:, 2] < 0.05)))
for sy, tag in SIDES:
    wheel_ok = ((_ctr[:, 1] * sy) > 0) & (((_ctr[:, 0] + 1.145) ** 2 + (np.abs(_ctr[:, 1]) - 0.615) ** 2) < 0.34 ** 2)
    lo, hi = mirror_box((-1.55, 0.26, -0.405), (-0.78, 0.92, -0.225), sy)
    lo3, hi3 = mirror_box((-1.55, 0.26, -0.43), (-0.78, 0.92, -0.225), sy)
    small = (_ex[:, 0] < 0.2) & (_ex[:, 1] < 0.2)
    disc = ((_ctr[:, 1] * sy) > 0) & (np.abs(_ctr[:, 0] + 1.145) < 0.07) & (np.abs(np.abs(_ctr[:, 1]) - 0.62) < 0.08) & (_ex[:, 0] > 0.47) & (_ex[:, 0] < 0.6)         & (_ex[:, 1] > 0.47) & (_ex[:, 1] < 0.6) & (_ex[:, 2] < 0.05) & (_ctr[:, 2] > -0.43) & (_ctr[:, 2] < -0.19)
    ring = ((_ctr[:, 1] * sy) > 0) & (np.abs(_ctr[:, 0] + 1.145) < 0.06) & (np.abs(np.abs(_ctr[:, 1]) - 0.62) < 0.06)         & (_ex[:, 0] > 0.26) & (_ex[:, 0] < 0.46) & (_ex[:, 1] > 0.26) & (_ex[:, 1] < 0.46) & (_ex[:, 2] < 0.05)         & (_ctr[:, 2] > -0.43) & (_ctr[:, 2] < -0.19)
    add_group("MainWheel_" + tag, "008", disc | ring | (wheel_ok & (inf.contained(lo, hi, tol=0.0) | (inf.contained(lo3, hi3, tol=0.0) & small))))
    # bay / strut doors stay closed (skin panels); only the legs, wheels and nose doors move
    lo, hi = mirror_box((-1.45, 0.86, -0.30), (-0.90, 1.75, -0.12), sy)
    add_group("MainStrut_" + tag, "008", inf.contained(lo, hi, tol=0.0) & ~SHEET
              & ~((_ctr[:, 0] > -1.05) & (np.abs(_ctr[:, 1]) > 1.30)))

PIECES = {}
for gname, lst in GROUPS.items():
    verts_all = []
    for key, fm in lst:
        if fm.any():
            sub = extract_faces(ORIG[key], fm, gname + "_" + key)
            PIECES.setdefault(gname, []).append(sub)
    n = sum(len(o.data.polygons) for o in PIECES.get(gname, []))
    print("GROUP", gname, "faces", n, "pieces", len(PIECES.get(gname, [])))


for key in OB:
    remove_faces(OB[key], CLAIMED[key][INFO[key].face_part])


def group_points(gname):
    return np.vstack([part_vertices(o) for o in PIECES[gname]])


def join_group(gname):
    objs = PIECES[gname]
    if len(objs) > 1:
        L.join(objs, gname)
    objs[0].name = gname
    return objs[0]


# ============================================================ rig helpers
def rot_keys(piv, arg, label, keys):
    L.animate_rot(piv, arg, label, "Y", keys)


def surface(gname, arg_key, keys, label, sy):
    """Hinged surface: pivot on the line fitted in classification (forward edge; aft edge for slats)."""
    ob = join_group(gname)
    a, b, y0, y1 = HINGES[gname]
    pts = part_vertices(ob)
    edge_z = float(pts[np.abs(pts[:, 0] - (a + b * np.abs(pts[:, 1]))) < 0.06][:, 2].mean())
    ya, yb = y0, y1                                   # |y| range, axis points to +Y
    if sy < 0:
        ya, yb = -y1, -y0
    xa = a + b * abs(ya); xb = a + b * abs(yb)
    p0 = (xa, ya, edge_z); p1 = (xb, yb, edge_z)
    piv = L.hinge(gname + "_hinge", p0, p1, COL)
    L.set_parent(ob, piv)
    rot_keys(piv, ARGS[arg_key], label, keys)
    print("HINGE", gname, [round(float(v), 3) for v in p0], [round(float(v), 3) for v in p1])
    return piv


for sy, tag in SIDES:
    s = tag.lower()
    surface("Flap_" + tag, "flap_" + s, {0: 0.0, 1: -25.0}, "flap_" + tag, sy)
    surface("Aileron_" + tag, "ail_" + s, {-1: 25.0, 0: 0.0, 1: -25.0}, "aileron_" + tag, sy)
    surface("Slat_" + tag, "slat_" + s, {0: 0.0, 1: 18.0}, "slat_" + tag, sy)
    # stabilator: pivots about a spanwise axis at 40 % of the mean chord
    ob = join_group("Stab_" + tag)
    pts = part_vertices(ob)
    xp = pts[:, 0].min() + 0.62 * (pts[:, 0].max() - pts[:, 0].min())
    zp = float((pts[:, 2].min() + pts[:, 2].max()) / 2)
    y0, y1 = (pts[:, 1].min(), pts[:, 1].max())
    piv = L.hinge("Stab_%s_pivot" % tag, (xp, y0, zp), (xp, y1, zp), COL)
    L.set_parent(ob, piv)
    rot_keys(piv, ARGS["stab_" + s], "stab_" + tag, {-1: 20.0, 0: 0.0, 1: -20.0})

# rudder: vertical hinge fitted to its forward edge
ob = join_group("Rudder")
pts = part_vertices(ob)
a, b, z0, z1 = fit_edge(pts, 2, 0, True)
piv = L.hinge("Rudder_hinge", (a + b * z0, 0.0, z0), (a + b * z1, 0.0, z1), COL)
L.set_parent(ob, piv)
rot_keys(piv, ARGS["rudder"], "rudder", {-1: 30.0, 0: 0.0, 1: -30.0})

# canopy: hinged at the rear, front edge swings up
ob = join_group("Canopy")
pts = part_vertices(ob)
xh = float(pts[:, 0].min() + 0.06); zh = float(pts[:, 2].min() + 0.05)
piv = L.hinge("Canopy_hinge", (xh, 0.4, zh), (xh, -0.4, zh), COL)
L.set_parent(ob, piv)
rot_keys(piv, ARGS["canopy"], "canopy", {0: 0.0, 1: 55.0})
print("HINGE Canopy", round(xh, 3), round(zh, 3))


# ============================================================ detailed landing gear
def revolve(name, center, axis, profile, material, parent=None, n=40, smooth=True):
    """Solid of revolution. profile = [(radial, axial), ...] about `axis` through `center`."""
    axis = Vector(axis).normalized()
    rot = axis.to_track_quat("Z", "Y").to_matrix()
    bm = bmesh.new()
    rings = []
    for (r, h) in profile:
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            ring.append(bm.verts.new(Vector(center) + rot @ Vector((math.cos(a) * r, math.sin(a) * r, h))))
        rings.append(ring)
    for ra, rb in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            if profile[0][0] == 0 and ra is rings[0]:
                bm.faces.new((ra[i], rb[j], rb[i]))
            else:
                bm.faces.new((ra[i], ra[j], rb[j], rb[i]))
    return L.finish_mesh(name, bm, material, COL, parent, smooth)


def tire(name, c, R, W, rim_r, parent, n=48):
    hw = W / 2
    prof = [(rim_r, -hw * 0.78), (R * 0.80, -hw * 0.95), (R * 0.93, -hw), (R * 0.985, -hw * 0.70),
            (R, -hw * 0.45), (R, -hw * 0.15), (R * 0.992, -hw * 0.10), (R, -hw * 0.05), (R, hw * 0.05),
            (R * 0.992, hw * 0.10), (R, hw * 0.15), (R, hw * 0.45), (R * 0.985, hw * 0.70),
            (R * 0.93, hw), (R * 0.80, hw * 0.95), (rim_r, hw * 0.78)]
    return revolve(name, c, (0, 1, 0), prof, M["tire"], parent, n)


def wheel(name, c, R, W, parent, arg):
    c = Vector(c)
    hub = L.hinge(name + "_axle", c + Vector((0, -0.1, 0)), c + Vector((0, 0.1, 0)), COL, parent=parent)
    rim_r = R * 0.60
    hw = W / 2
    tire(name, c, R, W, rim_r, hub)
    rim = [(R * 0.40, -hw * 1.02), (rim_r, -hw * 1.00), (rim_r * 1.01, -hw * 0.55), (rim_r * 0.96, -hw * 0.45),
           (rim_r * 0.96, hw * 0.45), (rim_r * 1.01, hw * 0.55), (rim_r, hw * 1.00), (R * 0.40, hw * 1.02),
           (R * 0.30, hw * 0.60), (R * 0.30, -hw * 0.60), (R * 0.40, -hw * 1.02)]
    revolve(name + "_rim", c, (0, 1, 0), rim, M["gear"], hub, 32)
    revolve(name + "_hubcap", c, (0, 1, 0), [(0.0, hw * 1.06), (R * 0.16, hw * 1.04), (R * 0.20, hw * 0.96)], M["chrome"], hub, 20)
    revolve(name + "_hubcap2", c, (0, 1, 0), [(0.0, -hw * 1.06), (R * 0.16, -hw * 1.04), (R * 0.20, -hw * 0.96)], M["chrome"], hub, 20)
    revolve(name + "_brake", c, (0, 1, 0), [(R * 0.52, hw * 0.50), (R * 0.52, hw * 0.62), (R * 0.20, hw * 0.62), (R * 0.20, hw * 0.50), (R * 0.52, hw * 0.50)],
            M["brake"], hub, 28)
    for k in range(8):                             # lug nuts
        a = 2 * math.pi * k / 8
        p = c + Vector((math.cos(a) * R * 0.27, hw * 1.02, math.sin(a) * R * 0.27))
        L.cylinder("%s_lug%d" % (name, k), p, p + Vector((0, hw * 0.10, 0)), R * 0.026, R * 0.026, M["metal"], COL, n=6, parent=hub)
    rot_keys(hub, arg, name + "_roll", {0: 0.0, 1: 360.0})
    return hub


def link(name, p0, p1, r, mat, parent, n=10):
    return L.cylinder(name, p0, p1, r, r, mat, COL, n=n, parent=parent)


def lug(name, c, size, mat, parent):
    return L.box(name, c, size, mat, COL, parent=parent)


def build_nose_gear():
    NX, NR, NW = 4.05, 0.20, 0.16
    wc = Vector((NX, 0, GROUND + NR))
    piv_p = Vector((4.20, 0, -0.20))
    leg = L.hinge("NoseGear_pivot", (piv_p.x, -0.22, piv_p.z), (piv_p.x, 0.22, piv_p.z), COL)
    top = piv_p
    knee = Vector((NX + 0.05, 0, GROUND + NR + 0.50))                # oleo joint
    # upper cylinder (outer), chrome piston, steering collar, scissors, drag brace
    link("NoseGear_outer", top, knee, 0.058, M["gear"], leg, 20)
    link("NoseGear_outer_collar", top + (knee - top) * 0.10, top + (knee - top) * 0.16, 0.068, M["metal"], leg, 20)
    link("NoseGear_trunnion", top + Vector((0, -0.18, 0)), top + Vector((0, 0.18, 0)), 0.04, M["metal"], leg, 14)
    steer_c = knee
    steer = L.hinge("NoseGear_steer", (knee.x, 0, knee.z), (knee.x, 0, knee.z + 0.12), COL, parent=leg)
    link("NoseGear_piston", knee, knee + Vector((-0.04, 0, -0.34)), 0.042, M["chrome"], steer, 16)
    link("NoseGear_collar", knee + Vector((0, 0, -0.01)), knee + Vector((0, 0, 0.08)), 0.07, M["metal"], steer, 18)
    axle_c = wc
    for sd in (-1, 1):                                              # fork legs
        link("NoseGear_fork_%d" % sd, knee + Vector((-0.04, sd * 0.045, -0.30)), axle_c + Vector((0, sd * 0.095, 0)), 0.022, M["gear"], steer, 10)
        lug("NoseGear_forkplate_%d" % sd, axle_c + Vector((0, sd * 0.095, 0.01)), (0.07, 0.016, 0.10), M["metal"], steer)
    link("NoseGear_axle", axle_c + Vector((0, -0.11, 0)), axle_c + Vector((0, 0.11, 0)), 0.018, M["metal"], steer, 10)
    link("NoseGear_link_up", knee + Vector((-0.02, 0.0, -0.05)), knee + Vector((0.12, 0.0, -0.20)), 0.014, M["gear"], steer, 8)   # scissors
    link("NoseGear_link_low", knee + Vector((0.12, 0.0, -0.20)), knee + Vector((-0.04, 0.0, -0.30)), 0.014, M["gear"], steer, 8)
    for sd in (-1, 1):                                              # taxi lights + hoses
        L.box("NoseGear_light_%d" % sd, knee + Vector((0.10, sd * 0.04, 0.12)), (0.06, 0.05, 0.05), M["metal"], COL, parent=leg)
    link("NoseGear_drag_a", Vector((NX + 0.75, 0, -0.27)), knee + Vector((0.10, 0, 0.0)), 0.022, M["gear"], leg, 10)
    link("NoseGear_drag_b", Vector((NX + 0.75, 0, -0.27)), Vector((NX + 0.45, 0, -0.30)), 0.016, M["metal"], leg, 8)
    link("NoseGear_actuator", Vector((NX + 0.65, 0, 0.0)), top + Vector((0.12, 0, -0.18)), 0.026, M["chrome"], leg, 12)
    wheel("NoseWheel", wc, NR, NW, steer, ARGS["wheel_nose"])
    sh = L.cylinder("WHEEL_F", wc + Vector((0, -0.08, 0)), wc + Vector((0, 0.08, 0)), NR, NR, M["shell"], CLS, n=12)
    L.set_parent(sh, steer); L.make_collision_shell(sh)
    rot_keys(steer, ARGS["nose_steer"], "nose_steer", {-1: 45.0, 0: 0.0, 1: -45.0})
    rot_keys(leg, ARGS["nose_gear"], "nose_gear", {0: -110.0, 1: 0.0})
    L.animate_scale(leg, ARGS["nose_gear"], "nose_gear", {0: (0.6, 0.6, 0.6), 1: (1, 1, 1)})   # strut telescopes into the bay


def build_main_gear():
    MX, MR, MW = -0.90, 0.29, 0.21
    for side, tag, arg, rarg, shell in ((1, "L", ARGS["left_gear"], ARGS["wheel_l"], "WHEEL_L"),
                                        (-1, "R", ARGS["right_gear"], ARGS["wheel_r"], "WHEEL_R")):
        top = Vector((MX, side * 0.85, -0.27))
        wc = Vector((MX, side * 1.50, GROUND + MR))
        knee = Vector((MX, side * 1.42, GROUND + MR + 0.46))
        leg = L.hinge("MainGear_%s_pivot" % tag, (MX - 0.22, top.y, top.z), (MX + 0.22, top.y, top.z), COL)
        link("MainGear_%s_trunnion" % tag, top + Vector((-0.18, 0, 0)), top + Vector((0.18, 0, 0)), 0.05, M["metal"], leg, 14)
        link("MainGear_%s_outer" % tag, top, knee, 0.075, M["gear"], leg, 22)
        link("MainGear_%s_collar" % tag, knee + (top - knee).normalized() * 0.03, knee + (top - knee).normalized() * 0.10, 0.088, M["metal"], leg, 22)
        link("MainGear_%s_piston" % tag, knee, wc + Vector((0, side * 0.02, 0.12)), 0.052, M["chrome"], leg, 18)
        link("MainGear_%s_axle" % tag, wc + Vector((0, -0.13, 0)), wc + Vector((0, 0.13, 0)), 0.04, M["metal"], leg, 12)
        lug("MainGear_%s_axlebox" % tag, wc + Vector((0, side * -0.11, 0.06)), (0.12, 0.05, 0.16), M["gear"], leg)
        ctr = knee + Vector((0, side * 0.0, -0.06))
        link("MainGear_%s_scissor_a" % tag, ctr, ctr + Vector((0.18, 0, -0.12)), 0.016, M["gear"], leg, 8)
        link("MainGear_%s_scissor_b" % tag, ctr + Vector((0.18, 0, -0.12)), wc + Vector((0.06, side * 0.02, 0.15)), 0.016, M["gear"], leg, 8)
        link("MainGear_%s_scissor_c" % tag, ctr + Vector((-0.04, 0, 0.02)), ctr + Vector((0.18, 0, -0.12)), 0.014, M["metal"], leg, 8)
        link("MainGear_%s_drag" % tag, Vector((MX + 0.55, side * 0.62, -0.27)), knee + Vector((0.02, 0, 0.04)), 0.032, M["gear"], leg, 12)
        link("MainGear_%s_sidebrace" % tag, Vector((MX - 0.10, side * 0.45, -0.27)), knee + Vector((0, -side * 0.04, 0.06)), 0.026, M["gear"], leg, 10)
        link("MainGear_%s_actuator" % tag, Vector((MX + 0.40, side * 0.35, -0.22)), top + Vector((0.0, side * 0.12, -0.30)), 0.03, M["chrome"], leg, 12)
        link("MainGear_%s_brakeline" % tag, top + Vector((0.05, 0, -0.1)), wc + Vector((0.05, -side * 0.12, 0.12)), 0.008, M["black"], leg, 6)
        wheel("MainWheel_" + tag, wc, MR, MW, leg, rarg)
        sh = L.cylinder(shell, wc + Vector((0, -0.10, 0)), wc + Vector((0, 0.10, 0)), MR, MR, M["shell"], CLS, n=12)
        L.set_parent(sh, leg); L.make_collision_shell(sh)
        rot_keys(leg, arg, "main_gear_" + tag, {0: -112.0 * side, 1: 0.0})
        L.animate_scale(leg, arg, "main_gear_" + tag, {0: (0.42, 0.42, 0.42), 1: (1, 1, 1)})   # leg shortens into the bay


def multi_rot(piv, arg, label, keys):
    L.animate_rot(piv, arg, label, "Y", keys)


def rig_native_gear():
    """Animate the model's own doors / struts / wheels (hinge axes fitted to the stowed geometry)."""
    def bbox(o):
        p = part_vertices(o)
        return p.min(0), p.max(0)

    def open_close(piv, arg, label, ang):             # door: closed at arg 0, open by arg 0.12, stays open
        multi_rot(piv, arg, label, {0: 0.0, 0.12: ang, 1: ang})

    def swing(piv, arg, label, ang):                  # leg: waits for the doors, then swings to 'down'
        multi_rot(piv, arg, label, {0: 0.0, 0.16: 0.0, 1: ang})

    # ---------------- nose gear: strut lies fore-aft when stowed; +Y rotation drops the wheel
    PIV = Vector((4.02, 0.0, -0.32))
    leg = L.hinge("NoseGear_pivot", (PIV.x, -0.2, PIV.z), (PIV.x, 0.2, PIV.z), COL)
    L.set_parent(join_group("NoseStrut"), leg)
    wo = join_group("NoseWheel")
    wc = Vector((5.065, 0.0, -0.17)); lo = hi = None
    steer = L.hinge("NoseGear_steer", (wc.x - 0.3, 0, wc.z), (wc.x + 0.3, 0, wc.z), COL, parent=leg)   # axis = strut axis
    hub = L.hinge("NoseWheel_axle", (wc.x, wc.y - 0.1, wc.z), (wc.x, wc.y + 0.1, wc.z), COL, parent=steer)
    L.set_parent(wo, hub)
    multi_rot(hub, ARGS["wheel_nose"], "NoseWheel_roll", {0: 0.0, 1: 360.0})
    multi_rot(steer, ARGS["nose_steer"], "nose_steer", {-1: -45.0, 0: 0.0, 1: 45.0})
    swing(leg, ARGS["nose_gear"], "nose_gear", 92.0)
    R = 0.185
    sh = L.cylinder("WHEEL_F", wc + Vector((0, -0.08, 0)), wc + Vector((0, 0.08, 0)), R, R, M["shell"], CLS, n=12)
    L.set_parent(sh, hub); L.make_collision_shell(sh)
    print("NOSE wheel c", [round(v, 3) for v in wc], "R", round(R, 3))
    for tag, sgn in (("L", 1), ("R", -1)):
        if "NoseDoor_" + tag in PIECES:
            ob = join_group("NoseDoor_" + tag)
            lo, hi = bbox(ob)
            ye = sgn * 0.115
            dp = L.hinge("NoseDoor_%s_hinge" % tag, (lo[0], ye, lo[2]), (hi[0], ye, lo[2]), COL)
            L.set_parent(ob, dp)
            open_close(dp, ARGS["nose_gear"], "nose_door_" + tag, 80.0 * sgn)

    # ---------------- main gears: leg lies along Y when stowed; rotation about X drops it outboard
    for sgn, tag in SIDES:
        arg = ARGS["left_gear"] if sgn > 0 else ARGS["right_gear"]
        rarg = ARGS["wheel_l"] if sgn > 0 else ARGS["wheel_r"]
        yp = sgn * 1.66
        leg = L.hinge("MainGear_%s_pivot" % tag, (-1.6, yp, -0.24), (-0.9, yp, -0.24), COL)
        L.set_parent(join_group("MainStrut_" + tag), leg)
        wo = join_group("MainWheel_" + tag)
        wc = Vector((-1.145, sgn * 0.615, -0.31))
        hub = L.hinge("MainWheel_%s_axle" % tag, (wc.x, wc.y, wc.z - 0.1), (wc.x, wc.y, wc.z + 0.1), COL, parent=leg)
        L.set_parent(wo, hub)
        multi_rot(hub, rarg, "MainWheel_%s_roll" % tag, {0: 0.0, 1: 360.0 * sgn})
        swing(leg, arg, "main_gear_" + tag, 90.0 * sgn)
        R = 0.275
        sh = L.cylinder("WHEEL_" + tag, wc + Vector((0, 0, -0.10)), wc + Vector((0, 0, 0.10)), R, R, M["shell"], CLS, n=12)
        L.set_parent(sh, hub); L.make_collision_shell(sh)
        print("MAIN", tag, "wheel c", [round(v, 3) for v in wc], "R", round(R, 3))
        if "MainDoor_" + tag in PIECES:
            ob = join_group("MainDoor_" + tag)
            lo, hi = bbox(ob)
            dp = L.hinge("MainDoor_%s_hinge" % tag, (lo[0], sgn * 0.22, lo[2]), (hi[0], sgn * 0.22, lo[2]), COL)
            L.set_parent(ob, dp)
            open_close(dp, arg, "main_door_" + tag, -80.0 * sgn)
        if "StrutDoor_" + tag in PIECES:
            ob = join_group("StrutDoor_" + tag)
            lo, hi = bbox(ob)
            dp = L.hinge("StrutDoor_%s_hinge" % tag, (lo[0], sgn * 1.91, hi[2]), (hi[0], sgn * 1.91, hi[2]), COL)
            L.set_parent(ob, dp)
            open_close(dp, arg, "strut_door_" + tag, 88.0 * sgn)


rig_native_gear()


# ============================================================ speedbrakes (native model has none: panels sit just under the belly skin)
def belly_z(x0, x1, y0, y1):
    ob = OB["008"]
    pts = part_vertices(ob)
    m = (pts[:, 0] > x0) & (pts[:, 0] < x1) & (np.abs(pts[:, 1]) > y0) & (np.abs(pts[:, 1]) < y1) & (pts[:, 2] < -0.25)
    return float(np.percentile(pts[m][:, 2], 5)) if m.any() else -0.45


SB_X0, SB_X1 = 0.55, 1.15              # hinge at the front (x1), trailing edge aft (x0)
for side, tag in ((1, "L"), (-1, "R")):
    y0, y1 = (0.07, 0.34)
    zb = belly_z(SB_X0, SB_X1, y0, y1) + 0.012       # plate sits just inside the skin when closed
    ya, yb = (y0, y1) if side > 0 else (-y1, -y0)
    piv = L.hinge("SpeedBrake_%s_hinge" % tag, (SB_X1, ya, zb), (SB_X1, yb, zb), COL)      # axis +Y, TE swings down
    ym = (ya + yb) / 2
    body = L.box("SpeedBrake_" + tag, ((SB_X0 + SB_X1) / 2, ym, zb - 0.006), (SB_X1 - SB_X0, y1 - y0, 0.012), M["gear"], COL)
    rim = L.box("SpeedBrake_%s_rim" % tag, ((SB_X0 + SB_X1) / 2, ym, zb - 0.014), (SB_X1 - SB_X0 - 0.03, y1 - y0 - 0.03, 0.008), M["metal"], COL)
    for k in range(5):                                   # louvre ribs
        L.box("SpeedBrake_%s_rib%d" % (tag, k), (SB_X0 + 0.07 + k * 0.11, ym, zb - 0.021), (0.02, y1 - y0 - 0.05, 0.012), M["black"], COL, parent=None)
    parts = [body, rim] + [o for o in COL.objects if o.name.startswith("SpeedBrake_%s_rib" % tag)]
    for o in parts:
        L.set_parent(o, piv)
    for sd in (ya + 0.02 * side, yb - 0.02 * side):      # hinge lugs
        h = L.box("SpeedBrake_%s_lug" % tag, (SB_X1 - 0.02, sd, zb + 0.01), (0.05, 0.016, 0.03), M["metal"], COL)
        L.set_parent(h, piv)
    rot_keys(piv, ARGS["speedbrake"], "speedbrake_" + tag, {0: 0.0, 1: -60.0})
    act = L.cylinder("SpeedBrake_%s_actuator" % tag, (SB_X0 + 0.25, ym, zb + 0.10), (SB_X0 + 0.20, ym, zb - 0.02), 0.012, 0.012, M["chrome"], COL, n=8)
    L.set_parent(act, piv)


# ============================================================ afterburner flame (arg 28) + shells/connectors
fl = L.empty("AB_flame_root", (-6.92, 0, 0.12), COL)
L.loft("AB_flame", [(-6.92, 0, 0.12, 0.30, 0.30, 0.30, 2.0), (-8.1, 0, 0.12, 0.16, 0.16, 0.16, 2.0),
                    (-9.1, 0, 0.12, 0.01, 0.01, 0.01, 2.0)], M["flame"], COL, n=20, parent=fl)
L.animate_scale(fl, ARGS["afterburner"], "afterburner", {0: (0.001, 0.001, 0.001), 1: (1, 1, 1)})


def shell(name, x0, x1, y0, y1, z0, z1):
    L.make_collision_shell(L.box(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x0 - x1, y1 - y0, z1 - z0), M["shell"], CLS))


WZ, TE = -0.22, -2.55
shell("NOSE_CENTER", 7.25, 4.4, -0.45, 0.45, -0.55, 0.35)
shell("COCKPIT", 4.4, 0.99, -0.62, 0.62, -0.52, 1.05)
shell("FUSELAGE_LEFT_SIDE", 0.99, -3.0, 0.0, 0.95, -0.52, 0.88)
shell("FUSELAGE_RIGHT_SIDE", 0.99, -3.0, -0.95, 0.0, -0.52, 0.88)
shell("ENGINE_L", -3.0, -6.92, -0.80, 0.80, -0.45, 0.72)
shell("TAIL", -2.5, -5.85, -0.12, 0.12, 0.86, 2.70)
shell("WING_L_IN", 1.5, TE, 0.93, 2.3, WZ - 0.1, WZ + 0.1)
shell("WING_L_OUT", -0.6, TE, 2.3, 4.10, WZ - 0.1, WZ + 0.1)
shell("WING_R_IN", 1.5, TE, -2.3, -0.93, WZ - 0.1, WZ + 0.1)
shell("WING_R_OUT", -0.6, TE, -4.10, -2.3, WZ - 0.1, WZ + 0.1)
shell("STABILIZER_L_IN", -4.3, -5.9, 0.70, 2.3, -0.38, -0.22)
shell("STABILIZER_R_IN", -4.3, -5.9, -2.3, -0.70, -0.38, -0.22)
L.make_connector("Pilot", (2.20, 0.0, 0.40), COL)
L.make_connector("Engine_1", (-6.92, 0.0, 0.12), COL, rot=(0, 0, math.pi))

# ============================================================ low-detail cockpit, part 2: drop tiny interior islands
# f_20a_cockpit_0.001 is the cockpit tub and Canopy carries the frame; both are full of loose switch / knob / button
# islands. Removing islands under N vertices keeps the tub, panels and frame shapes and drops ~85 % of the vertices.
def cull_small_islands(ob, min_verts):
    me = ob.data
    n = len(me.vertices)
    ed = np.empty(len(me.edges) * 2, dtype=np.int64); me.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    par = list(range(n))
    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]; x = par[x]
        return x
    for a, b in ed.tolist():
        ra, rb = find(a), find(b)
        if ra != rb: par[ra] = rb
    root = [find(i) for i in range(n)]
    size = {}
    for r in root: size[r] = size.get(r, 0) + 1
    kill = {i for i, r in enumerate(root) if size[r] < min_verts}
    bm = bmesh.new(); bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in kill], context="VERTS")
    bm.to_mesh(me); bm.free()
    print("COCKPIT LOW DETAIL", ob.name, n, "->", len(me.vertices), "verts (islands <", min_verts, "removed)")

for _name, _min in (("f_20a_cockpit_0.001", 300), ("Canopy", 100)):
    _ob = bpy.data.objects.get(_name)
    if _ob is not None and _ob.type == "MESH":
        cull_small_islands(_ob, _min)

# ============================================================ clean-up of stray geometry in the source
for ob in list(bpy.data.objects):
    if ob.type == "MESH" and ob.name.startswith("f_20a_cockpit_"):
        bm = bmesh.new(); bm.from_mesh(ob.data)
        kill = [v for v in bm.verts if v.co.z < -2.0]
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="VERTS"); bm.to_mesh(ob.data)
            print("REMOVED stray verts", ob.name, len(kill))
        bm.free()
for ng in list(bpy.data.node_groups):
    import re
    mo = re.match(r"^(EDM_\w+?)\.\d+$", ng.name)
    if mo and mo.group(1) in bpy.data.node_groups:
        ng.user_remap(bpy.data.node_groups[mo.group(1)]); bpy.data.node_groups.remove(ng)
for m in list(bpy.data.materials):
    if m.users == 0:
        bpy.data.materials.remove(m)

scene.frame_set(100)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "F-20ANativeModel_edm.blend"))
if os.environ.get("F20_NOEXPORT") != "1":
    try:
        bpy.ops.edm.export(filepath=OUT)
    except RuntimeError as e:
        print("EDM post-export note:", str(e).splitlines()[-1])
    print("EDM_EXPORT", OUT, os.path.getsize(OUT) if os.path.exists(OUT) else "MISSING")
