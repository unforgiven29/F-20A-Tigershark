import bpy
bpy.ops.wm.open_mainfile(filepath="in.blend")
sc = bpy.context.scene; O = bpy.data.objects
body = O["f_20a_cockpit_0.001"]; base = body.data.materials[0]
def rest(o):
    for f in (100, 200):
        sc.frame_set(f); p = o; ok = True
        while p:
            if p.animation_data and p.animation_data.action and max(abs(a) for a in p.rotation_euler) > 1e-4: ok = False
            p = p.parent
        if ok: return o.matrix_world.copy()
    sc.frame_set(100); return o.matrix_world.copy()
sw = [o for o in O if o.name.startswith("PTR_SW_")]
mats = {o.name: rest(o) for o in sw}
for o in sw:
    o.animation_data_clear(); o.parent = None; o.matrix_world = mats[o.name]
    o.data = o.data.copy(); o.data.transform(o.matrix_world); o.matrix_world.identity()
    for i, m in enumerate(o.data.materials):
        if m and m.name.startswith("cockpit_lamp_"): o.data.materials[i] = base
for nm in ("Throttle", "Stick"):                       # back to the modelled pose, no rig
    o = O[nm]; M = rest(o); o.parent = None; o.matrix_world = M
    o.data.transform(o.matrix_world); o.matrix_world.identity()
for o in list(O):
    if o.name.startswith(("SWP_", "Stick_", "Throttle_")) and o.type == "EMPTY": O.remove(o)
with bpy.context.temp_override(active_object=body, selected_editable_objects=sw + [body], selected_objects=sw + [body]):
    bpy.ops.object.join()
for m in list(bpy.data.materials):
    if m.name.startswith("cockpit_lamp_"): bpy.data.materials.remove(m)
for a in list(bpy.data.actions):
    if a.users == 0: bpy.data.actions.remove(a)
sc.frame_set(100)
print("CLEAN body faces", len(body.data.polygons), "PTR left", sum(o.name.startswith(("PTR_SW", "SWP_")) for o in O))
bpy.ops.wm.save_as_mainfile(filepath="clean.blend", compress=True)
