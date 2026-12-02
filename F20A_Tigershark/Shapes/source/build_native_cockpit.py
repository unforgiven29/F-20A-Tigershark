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


# ============================================================ switches
SW_MAX = 1100                 # cockpit args 300..1399
SW_ARG0 = 300
SWITCHES = []                # dicts: name, arg, kind, centre (world), zone
# parts the sim actually uses (world positions picked from the model; the nearest switch part is taken)
#   arg: cockpit argument that animates it; keys: (pose at arg 0, pose at arg 1) in degrees; cmd_on/cmd_off: DCS key commands
SPECIALS = [
    dict(label="Landing gear handle", pt=(3.41, 0.42, 0.375), force=True, arg=112, keys=(40.0, 0.0), cmd_on=431, cmd_off=430),
    dict(label="Flaps switch",        pt=(3.042, 0.316, 0.232), arg=111, keys=(0.0, 50.0), cmd_on=145, cmd_off=146),
    dict(label="Speed brake switch",  pt=(3.039, 0.324, 0.254), force=True, keys=(0.0, 50.0), cmd_on=147, cmd_off=148),
]
# lamps driven by the instrument computer (params bound in mainpanel_init.lua): world position, arg, emissive colour
LIGHTS = [
    dict(label="Master caution", pt=(3.453, 0.264, 0.613), arg=120, rgb=(1.0, 0.55, 0.05)),
    dict(label="Fire warning",   pt=(3.440, -0.273, 0.623), arg=121, rgb=(1.0, 0.1, 0.08)),
    dict(label="Hot air leak",   pt=(3.443, -0.189, 0.444), arg=122, rgb=(1.0, 0.55, 0.05)),
    dict(label="Nosewheel steering", pt=(3.443, -0.206, 0.425), arg=123, rgb=(0.2, 1.0, 0.3)),
]
_LIGHT_MATS = {}


