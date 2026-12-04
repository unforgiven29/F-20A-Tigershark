"""Export the main cockpit model to Cockpit/Shape/Cockpit_F20A.edm with ED's EDM exporter (io_scene_edm).

    blender --background F-20ANativeCockpit.blend --python export_main_cockpit.py

F-20ANativeCockpit.blend is the user's hand-separated cockpit (upload "test.blend", kept unchanged as
F-20ANativeCockpit_test.blend) after wire_ddi_buttons.py: origin = pilot eye, +X forward, +Y left, +Z up; EDM materials
and the PNT_HUD / PNT_MFD_L|R / PNT_PNL / PNT_RWR connectors are in the file; the 40 DDI caps PNT_DDI_<L|R>_PBnn carry
the push animations (args 1500..1539). ED's exporter ships with DCS World's Blender tools, so this has to run where it
is installed (it is not available in the cloud container the file was prepared in).
"""
import os, sys
import bpy, addon_utils

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "Cockpit", "Shape", "Cockpit_F20A.edm"))

_, ok = addon_utils.check("io_scene_edm")
if not ok:
    addon_utils.enable("io_scene_edm", default_set=True)
try:
    bpy.ops.edm.export.get_rna_type()
except (AttributeError, KeyError):
    sys.exit("io_scene_edm (ED's EDM exporter) is not installed in this Blender - install it from your DCS World Blender tools.")

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if args:                                           # python mode: ... export_main_cockpit.py -- F-20ANativeCockpit.blend
    bpy.ops.wm.open_mainfile(filepath=args[0])
bpy.context.scene.frame_set(100)
btn = [o for o in bpy.data.objects if o.name.startswith("BTN_DDI_")]
conn = [o for o in bpy.data.objects if o.name.startswith("PNT_DDI_") and o.type == "EMPTY"]
assert len(btn) == 40 and len(conn) >= 40 and all(o.animation_data and o.animation_data.action for o in btn), \
    "DDI buttons are not wired - run wire_ddi_buttons.py first"
try:
    bpy.ops.edm.import_matrials()                  # "Update EDM materials": merges duplicated EDM_*_material.00x node groups
except Exception as e:
    print("Update EDM materials note:", e)
try:
    bpy.ops.edm.export(filepath=OUT)
except RuntimeError as e:                          # the add-on tries to open ModelViewer afterwards; that fails headless
    print("EDM post-export note:", str(e).splitlines()[-1])
print("EDM_EXPORT", OUT, os.path.getsize(OUT) if os.path.exists(OUT) else "MISSING")
