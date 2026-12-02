# Fix-up for an already built F-20ANativeCockpit_edm.blend (no source model needed):
#  - every switch takes all small islands of the cockpit body inside its footprint (lever + collar + nut + guard + cap)
#  - flat/tiny parts that were picked as switches (panel lettering AG, TDC, ...) go back into the static body
#  - loose islands on the throttle grip join the Throttle mesh; switches on the grip ride on Throttle_pivot
# usage: blender --background --python fix_switch_assemblies.py -- IN.blend OUT.blend
import sys, os, json
import numpy as np
import bpy, bmesh
from mathutils import Matrix, kdtree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
IN, OUT = argv[0], argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.open_mainfile(filepath=IN)
scene = bpy.context.scene


# rest pose = the frame where an object's pivots are unrotated (frame 100 = arg 0, frame 200 = arg 1;
# the throttle and gear handle are modelled at their arg-1 pose)
def rest_frame(o):
    for f in (100, 200):
        scene.frame_set(f); p = o; ok = True
        while p is not None:
            if p.animation_data and p.animation_data.action and max(abs(a) for a in p.rotation_euler) > 1e-4:
                ok = False
            p = p.parent
        if ok:
            return f
    return 100


def rest_matrix(o):
    scene.frame_set(rest_frame(o)); return o.matrix_world.copy()


scene.frame_set(100)
O = bpy.data.objects
body = O["f_20a_cockpit_0.001"]; bm_ = body.data
assert body.matrix_world == Matrix.Identity(4)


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


def arrays(me):
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    ls = np.empty(len(me.polygons), np.int64); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(len(me.polygons), np.int64); me.polygons.foreach_get("loop_total", lt)
    lv = np.empty(len(me.loops), np.int64); me.loops.foreach_get("vertex_index", lv)
    return co, ls, lt, lv


co, ls, lt, lv = arrays(bm_)
e = np.empty(len(bm_.edges) * 2, np.int64); bm_.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
_, vlab = np.unique(components(len(co), e), return_inverse=True)
k = vlab.max() + 1
mn = np.full((k, 3), 1e9); mx = np.full((k, 3), -1e9)
np.minimum.at(mn, vlab, co); np.maximum.at(mx, vlab, co)
ex = mx - mn; ctr = (mn + mx) / 2; exs = np.sort(ex, 1)[:, ::-1]
fp = vlab[lv[ls]]
fcnt = np.bincount(fp, minlength=k)
vorder = np.argsort(vlab, kind="stable"); vb = np.searchsorted(vlab[vorder], np.arange(k + 1))
forder = np.argsort(fp, kind="stable"); fb = np.searchsorted(fp[forder], np.arange(k + 1))
print("body islands", k)

# panel normals from big static faces
nrm = np.empty(len(bm_.polygons) * 3); bm_.polygons.foreach_get("normal", nrm); nrm = nrm.reshape(-1, 3)
fc = np.stack([np.add.reduceat(co[lv, i], ls) / lt for i in range(3)], 1)
bi = np.nonzero((exs[:, 0] > 0.10)[fp] & (ex[:, 2] < 1.0)[fp])[0][::2]
kd = kdtree.KDTree(len(bi))
for n_, f in enumerate(bi):
    kd.insert(tuple(fc[f]), n_)
kd.balance()

J = json.load(open(os.path.join(HERE, "switch_list.json")))
byname = {s["name"]: s for s in J}
thr = O["Throttle"]; thr_piv = O["Throttle_pivot"]
TM = rest_matrix(thr)
tv = np.array([TM @ v.co for v in thr.data.vertices])
tb0 = tv.min(0) - 0.008; tb1 = tv.max(0) + 0.008
tb0[2] = max(tb0[2], 0.165 - 0.86)                      # never the quadrant plate (eye-relative z)
from mathutils.bvhtree import BVHTree
bvh = BVHTree.FromPolygons([tuple(v) for v in tv], [tuple(p.vertices) for p in thr.data.polygons])