def light_material(base, arg, rgb):
    if arg in _LIGHT_MATS:
        return _LIGHT_MATS[arg]
    m = base.copy(); m.name = "cockpit_lamp_%d" % arg
    node = [n for n in m.node_tree.nodes if n.bl_idname == "EdmDefaultShaderNodeType"][0]
    node.inputs["Emissive"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    sock = node.inputs["Emissive Value"]
    sock.default_value = 0.0; sock.keyframe_insert("default_value", frame=100)
    sock.default_value = 1.0; sock.keyframe_insert("default_value", frame=200)
    sock.default_value = 0.0
    act = m.node_tree.animation_data.action
    fcs = act.fcurves if hasattr(act, "fcurves") else [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]
    for f in fcs:
        for kp in f.keyframe_points:
            kp.interpolation = "LINEAR"
    _LIGHT_MATS[arg] = m
    return m



def build_switches(me, keepf, vlab, fp, mn, mx, ls, lt, lv, co, thr_box=None, thr_piv=None):
    import json
    from mathutils import kdtree
    k = len(mn)
    ex = mx - mn; ctr = (mn + mx) / 2; exs = np.sort(ex, 1)[:, ::-1]
    cnt = np.bincount(fp, minlength=k)
    free = np.bincount(fp[keepf], minlength=k) == cnt
    cand = (exs[:, 0] > 0.0085) & (cnt >= 20) & (exs[:, 0] < 0.05) & free
    cand &= ~(exs[:, 2] < 0.12 * exs[:, 0])                              # flat decals: panel lettering (AG, TDC, ...) and plates
    cand &= (ctr[:, 0] > 1.65) & (ctr[:, 0] < 3.80) & (np.abs(ctr[:, 1]) < 0.66) & (ctr[:, 2] > -0.25) & (ctr[:, 2] < 1.12)
    cand &= ~((exs[:, 0] > 0.035) & (exs[:, 0] > 3.2 * exs[:, 1]))      # hoses / grips / long rods
    forced = []
    for sp in SPECIALS:
        if sp.get("force"):
            d_ = np.linalg.norm(co - np.array(sp["pt"]), axis=1)
            part = int(vlab[int(np.argmin(d_))])
            if np.bincount(fp[keepf], minlength=k)[part] == cnt[part]:
                forced.append(part)
            else:
                print("SPECIAL part not free:", sp["label"])
    idx = np.union1d(np.nonzero(cand)[0], np.array(forced, dtype=np.int64)).astype(np.int64)
    # panel normals from the big static parts around each switch
    nrm = np.empty(len(me.polygons) * 3); me.polygons.foreach_get("normal", nrm); nrm = nrm.reshape(-1, 3)
    fc = np.stack([np.add.reduceat(co[lv, i], ls) / lt for i in range(3)], 1)
    big = (exs[:, 0] > 0.10)[fp] & (ex[:, 2] < 1.0)[fp]
    bi = np.nonzero(big)[0][::2]
    kd = kdtree.KDTree(len(bi))
    for n_, f in enumerate(bi):
        kd.insert(tuple(fc[f]), n_)
    kd.balance()
    vorder = np.argsort(vlab, kind="stable"); vb = np.searchsorted(vlab[vorder], np.arange(k + 1))
    Z = np.array([0, 0, 1.0]); X = np.array([1.0, 0, 0]); EY = np.array(EYE)
    info = {}
    for i in idx:
        c = ctr[i]
        near = kd.find_range(tuple(c), 0.06)
        nv = nrm[bi[[q[1] for q in near]]].sum(0) if near else np.array([-1.0, 0, 0])
        if np.linalg.norm(nv) < 1e-6:
            nv = np.array([-1.0, 0, 0])
        nv = nv / np.linalg.norm(nv)
        if nv @ (EY - c) < 0:
            nv = -nv
        V = co[vorder[vb[i]:vb[i + 1]]]
        h = (V - c) @ nv
        lat = (V - c) - np.outer(h, nv); latc = lat.mean(0)
        W = 2 * np.linalg.norm(lat - latc, axis=1).max(); Lh = h.max() - h.min()
        kind = "toggle" if (Lh > 1.0 * W and Lh >= 0.010) else ("button" if Lh < 0.010 else "knob")
        score = {"toggle": 3, "button": 2 if (W >= 0.009 and Lh >= 0.003) else 0, "knob": 1 if W >= 0.008 else 0}[kind]
        if i in forced:
            kind, score = "toggle", 99
        info[i] = dict(nv=nv, W=W, Lh=Lh, latc=latc, h0=h.min(), h1=h.max(), kind=kind, score=score)
    idx = np.array([i for i in idx if info[i]["score"] > 0])
    if len(idx) > SW_MAX:
        key = np.array([info[i]["score"] * 10 + exs[i, 0] for i in idx])
        idx = idx[np.argsort(-key)[:SW_MAX]]
    print("SWITCH candidates", int(cand.sum()), "used", len(idx))
    # ---- whole switch assemblies: a switch is several mesh islands (lever, collar, nut, guard, cap). Every small free
    # island that sits inside a switch's footprint (within its radius around the switch axis, between the panel and
    # its top) is attached to that switch so the entire switch moves as one piece.
    grp = {int(i): [int(i)] for i in idx}
    sel = set(grp)
    att = np.nonzero(free & (exs[:, 0] < 0.03) & (exs[:, 0] > 0.0008))[0]
    att = np.array([j for j in att if j not in sel], dtype=np.int64)
    best = {}
    if len(att):
        kd2 = kdtree.KDTree(len(att))
        for n_, j in enumerate(att):
            kd2.insert(tuple(ctr[j]), n_)
        kd2.balance()
        for i in idx:
            d = info[i]; nv = d["nv"]; c0 = ctr[i] + d["latc"]
            r = max(0.75 * d["W"], 0.0095 if d["kind"] == "toggle" else 0.6 * d["W"] + 0.002)
            for _, q, _ in kd2.find_range(tuple(c0), r + 0.02):
                j = int(att[q]); V = co[vorder[vb[j]:vb[j + 1]]] - c0
                h = V @ nv; lat = np.linalg.norm(V - np.outer(h, nv), axis=1)
                if lat.max() > r + 0.0015 or h.min() < d["h0"] - 0.006 or h.max() > d["h1"] + 0.004:
                    continue
                dist = float(np.linalg.norm(ctr[j] - c0))
                if j not in best or dist < best[j][0]:
                    best[j] = (dist, int(i))
    for j, (_, i) in best.items():
        grp[i].append(j)
    print("SWITCH assembly islands attached", len(best))
    mask = np.zeros(k, bool); mask[idx] = True
    for j in best:
        mask[j] = True
    order = np.argsort(fp, kind="stable"); fb = np.searchsorted(fp[order], np.arange(k + 1))
    uvs = np.empty(len(me.loops) * 2); me.uv_layers.active.data.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2)
    uvname = me.uv_layers.active.name
    mi = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("material_index", mi)
    sm = np.empty(len(me.polygons), dtype=bool); me.polygons.foreach_get("use_smooth", sm)
    idx = idx[np.lexsort((ctr[idx, 2], ctr[idx, 1], np.round(ctr[idx, 0], 2)))]       # stable numbering
    for n_, i in enumerate(idx):
        fidx = np.concatenate([order[fb[j]:fb[j + 1]] for j in grp[int(i)]])
        loops = np.concatenate([np.arange(a, a + b) for a, b in zip(ls[fidx], lt[fidx])])
        uniq, inv = np.unique(lv[loops], return_inverse=True)
        name = "PTR_SW_%03d" % (n_ + 1)
        m = bpy.data.meshes.new(name)
        m.vertices.add(len(uniq)); m.vertices.foreach_set("co", (co[uniq] - EY).ravel())
        m.loops.add(len(loops)); m.loops.foreach_set("vertex_index", inv)
        m.polygons.add(len(fidx))
        m.polygons.foreach_set("loop_start", np.concatenate([[0], np.cumsum(lt[fidx])[:-1]]))
        m.polygons.foreach_set("loop_total", lt[fidx])
        m.update(calc_edges=True)
        m.uv_layers.new(name=uvname).data.foreach_set("uv", uvs[loops].ravel())
        m.polygons.foreach_set("material_index", mi[fidx])
        m.polygons.foreach_set("use_smooth", sm[fidx])
        for mt in me.materials:
            m.materials.append(mt)
        ob2 = bpy.data.objects.new(name, m); COL.objects.link(ob2)
        d = info[i]; c = ctr[i]; nv = d["nv"]; kind = d["kind"]
        spec = None
        for sp in SPECIALS:
            if np.linalg.norm(c - np.array(sp["pt"])) < (0.02 if not sp.get("force") else 0.06) and sp.get("_done") is None:
                if sp.get("force") and kind != "toggle":
                    continue
                spec = sp; sp["_done"] = name; break
        for lt_ in LIGHTS:
            if np.linalg.norm(c - np.array(lt_["pt"])) < 0.012 and lt_.get("_done") is None:
                lt_["_done"] = name
                m.materials.clear(); m.materials.append(light_material(me.materials[0], lt_["arg"], lt_["rgb"]))
                ob2.EDMProps.EMISSIVE_ARG = lt_["arg"]
        base = c + d["latc"] + nv * (d["h0"] + 0.12 * d["Lh"])
        a = np.cross(Z, nv)
        if np.linalg.norm(a) < 0.4:
            a = np.cross(X, nv)
        a = a / np.linalg.norm(a)
        arg = SW_ARG0 + n_
        wk = float(d["W"])
        keys = (0.0, (270.0 if wk < 0.03 else (150.0 if wk < 0.045 else 90.0)) if kind == "knob" else 50.0)
        if spec is not None:
            if spec.get("arg") is not None:
                arg = spec["arg"]
            keys = spec["keys"]
        on_thr = thr_box is not None and ((c >= thr_box[0]) & (c <= thr_box[1])).all()
        carrier = thr_piv if on_thr else None
        if kind == "button":
            ob2.location = (0, 0, 0); ob2.keyframe_insert("location", frame=100)
            ob2.location = tuple(-nv * 0.004); ob2.keyframe_insert("location", frame=200)
            ob2.location = (0, 0, 0)
            act = ob2.animation_data.action; act.name = "%d_sw%d_push" % (arg, n_ + 1)
            for fc_ in (act.fcurves if hasattr(act, "fcurves") else [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]):
                for kp in fc_.keyframe_points:
                    kp.interpolation = "LINEAR"
            if carrier is not None:
                L.set_parent(ob2, carrier)
        else:
            if kind == "toggle":
                p0 = Vector(base - EY) - Vector(a) * 0.05; p1 = Vector(base - EY) + Vector(a) * 0.05
            else:
                p0 = Vector(c + d["latc"] - EY); p1 = p0 + Vector(nv) * 0.1
            piv = L.hinge("SWP_%03d" % (n_ + 1), p0, p1, COL, parent=carrier)
            L.set_parent(ob2, piv)
            L.animate_rot(piv, arg, "sw%d_%s" % (n_ + 1, kind), "Y", {0: keys[0], 1: keys[1]})
        zone = "Throttle" if on_thr else "Left console" if (c[1] > 0.22 and c[2] < 0.55) else ("Right console" if (c[1] < -0.22 and c[2] < 0.55) else "Instrument panel")
        ent = dict(name=name, arg=int(arg), kind=kind, zone=zone, c=[round(float(v), 4) for v in c],
                             size=[round(float(d["Lh"]), 4), round(float(d["W"]), 4)])
        if spec is not None:
            ent["hint"] = spec["label"]; ent["cmd_on"] = spec["cmd_on"]; ent["cmd_off"] = spec["cmd_off"]
        SWITCHES.append(ent)
    for sp in SPECIALS + LIGHTS:
        print("SPECIAL", sp["label"], sp.get("_done"))
    json.dump(SWITCHES, open(os.path.join(HERE, "switch_list.json"), "w"), indent=0)
    print("SWITCHES rigged", len(SWITCHES), {q_: sum(1 for q in SWITCHES if q["kind"] == q_) for q_ in ("toggle", "knob", "button")})
    return mask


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
        # ---- flight stick and throttle lever are split out so they can move
        fp = vlab[lv[ls]]
        ctrp = (mn + mx) / 2; exp = mx - mn
        stick_p = (mn >= np.array([3.22, -0.05, 0.04])).all(1) & (mx <= np.array([3.43, 0.23, 0.50])).all(1)
        G = np.array([3.06, 0.22]); S = np.array([3.105, 0.117]); d = S - G
        t = np.clip(((ctrp[:, [0, 2]] - G) @ d) / (d @ d), 0, 1)
        dist = np.linalg.norm(ctrp[:, [0, 2]] - (G + t[:, None] * d), axis=1)
        cnt0 = np.bincount(fp, minlength=len(mn))
        thr_p = (dist < 0.11) & (ctrp[:, 1] > 0.33) & (ctrp[:, 1] < 0.52) & (exp.max(1) < 0.3) & ~stick_p
        thr_p &= (exp.max(1) < 0.15) & (mx[:, 2] > 0.19) & (mx[:, 0] < 3.16) & (mn[:, 1] > 0.318) & (mx[:, 1] < 0.43) & (mn[:, 2] > 0.165) & (cnt0 >= 25)       # lever only: the quadrant plate/rails stay static
        for _i in np.nonzero(thr_p)[0]:
            print("THRPART", _i, int(cnt0[_i]), np.round(mn[_i], 3).tolist(), np.round(mx[_i], 3).tolist())
        # throttle grip box (lever parts + margin). Switches inside it ride on the throttle pivot; every other
        # loose island inside it (grip shells, button caps, screws) is added to the lever so nothing is left behind.
        tb0 = mn[thr_p].min(0) - 0.008; tb1 = mx[thr_p].max(0) + 0.008
        tb0[2] = max(tb0[2], 0.165)                                                   # never the quadrant plate
        in_grip = (mn >= tb0).all(1) & (mx <= tb1).all(1) & ~stick_p
        TP = Vector((3.19, 0.415, 0.054)) - EYE               # throttle arc centre
        thr = L.hinge("Throttle_pivot", TP + Vector((0, -0.1, 0)), TP + Vector((0, 0.1, 0)), COL)
        sw_mask = build_switches(me, keep & ~(stick_p | thr_p)[fp], vlab, fp, mn, mx, ls, lt, lv, co,
                                 thr_box=(tb0, tb1), thr_piv=thr)
        thr_p = (thr_p | in_grip) & ~sw_mask
        print("THROTTLE grip islands", int(thr_p.sum()))
        for nm, pm in (("Stick", stick_p), ("Throttle", thr_p)):
            fm = keep & pm[fp]
            sub = me.copy(); sub.name = nm
            b2 = bmesh.new(); b2.from_mesh(sub); b2.faces.ensure_lookup_table()
            bmesh.ops.delete(b2, geom=[b2.faces[i] for i in np.nonzero(~fm)[0]], context="FACES")
            bmesh.ops.delete(b2, geom=[v for v in b2.verts if not v.link_faces], context="VERTS")
            b2.to_mesh(sub); b2.free()
            o2 = bpy.data.objects.new(nm, sub); COL.objects.link(o2)
            print("SPLIT", nm, "parts", int(pm.sum()), "faces", len(sub.polygons))
        # ---- clickable switches: every switch-sized loose part becomes its own animated object
        keep &= ~sw_mask[fp]
        keep &= ~(stick_p | thr_p)[fp]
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
for nm in ("Stick", "Throttle"):
    bpy.data.objects[nm].data.transform(Matrix.Translation(-EYE))
