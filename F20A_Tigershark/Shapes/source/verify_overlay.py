# Renders orthographic views at the exact scale of the 3-view drawing so the drawing
# can be overlaid on them (see overlay step in the README). Run:
#   blender --background F20A.blend --python verify_overlay.py -- <outdir>
import bpy, os, sys, math
s = bpy.context.scene
out = sys.argv[sys.argv.index('--') + 1]
s.frame_set(100)
for o in bpy.data.objects:
    if o.EDMProps.SPECIAL_TYPE == 'COLLISION_SHELL' or o.name.startswith('AB_flame'):
        o.hide_render = True
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); s.collection.objects.link(cam); s.camera = cam
cam.data.type = 'ORTHO'
for e in (0.7, -0.6, 2.2):
    l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); l.data.energy = 2.5
    l.rotation_euler = (e, 0.3, 0.8); s.collection.objects.link(l)
w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
s.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else 'BLENDER_EEVEE_NEXT'
# side view: drawing region X 225..1225, Y 520..830 at 0.01449 m/px, nose on the left (camera on +Y)
s.render.resolution_x, s.render.resolution_y = 1000, 310
cam.data.ortho_scale = 1000 * 0.01449
cam.location = (0.222, 30, 0.625 - 0.0); cam.rotation_euler = (math.radians(90), 0, math.radians(180))
s.render.filepath = os.path.join(out, "ov_side_render.png"); bpy.ops.render.render(write_still=True)
# plan view: drawing region X 0..1000, Y 60..680 at 0.01465 m/px, nose on the right (camera above)
s.render.resolution_x, s.render.resolution_y = 1000, 620
cam.data.ortho_scale = 1000 * 0.01465
cam.location = (0.291, -(372 - 370) * 0.01465, 30); cam.rotation_euler = (0, 0, 0)
s.render.filepath = os.path.join(out, "ov_top_render.png"); bpy.ops.render.render(write_still=True)