def touches_throttle(P, tol):
    """P touches the throttle mesh and stays within tol of it (grip parts, not neighbouring console switches)"""
    d = [bvh.find_nearest(tuple(p))[3] for p in P[:: max(1, len(P) // 60)]]
    return min(d) < 0.004 and max(d) < tol

sw = []
drop = []
for o in O:
    if not o.name.startswith("PTR_SW_"):
        continue
    MW = rest_matrix(o)
    V = np.array([MW @ v.co for v in o.data.vertices])
    vmn, vmx = V.min(0), V.max(0); c = (vmn + vmx) / 2; s_ = np.sort(vmx - vmn)[::-1]
    near = kd.find_range(tuple(c), 0.06)
    nv = nrm[bi[[q[1] for q in near]]].sum(0) if near else np.array([-1.0, 0, 0])
    nv = nv / (np.linalg.norm(nv) or 1)
    if nv @ (-c) < 0:
        nv = -nv
    h = (V - c) @ nv; lat = (V - c) - np.outer(h, nv); latc = lat.mean(0)
    W = 2 * np.linalg.norm(lat - latc, axis=1).max(); Lh = h.max() - h.min()
    kind = byname[o.name]["kind"]
    special = "cmd_on" in byname[o.name]
    bad = (s_[2] < 0.12 * s_[0]) or (s_[0] <= 0.0085) or len(o.data.polygons) < 20 or \
          (kind == "button" and (W < 0.009 or Lh < 0.003)) or (kind == "knob" and W < 0.008)
    bad = bad or c[2] > -0.17 or (abs(c[1]) > 0.40 and c[2] > -0.45) or (abs(c[1]) > 0.29 and c[2] > -0.40) or c[0] > 0.95 or c[0] < -0.70 or (c[0] < -0.2 and abs(c[1]) < 0.26)       # canopy frame / rails / compass: no switches up there
    if bad and not special:
        drop.append(o); continue
    sw.append(dict(o=o, MW=MW, c0=c + latc, nv=nv, W=W, h0=h.min(), h1=h.max(), kind=kind,
                   on_thr=bool(((c >= tb0) & (c <= tb1)).all() and touches_throttle(V, 0.04))))
cs = np.array([d["c0"] for d in sw]); mirr = []
for d in sw:
    c_ = d["c0"]
    if abs(c_[1]) > 0.25 and "cmd_on" not in byname[d["o"].name]:
        m_ = np.abs(cs - c_ * np.array([1, -1, 1])).max(1)
        if (m_ < 0.004).any():
            mirr.append(d)
for d in mirr:
    sw.remove(d); drop.append(d["o"])
print("mirrored wall hardware dropped", len(mirr))
print("switches kept", len(sw), "dropped (lettering/flat/tiny)", len(drop))

# attach body islands to switch footprints
att = np.nonzero((exs[:, 0] < 0.03) & (exs[:, 0] > 0.0008))[0]
kd2 = kdtree.KDTree(len(att))
for n_, j in enumerate(att):
    kd2.insert(tuple(ctr[j]), n_)
kd2.balance()
best = {}
for si, d in enumerate(sw):
    nv = d["nv"]; c0 = d["c0"]
    r = max(0.75 * d["W"], 0.0095 if d["kind"] == "toggle" else 0.6 * d["W"] + 0.002)
    for _, q, _ in kd2.find_range(tuple(c0), r + 0.02):
        j = int(att[q]); V = co[vorder[vb[j]:vb[j + 1]]] - c0
        h = V @ nv; lat = np.linalg.norm(V - np.outer(h, nv), axis=1)
        if lat.max() > r + 0.0015 or h.min() < d["h0"] - 0.006 or h.max() > d["h1"] + 0.004:
            continue
        dist = float(np.linalg.norm(ctr[j] - c0))
        if j not in best or dist < best[j][0]:
            best[j] = (dist, si)
groups = {}
for j, (_, si) in best.items():
    groups.setdefault(si, []).append(j)
grip = [j for j in np.nonzero((mn >= tb0).all(1) & (mx <= tb1).all(1) & (exs[:, 0] < 0.08))[0]
        if j not in best and touches_throttle(co[vorder[vb[j]:vb[j + 1]]], 0.04)]
# low-poly cover plates of the grip (speed-brake / flap panels): few faces, up to 10 cm, lying on the grip
gb0 = tb0 - 0.03; gb1 = tb1 + 0.03
grip += [j for j in np.nonzero((fcnt <= 40) & (exs[:, 0] < 0.10) & (mn >= gb0).all(1) & (mx <= gb1).all(1))[0]
         if j not in best and j not in grip and touches_throttle(co[vorder[vb[j]:vb[j + 1]]], 0.10)
         and min(bvh.find_nearest(tuple(p))[3] for p in co[vorder[vb[j]:vb[j + 1]]]) < 0.002]
print("islands attached to switches", len(best), "on", len(groups), "switches; grip islands to throttle", len(grip))

uvn = bm_.uv_layers.active.name
uvs = np.empty(len(bm_.loops) * 2); bm_.uv_layers.active.data.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2)
mi = np.empty(len(bm_.polygons), np.int64); bm_.polygons.foreach_get("material_index", mi)
sm = np.empty(len(bm_.polygons), bool); bm_.polygons.foreach_get("use_smooth", sm)


def piece(islands, mat):
    fidx = np.concatenate([forder[fb[j]:fb[j + 1]] for j in islands])
    loops = np.concatenate([np.arange(a, a + b) for a, b in zip(ls[fidx], lt[fidx])])
    uniq, inv = np.unique(lv[loops], return_inverse=True)
    m = bpy.data.meshes.new("tmp")
    m.vertices.add(len(uniq)); m.vertices.foreach_set("co", co[uniq].ravel())
    m.loops.add(len(loops)); m.loops.foreach_set("vertex_index", inv)
    m.polygons.add(len(fidx))
    m.polygons.foreach_set("loop_start", np.concatenate([[0], np.cumsum(lt[fidx])[:-1]]))
    m.polygons.foreach_set("loop_total", lt[fidx])
    m.update(calc_edges=True)
    m.uv_layers.new(name=uvn).data.foreach_set("uv", uvs[loops].ravel())
    m.polygons.foreach_set("material_index", mi[fidx]); m.polygons.foreach_set("use_smooth", sm[fidx])
    m.transform(mat)
    return m, fidx


def merge_into(ob, m):
    b = bmesh.new(); b.from_mesh(ob.data); b.from_mesh(m); b.to_mesh(ob.data); b.free()
    bpy.data.meshes.remove(m)


remove = []
for si, js in groups.items():
    o = sw[si]["o"]
    m, f = piece(js, sw[si]["MW"].inverted()); merge_into(o, m); remove.append(f)
if grip:
    m, f = piece(grip, TM.inverted()); merge_into(thr, m); remove.append(f)

# switches on the throttle grip ride on the throttle pivot
nthr = 0
scene.frame_set(200)                                  # throttle unrotated: switches sit where they were modelled
for d in sw:
    if not d["on_thr"]:
        continue
    o = d["o"]; top = o.parent if o.parent and o.parent.name.startswith("SWP_") else o
    if top.parent and top.parent.name.endswith("_axis"):
        top = top.parent
    mw = top.matrix_world.copy(); top.parent = thr_piv; top.matrix_parent_inverse = Matrix.Identity(4)
    top.matrix_world = mw
    byname[o.name]["zone"] = "Throttle"; nthr += 1
print("switches moved onto the throttle", nthr)

# rebuild body: remove taken faces, add dropped parts back
keep = np.ones(len(bm_.polygons), bool)
if remove:
    keep[np.concatenate(remove)] = False
b = bmesh.new(); b.from_mesh(bm_); b.faces.ensure_lookup_table()
bmesh.ops.delete(b, geom=[b.faces[i] for i in np.nonzero(~keep)[0]], context="FACES")
bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context="VERTS")
ndt = 0
for o in drop:
    MW = rest_matrix(o); m = o.data.copy(); m.transform(MW)
    if touches_throttle(np.array([MW @ v.co for v in o.data.vertices]), 0.04):      # grip lettering rides on the grip
        m.transform(TM.inverted()); merge_into(thr, m); ndt += 1
    else:
        b.from_mesh(m); bpy.data.meshes.remove(m)
print("dropped parts moved onto the grip", ndt)
b.to_mesh(bm_); b.free()
for o in drop:
    p = o.parent; ax = p.parent if p else None
    J.remove(byname[o.name]); bpy.data.objects.remove(o)
    for x in (p, ax):
        if x is not None and x.name.startswith("SWP_"):
            bpy.data.objects.remove(x)

# ---- grip lettering (AG, UNDER ANT, TDC, SPEED BRAKE, CM, flap labels) lives in the label decal object: split it onto the grip
lab = O.get("f_20a_cockpit_0.010")
if lab is not None:
    lco, lls, llt, llv = arrays(lab.data)
    le = np.empty(len(lab.data.edges) * 2, np.int64); lab.data.edges.foreach_get("vertices", le); le = le.reshape(-1, 2)
    _, ll = np.unique(components(len(lco), le), return_inverse=True)
    LW = np.array(lab.matrix_world); lw = lco @ LW[:3, :3].T + LW[:3, 3]
    lfp = ll[llv[lls]]
    take = np.zeros(ll.max() + 1, bool)
    for q in range(ll.max() + 1):
        P = lw[ll == q]
        take[q] = touches_throttle(P, 0.04)
    sel = take[lfp]
    if sel.any():
        nl = lab.copy(); nl.data = lab.data.copy(); nl.name = "Throttle_labels"; nl.data.name = "Throttle_labels"
        for cc in lab.users_collection:
            cc.objects.link(nl)
        for ob_, keepf_ in ((lab, ~sel), (nl, sel)):
            b = bmesh.new(); b.from_mesh(ob_.data); b.faces.ensure_lookup_table()
            bmesh.ops.delete(b, geom=[b.faces[i] for i in np.nonzero(~keepf_)[0]], context="FACES")
            bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context="VERTS")
            b.to_mesh(ob_.data); b.free()
        scene.frame_set(200)                          # throttle in its modelled pose
        mw = nl.matrix_world.copy(); nl.parent = thr_piv; nl.matrix_parent_inverse = Matrix.Identity(4); nl.matrix_world = mw
    print("grip label faces moved onto the throttle", int(sel.sum()))

