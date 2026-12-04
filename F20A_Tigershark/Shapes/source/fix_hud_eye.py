"""Make the HUD usable in DCS.  Run after wire_ddi_buttons.py and before export_main_cockpit.py:

    blender --background F-20ANativeCockpit.blend --python fix_hud_eye.py          (saves the same file)

1. DCS draws collimated HUD symbology relative to the straight-ahead line from the eye (origin, +X), not relative to the
   PNT_HUD_CENTER connector. In the hand-separated cockpit the combiner glass centre is ~19 cm BELOW the origin, so
   boresight symbols floated ~7 degrees above the glass. The whole cockpit is therefore moved up so the glass centre is at
   eye height, i.e. the pilot's eye is lower relative to the cockpit. Views.lua CockpitLocalPoint is lowered by the same
   amount (Y = up in the aircraft frame) so the cockpit stays where it was relative to the airframe.
2. The combiner glass mesh (f_20a_cockpit_0.014, an opaque dark placeholder) gets the clear EDM glass material.
3. PNT_HUD_CENTER / _DOWN / _RIGHT are placed on the glass: centre, half the glass height below, half the glass width to
   the pilot's right (-Y).
Prints EYE_SHIFT (metres) - the value to subtract from CockpitLocalPoint[2] in Views.lua.
"""
import bpy
import numpy as np
from mathutils import Matrix

sc = bpy.context.scene
if sc.get("f20_eye_shift") is not None:
    print("EYE_SHIFT already applied:", sc["f20_eye_shift"])
    raise SystemExit

# ---------------------------------------------------------------- 1. the HUD combiner glass
# f_20a_cockpit_0.014 is the combiner (16 vertices, material dynamic_mfd_trans, which exports as an opaque dark placeholder)
# and sits in front of the UFC keypad. (The 1765-vertex plate of us_hud_f20 below it is the keypad face, NOT the glass.)
hud = bpy.data.objects["f_20a_cockpit_0.014"]
me = hud.data
M = np.array(hud.matrix_world)
n = len(me.vertices)
co = np.empty(n * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
gmin, gmax = co.min(0), co.max(0)
gc = (gmin + gmax) / 2
print("HUD combiner verts", n, "centre", gc.round(4), "size", (gmax - gmin).round(4))

glass = bpy.data.materials["empty_glass.001"]                # clear EDM glass material (neutral colour filter, see Textures/empty_glass.dds)
me.materials.clear()
me.materials.append(glass)
for poly in me.polygons:
    poly.material_index = 0

# ---------------------------------------------------------------- 2. lower the eye = raise the whole cockpit
HUD_UP = 0.02                                          # symbology sits this much higher on the glass (boresight above glass centre)
SHIFT = round(float(-gc[2]) - HUD_UP, 4)
T = Matrix.Translation((0.0, 0.0, SHIFT))
for ob in bpy.data.objects:
    if ob.parent is not None:
        continue                                         # children follow their parent
    ad = ob.animation_data
    has_anim = bool(ad and ad.action)
    if (ob.type == "MESH" and not has_anim and ob.data.users == 1 and ob.matrix_world.to_3x3().is_orthogonal
            and ob.matrix_world.is_identity):
        ob.data.transform(T)                             # static, untransformed mesh: bake the shift (no extra EDM nodes)
    else:
        ob.location.z += SHIFT
        if has_anim:                                     # location-Z keyframes (none expected) move with it
            act = ad.action
            fcs = act.fcurves if hasattr(act, "fcurves") else [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]
            for f in fcs:
                if f.data_path == "location" and f.array_index == 2:
                    for kp in f.keyframe_points:
                        kp.co.y += SHIFT; kp.handle_left.y += SHIFT; kp.handle_right.y += SHIFT
bpy.context.view_layer.update()

# ---------------------------------------------------------------- 3. HUD connectors on the glass
cx = float(gmin[0]) - 0.007                              # just on the pilot side of the plate
cy, cz = float(gc[1]), float(gc[2]) + SHIFT              # cz ~ 0: on the line of sight
half_y, half_z = float(gmax[1] - gmin[1]) / 2, float(gmax[2] - gmin[2]) / 2
ob = bpy.data.objects
ob["PNT_HUD_CENTER"].location = (cx, cy, cz)
ob["PNT_HUD_DOWN"].location = (cx, cy, cz - half_z)
ob["PNT_HUD_RIGHT"].location = (cx, cy - half_y, cz)
print("PNT_HUD centre (%.4f, %.4f, %.4f) half y %.4f z %.4f  (%.0f / %.0f mrad from the eye)" % (cx, cy, cz, half_y, half_z, half_y / cx * 1000, half_z / cx * 1000))

sc["f20_eye_shift"] = SHIFT
sc.frame_set(100)
bpy.ops.wm.save_mainfile()
print("EYE_SHIFT", SHIFT)