for c in list(bpy.data.collections):
    if c.name == "Collection":
        scene.collection.children.unlink(c); bpy.data.collections.remove(c)

# ---- animation rig. args (Cockpit/Scripts/mainpanel_init.lua): 113 stick pitch (+1 = stick back), 114 stick roll (+1 = right),
# 115 throttle (0 = idle/aft .. 1 = full forward)
SP = Vector((3.32, 0.06, 0.12)) - EYE                 # stick pivot, just above the floor boot
roll = L.hinge("Stick_roll", SP + Vector((-0.1, 0, 0)), SP + Vector((0.1, 0, 0)), COL)
pitch = L.hinge("Stick_pitch", SP + Vector((0, -0.1, 0)), SP + Vector((0, 0.1, 0)), COL, parent=roll)
L.set_parent(bpy.data.objects["Stick"], pitch)
L.animate_rot(pitch, 113, "stick_pitch", "Y", {-1: 16.0, 0: 0.0, 1: -16.0})    # top of the grip moves aft for +1
L.animate_rot(roll, 114, "stick_roll", "X", {-1: -16.0, 0: 0.0, 1: 16.0})       # top moves to the right for +1
thr = bpy.data.objects["Throttle_pivot"]
L.set_parent(bpy.data.objects["Throttle"], thr)
L.animate_rot(thr, 115, "throttle", "Y", {0: 25.0, 1: 0.0})                     # grip modelled at the aft end; quadrant IDLE is the forward end, so idle=+25 deg, full=0