# ---- motion: square/rectangular caps are push buttons (a square cap spinning 270 deg looks broken);
# round knobs spin about their own centreline (PCA axis closest to the panel normal) instead of a guessed normal
scene.frame_set(100)


def fcurves(act):
    return act.fcurves if hasattr(act, "fcurves") and len(act.fcurves) else \
        [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]


npush = naxis = 0
for d in sw:
    o = d["o"]; piv = o.parent
    if d["kind"] != "knob" or piv is None or not piv.name.startswith("SWP_"):
        continue
    ax = piv.parent
    MWo = o.matrix_world.copy()
    V = np.array([MWo @ v.co for v in o.data.vertices])
    cen = V.mean(0); X = V - cen
    w, ev = np.linalg.eigh(X.T @ X / len(X))
    hy = np.array(ax.matrix_world.to_3x3().col[1]); hy /= np.linalg.norm(hy)
    cand = int(np.argmax(np.abs(ev.T @ hy))); a_ = ev[:, cand] * np.sign(ev[:, cand] @ hy)
    axis = a_ if abs(a_ @ hy) > np.cos(np.radians(35)) else hy
    h = X @ axis; lat = X - np.outer(h, axis)
    top = h > h.min() + 0.5 * (h.max() - h.min())                  # cap profile
    P = lat[top] if top.sum() > 8 else lat
    rr = np.linalg.norm(P - P.mean(0), axis=1); rim = rr > 0.7 * rr.max()
    u = np.cross(axis, [0.0, 0, 1]) if abs(axis[2]) < 0.9 else np.cross(axis, [1.0, 0, 0]); u /= np.linalg.norm(u)
    v_ = np.cross(axis, u)
    ang = np.arctan2((P - P.mean(0)) @ v_, (P - P.mean(0)) @ u)
    bins = np.zeros(36)
    np.maximum.at(bins, ((ang + np.pi) / (2 * np.pi) * 36).astype(int) % 36, rr)
    filled = bins[bins > 0]
    round_ = len(filled) > 24 and filled.std() / filled.mean() < 0.075
    act = piv.animation_data.action if piv.animation_data else None
    arg = int(act.name.split("_")[0]) if act else None
    if not round_ and arg is not None:
        # becomes a push button: drop the spin, press 4 mm along its axis
        piv.animation_data_clear(); piv.rotation_euler = (0, 0, 0)
        o.animation_data_clear()
        Mp = (o.parent.matrix_world @ o.matrix_parent_inverse).to_3x3()
        t = Mp.inverted() @ (-0.004 * __import__("mathutils").Vector(axis))
        o.location = (0, 0, 0); o.keyframe_insert("location", frame=100)
        o.location = t; o.keyframe_insert("location", frame=200); o.location = (0, 0, 0)
        o.animation_data.action.name = "%d_%s_push" % (arg, o.name.lower())
        for f in fcurves(o.animation_data.action):
            for kp in f.keyframe_points:
                kp.interpolation = "LINEAR"
        byname[o.name]["kind"] = "button"; npush += 1
    elif abs(axis @ hy) < 0.9995 or True:
        # re-aim the spin axis through the knob's centreline, keep the knob where it is
        c0 = cen + axis * 0.0
        q = __import__("mathutils").Vector(axis).to_track_quat("Y", "Z")
        ax.parent and None
        pw = ax.parent.matrix_world.inverted() if ax.parent else Matrix.Identity(4)
        Mw = Matrix.Translation(__import__("mathutils").Vector(c0)) @ q.to_matrix().to_4x4()
        ax.matrix_world = Mw
        bpy.context.view_layer.update()
        o.matrix_parent_inverse = Matrix.Identity(4); o.matrix_world = MWo
        naxis += 1
print("square caps made push buttons", npush, "knob axes re-aimed", naxis)
scene.frame_set(100)
json.dump(J, open(os.path.join(HERE, "switch_list.json"), "w"), indent=0)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("SAVED", OUT, "switches", len(J))
