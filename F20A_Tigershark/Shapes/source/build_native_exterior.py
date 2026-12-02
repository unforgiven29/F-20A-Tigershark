# Converts F-20ANativeModel.blend (Principled materials, one flat collection) into a
# DCS-exportable scene and writes Shapes/F20A.edm.
#   - every Principled material is rebuilt on ED's EDM_Default_Material / EDM_Glass_Material
#     node groups (base colour <- *_c / *_a texture, normal <- *_n texture)
#   - the mod's collision shells (damage cells + WHEEL_F/L/R gear contacts) and the
#     Engine_1 / Pilot connectors are appended from F20A.blend so Config/Lua keep working
# Run: blender --background --python build_native_exterior.py
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, addon_utils

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "F20A.edm"))
SRC = os.path.join(HERE, "F-20ANativeModel.blend")
OLD = os.path.join(HERE, "F20A.blend")
KEEP_CONNECTORS = ("Engine_1", "Pilot")
GEAR_PREFIXES = ("MainGear_", "NoseGear_", "MainWheel_", "NoseWheel")   # animated gear from the previous model

# world matrices of the kept objects (their gear-pivot parents are not carried over)
import json, subprocess
_pre = os.path.join(os.environ.get("TEMP", HERE), "keep_mw.json")
_code = ("import bpy,json;bpy.context.scene.frame_set(200);K=%r;o={n:[list(r) for r in bpy.data.objects[n].matrix_world] for n in bpy.data.objects.keys() "
         "if n in K or n.replace('_','').isupper()};json.dump(o,open(%r,'w'))") % (list(KEEP_CONNECTORS), _pre)
subprocess.run([bpy.app.binary_path, "-b", OLD, "--python-expr", _code], check=True, capture_output=True)
KEEP_MW = json.load(open(_pre))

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

# ---- materials -------------------------------------------------------------------------
def tex_images(mat):
    base = norm = None
    for n in mat.node_tree.nodes:
        if n.bl_idname == "ShaderNodeTexImage" and n.image:
            nm = n.image.name.lower()
            if nm.rsplit(".", 1)[0].endswith("_n"):
                norm = n.image
            elif base is None:
                base = n.image
    return base, norm


def convert(mat):
    base, norm = tex_images(mat)
    low = mat.name.lower()
    is_glass = any(k in low for k in ("glass", "mirror", "chrome"))
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if is_glass:
        g = nt.nodes.new("EdmGlassShaderNodeType")
        g.node_tree = bpy.data.node_groups["EDM_Glass_Material"]
        if base is None:
            base = bpy.data.images.new(mat.name + "_flat", 8, 8)
            base.generated_color = (0.55, 0.62, 0.68, 0.25)
        if base:
            t = nt.nodes.new("ShaderNodeTexImage"); t.image = base
            for s in g.inputs:
                if s.name.startswith("Glass Color") or s.name.startswith("Diffuse Color"):
                    nt.links.new(t.outputs["Color"], s)
        nt.links.new(g.outputs[0], out.inputs["Surface"])
        return
    e = nt.nodes.new("EdmDefaultShaderNodeType")
    e.node_tree = bpy.data.node_groups["EDM_Default_Material"]
    if base is None:
        base = bpy.data.images.new(mat.name + "_flat", 8, 8)
        base.generated_color = (0.5, 0.5, 0.5, 1)
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = base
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

# ---- collections: native meshes -> "F20A" ---------------------------------------------
ext = bpy.data.collections.new("F20A")
scene.collection.children.link(ext)
for ob in list(bpy.data.objects):
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    ext.objects.link(ob)
for c in list(bpy.data.collections):
    if c.name == "Collection":
        scene.collection.children.unlink(c)
        bpy.data.collections.remove(c)

# ---- keep collision shells + connectors from the previous model ------------------------
with bpy.data.libraries.load(OLD, link=False) as (src, dst):
    dst.objects = [n for n in src.objects if n in KEEP_CONNECTORS or
                   n.startswith(GEAR_PREFIXES) or n.replace("_", "").isupper()]
    dst.collections = [n for n in src.collections if n == "Collision"]
coll = bpy.data.collections.get("Collision") or bpy.data.collections.new("Collision")
if coll.name not in [c.name for c in scene.collection.children]:
    scene.collection.children.link(coll)
for ob in dst.objects:
    if ob is None:
        continue
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    is_shell = ob.type == "MESH" and ob.name.replace("_", "").isupper() and ob.name not in KEEP_CONNECTORS
    (coll if is_shell else ext).objects.link(ob)
loaded = {o.name for o in dst.objects if o}
for ob in dst.objects:
    if ob and ob.parent and ob.parent.name not in loaded:
        ob.parent = None
scene.frame_set(100)

# ---- native-model clean-up: stray sheets ~4 m below the airframe --------------------------
import bmesh
from mathutils import Vector
for ob in list(bpy.data.objects):
    if ob.type == "MESH" and ob.name.startswith("f_20a_cockpit_"):
        bm = bmesh.new(); bm.from_mesh(ob.data)
        mw = ob.matrix_world
        kill = [v for v in bm.verts if (mw @ v.co).z < -2.0]
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="VERTS")
            bm.to_mesh(ob.data)
            print("REMOVED stray verts", ob.name, len(kill))
        bm.free()

import re
for ng in list(bpy.data.node_groups):          # drop duplicate EDM node groups pulled in by the append
    mo = re.match(r"^(EDM_\w+?)\.\d+$", ng.name)
    if mo and mo.group(1) in bpy.data.node_groups:
        ng.user_remap(bpy.data.node_groups[mo.group(1)])
        bpy.data.node_groups.remove(ng)
for m in list(bpy.data.materials):             # materials the collision append may have dragged in
    if m.users == 0:
        bpy.data.materials.remove(m)
print("NODEGROUPS", [n.name for n in bpy.data.node_groups])
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "F-20ANativeModel_edm.blend"))
try:
    bpy.ops.edm.export(filepath=OUT)
except RuntimeError as e:
    print("EDM post-export note:", str(e).splitlines()[-1])
print("EDM_EXPORT", OUT, os.path.getsize(OUT) if os.path.exists(OUT) else "MISSING")