# landing-gear lamps: the model's three green flare sprites (zflare_green) show only when all gear are down (arg 119)
gl = [o for o in bpy.data.objects if o.name.endswith(".033")]
for o in gl:
    o.animation_data_create()
    o.VISIBLE = False; o.keyframe_insert("VISIBLE", frame=100)
    o.VISIBLE = True; o.keyframe_insert("VISIBLE", frame=200)
    act = o.animation_data.action; act.name = "119_gear_lamps"
    fcs = act.fcurves if hasattr(act, "fcurves") else [f for l in act.layers for st in l.strips for ch in st.channelbags for f in ch.fcurves]
    for f in fcs:
        for kp in f.keyframe_points:
            kp.interpolation = "CONSTANT"
    print("GEAR LAMPS", o.name)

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
plane("RWR", (3.42, 0.315, 0.650), 0.035)        # AN/ALR-46 azimuth indicator, upper left of the left DDI (position ESTIMATE)

# DDI bezel pushbuttons: simple NON-ANIMATED click boxes PNT_DDI_L_PB01..20 / PNT_DDI_R_PB01..20 (clickabledata.lua
# binds them to devices.DDI). Numbering per NTM fig 1-63: PB-1..5 left column bottom-to-top, PB-6..10 top row
# left-to-right, PB-11..15 right column top-to-bottom, PB-16..20 bottom row right-to-left. Positions follow the
# Lua page layout (button centres 1.24 x the screen half width outside the centre, 0.31 / 0.62 along the edge).
# Invisible (fully transparent glass material) so they only catch the mouse; replace with modelled buttons later.
def ddi_buttons(side, centre, half_w):
    c = Vector(centre) - EYE
    up, right = Vector((0, 0, 1)), Vector((0, -1, 0))
    step = [-0.62, -0.31, 0.0, 0.31, 0.62]
    mat = bpy.data.materials.get("empty_glass") or bpy.data.materials.get("glass_material")
    for n in range(1, 21):
        if n <= 5: u, v = -1.24, step[n - 1]
        elif n <= 10: u, v = step[n - 6], 1.24
        elif n <= 15: u, v = 1.24, step[15 - n]
        else: u, v = step[20 - n], -1.24
        p = c + right * (u * half_w) + up * (v * half_w) + Vector((-0.004, 0, 0))   # just in front of the bezel
        L.box("PNT_DDI_%s_PB%02d" % (side, n), p, (0.004, 0.012, 0.010), mat, COL)

