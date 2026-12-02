import re
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy, bmesh, addon_utils
from mathutils import Vector, Matrix
import f20lib as L

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "Cockpit", "Shape", "Cockpit_F20A.edm"))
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

# ============================================================ native cockpit
EYE = Vector((2.62, 0.0, 0.86))                      # pilot eye (CockpitLocalPoint) becomes the model origin
KEEP = ("002", "006", "007", "010", "012", "013", "014", "015", "016", "018", "019", "020", "021", "022", "023", "024",
        "025", "026", "027", "028", "030", "031", "032", "033")
for ob in list(bpy.data.objects):
    if ob.type != "MESH":
        continue
    ob.data.transform(ob.matrix_world); ob.matrix_world = Matrix.Identity(4)
    suffix = ob.name.rsplit(".", 1)[-1]
    if ob.name == "f_20a_cockpit_0.001":
        me = ob.data
        co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
        ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
        lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
        lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
        c = np.stack([np.add.reduceat(co[lv, i], ls) / lt for i in range(3)], 1)
        keep = (c[:, 0] > 1.65) & (c[:, 0] < 3.80) & (np.abs(c[:, 1]) < 0.66) & (c[:, 2] > -0.25) & (c[:, 2] < 1.12)
        e = np.empty(len(me.edges) * 2, dtype=np.int64); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
        _, vlab = np.unique(components(len(co), e), return_inverse=True)
        k = vlab.max() + 1
        mn = np.full((k, 3), 1e9); mx = np.full((k, 3), -1e9)
        np.minimum.at(mn, vlab, co); np.maximum.at(mx, vlab, co)
        hood = ((mx[:, 0] - mn[:, 0]) > 1.2) & (mx[:, 2] > 0.8)          # exterior canopy frame / shell
        keep &= ~hood[vlab[lv[ls]]]
        print("hood parts removed", int(hood.sum()))
        bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.nonzero(~keep)[0]], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(me); bm.free()
        print("COCKPIT BODY faces", len(me.polygons))
    elif suffix not in KEEP:
        bpy.data.objects.remove(ob); continue
    for cc in list(ob.users_collection):
        cc.objects.unlink(ob)
    COL.objects.link(ob)
    ob.data.transform(Matrix.Translation(-EYE))
for c in list(bpy.data.collections):
    if c.name == "Collection":
        scene.collection.children.unlink(c); bpy.data.collections.remove(c)

# indicator planes for the Lua-drawn HUD / MFD / panel pages (CENTER, DOWN edge, RIGHT edge; pilot's right = -Y)
def plane(tag, centre, half_w, up=Vector((0, 0, 1)), right=Vector((0, -1, 0))):
    c = Vector(centre) - EYE
    L.make_connector("PNT_%s_CENTER" % tag, c, COL)
    L.make_connector("PNT_%s_DOWN" % tag, c - up * half_w, COL)
    L.make_connector("PNT_%s_RIGHT" % tag, c + right * half_w, COL)

plane("HUD", (3.30, 0.0, 0.775), 0.05)
plane("MFD_L", (3.43, 0.157, 0.575), 0.068)
plane("MFD_R", (3.43, -0.157, 0.575), 0.068)
plane("PNL", (3.45, 0.0, 0.48), 0.40)

for ng in list(bpy.data.node_groups):
    mo = re.match(r"^(EDM_\w+?)\.\d+$", ng.name)
    if mo and mo.group(1) in bpy.data.node_groups:
        ng.user_remap(bpy.data.node_groups[mo.group(1)]); bpy.data.node_groups.remove(ng)
for m in list(bpy.data.materials):
    if m.users == 0:
        bpy.data.materials.remove(m)
scene.frame_set(100)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "F-20ANativeCockpit_edm.blend"))
try:
    bpy.ops.edm.export(filepath=OUT)
except RuntimeError as e:
    print("EDM post-export note:", str(e).splitlines()[-1])
print("EDM_EXPORT", OUT, os.path.getsize(OUT) if os.path.exists(OUT) else "MISSING")