# Modelled DDI buttons: mfd_buttons.blend (written by name_mfd_buttons.py from the hand-separated buttons, already in
# the eye frame, origin on the front face). Each cap becomes the clickable node PNT_DDI_<L|R>_PBnn itself and is
# pushed 1.5 mm into the bezel (+X) on arg 1499+n (left) / 1519+n (right), the args clickabledata.lua presses.
# Without that file the invisible click boxes above are built instead.
DDI_PB_ARG0 = dict(L=1499, R=1519)
DDI_PB_TRAVEL = 0.0015
BTN_SRC = os.path.join(HERE, "mfd_buttons.blend")


def ddi_modelled_buttons(path):
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("BTN_DDI_")]
    for ob in dst.objects:
        side, n = ob.name[8], int(ob.name[-2:])
        for slot in ob.material_slots:              # use the cockpit's own (converted) material when it has one
            mt = slot.material
            if mt is None:
                continue
            base = re.sub(r"\.\d+$", "", mt.name)
            if base != mt.name and base in bpy.data.materials:
                slot.material = bpy.data.materials[base]
            elif mt.node_tree and not any(nd.bl_idname.startswith("Edm") for nd in mt.node_tree.nodes):
                convert(mt)
        ob.name = ob.data.name = "PNT_DDI_%s_PB%02d" % (side, n)
        COL.objects.link(ob)
        L.animate_loc(ob, DDI_PB_ARG0[side] + n, "ddi_%s_pb%02d_push" % (side.lower(), n), "X", {0: 0.0, 1: DDI_PB_TRAVEL})
    print("DDI BUTTONS modelled", len(dst.objects))
    return len(dst.objects)


if not (os.path.exists(BTN_SRC) and ddi_modelled_buttons(BTN_SRC) == 40):
    ddi_buttons("L", (3.43, 0.157, 0.575), 0.068)
    ddi_buttons("R", (3.43, -0.157, 0.575), 0.068)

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
