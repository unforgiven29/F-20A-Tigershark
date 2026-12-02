# Shared helpers for building F-20A models in Blender and exporting them with
# Eagle Dynamics' official EDM exporter (io_scene_edm).
#
# Coordinate frame used everywhere (matches the EDM exporter's root transform):
#   Blender +X = DCS forward, Blender +Z = DCS up, Blender +Y = DCS LEFT.
# Animation arguments: an animated object's action is named "<arg>_<label>";
# frame = 100 + arg_value * 100  (arg -1 -> frame 0, 0 -> 100, +1 -> 200).
import bpy, bmesh, math, os, struct, zlib
import addon_utils
from mathutils import Vector, Matrix, Euler

MOD_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX_DIR = os.path.join(MOD_ROOT, "Textures")


# ----------------------------------------------------------------------------- scene
def new_scene(blend_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("io_scene_edm", default_set=True)
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 200
    bpy.context.scene.frame_set(100)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    import io_scene_edm
    data = os.path.join(os.path.dirname(io_scene_edm.__file__), "data")
    for name in ("EDM_Default_Material", "EDM_Glass_Material"):
        with bpy.data.libraries.load(os.path.join(data, name + ".blend")) as (src, dst):
            dst.node_groups = [n for n in src.node_groups if n == name]


def collection(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if c.name not in [x.name for x in (parent or bpy.context.scene.collection).children]:
        (parent or bpy.context.scene.collection).children.link(c)
    return c


# ----------------------------------------------------------------------------- textures
def write_png(path, w, h, rgba_rows):
    """rgba_rows: list of h rows, each a bytes object of w*4 bytes (top row first)."""
    raw = b"".join(b"\x00" + r for r in rgba_rows)
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def solid_texture(name, rgb, alpha=1.0):
    path = os.path.join(TEX_DIR, name + ".png")
    px = bytes([int(rgb[0] * 255), int(rgb[1] * 255), int(rgb[2] * 255), int(alpha * 255)])
    write_png(path, 8, 8, [px * 8] * 8)
    return path


class Canvas:
    """Tiny RGBA raster for procedural gauge faces/labels."""
    FONT = {  # 5x7 bitmap glyphs
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
        ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
        " ": ["00000"] * 7,
    }
    for ch, rows in {
        "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
        "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
        "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
        "D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
        "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
        "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
        "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
        "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
        "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
        "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
        "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
        "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
        "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
        "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
        "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
        "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
        "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
        "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
        "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
        "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
    }.items():
        FONT[ch] = rows

    def __init__(self, w, h, bg=(0, 0, 0, 255)):
        self.w, self.h = w, h
        self.px = bytearray(bytes(bg) * (w * h))

    def set(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 4
            self.px[i:i + 4] = bytes(c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(int(max(0, y0)), int(min(self.h, y1))):
            for x in range(int(max(0, x0)), int(min(self.w, x1))):
                self.set(x, y, c)

    def line(self, x0, y0, x1, y1, c, width=2):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        r = width / 2.0
        for i in range(n + 1):
            t = i / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            self.rect(x - r, y - r, x + r + 0.5, y + r + 0.5, c)

    def circle(self, cx, cy, rad, c, width=2):
        n = int(rad * 8) + 16
        for i in range(n):
            a = 2 * math.pi * i / n
            self.rect(cx + math.cos(a) * rad - width / 2, cy + math.sin(a) * rad - width / 2,
                      cx + math.cos(a) * rad + width / 2, cy + math.sin(a) * rad + width / 2, c)

    def disc(self, cx, cy, rad, c):
        for y in range(int(cy - rad), int(cy + rad) + 1):
            for x in range(int(cx - rad), int(cx + rad) + 1):
                if (x - cx) ** 2 + (y - cy) ** 2 <= rad * rad:
                    self.set(x, y, c)

    def text(self, s, cx, cy, size, c):
        """Centered text; size = pixel height of a glyph."""
        s = s.upper()
        sc = size / 7.0
        total = len(s) * 6 * sc - sc
        x0 = cx - total / 2
        y0 = cy - size / 2
        for k, ch in enumerate(s):
            g = self.FONT.get(ch, self.FONT[" "])
            for gy, row in enumerate(g):
                for gx, bit in enumerate(row):
                    if bit == "1":
                        self.rect(x0 + (k * 6 + gx) * sc, y0 + gy * sc,
                                  x0 + (k * 6 + gx + 1) * sc + 0.5, y0 + (gy + 1) * sc + 0.5, c)

    def save(self, name):
        path = os.path.join(TEX_DIR, name + ".png")
        rows = [bytes(self.px[y * self.w * 4:(y + 1) * self.w * 4]) for y in range(self.h)]
        write_png(path, self.w, self.h, rows)
        return path


def dial_texture(name, labels, start_deg, end_deg, major, minor_per_major=4, title="",
                 face=(18, 18, 20, 255), ink=(235, 235, 235, 255), size=256, arcs=()):
    """Round gauge face. Angles are clockwise from 12 o'clock.
    labels: list of strings placed at the major ticks (len == major+1)."""
    cv = Canvas(size, size, (0, 0, 0, 255))
    c = size / 2
    cv.disc(c, c, c - 1, face)
    cv.circle(c, c, c - 3, (90, 90, 95, 255), 3)
    for (a0, a1, col) in arcs:
        for k in range(60):
            a = math.radians(a0 + (a1 - a0) * k / 59)
            for r in range(int(c * 0.80), int(c * 0.86)):
                cv.set(c + math.sin(a) * r, c - math.cos(a) * r, col)
    steps = major * minor_per_major
    for k in range(steps + 1):
        a = math.radians(start_deg + (end_deg - start_deg) * k / steps)
        is_major = k % minor_per_major == 0
        r0 = c * (0.70 if is_major else 0.78)
        cv.line(c + math.sin(a) * r0, c - math.cos(a) * r0,
                c + math.sin(a) * c * 0.88, c - math.cos(a) * c * 0.88, ink, 3 if is_major else 2)
        if is_major and labels:
            lbl = labels[k // minor_per_major]
            if lbl:
                cv.text(lbl, c + math.sin(a) * c * 0.52, c - math.cos(a) * c * 0.52, size * 0.075, ink)
    if title:
        cv.text(title, c, c + size * 0.22, size * 0.06, (200, 200, 200, 255))
    return cv.save(name)


# ----------------------------------------------------------------------------- materials
def edm_material(name, tex_path=None, rgb=(0.5, 0.5, 0.5), rough=0.55, metal=0.1, emissive=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    e = nt.nodes.new("EdmDefaultShaderNodeType")
    e.node_tree = bpy.data.node_groups["EDM_Default_Material"]
    if tex_path is None:
        tex_path = solid_texture(name.lower(), rgb)
    img = bpy.data.images.load(tex_path, check_existing=True)
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], e.inputs["Base Color"])
    rm = e.inputs.get("RoughMet (Non-Color)")
    if rm is not None:
        rm.default_value = (1.0, rough, metal, 1.0)
    if emissive is not None:
        et = nt.nodes.new("ShaderNodeTexImage")
        et.image = bpy.data.images.load(solid_texture(name.lower() + "_em", emissive), check_existing=True)
        nt.links.new(et.outputs["Color"], e.inputs["Emissive"])
        e.inputs["Emissive Value"].default_value = 1.0
    nt.links.new(e.outputs["BSDF"], out.inputs["Surface"])
    return m


def glass_material(name, rgb=(0.55, 0.62, 0.68), alpha=0.25):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    g = nt.nodes.new("EdmGlassShaderNodeType")
    g.node_tree = bpy.data.node_groups["EDM_Glass_Material"]
    img = bpy.data.images.load(solid_texture(name.lower(), rgb, alpha), check_existing=True)
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    names = [s.name for s in g.inputs]
    for s in names:
        if s.startswith("Glass Color") or s.startswith("Diffuse Color"):
            nt.links.new(t.outputs["Color"], g.inputs[s])
        if s.startswith("Diffuse Alpha"):
            g.inputs[s].default_value = 0.05
    nt.links.new(g.outputs[0], out.inputs["Surface"])
    return m


# ----------------------------------------------------------------------------- mesh helpers
def finish_mesh(name, bm, material, coll, parent=None, smooth=True, uv_scale=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            if uv_scale:
                l[uv].uv = (co.x * uv_scale[0] + 0.5, co.z * uv_scale[1] + 0.5)
            else:
                l[uv].uv = (0.5, 0.5)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if material is not None:
        me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = smooth
    if parent is not None:
        set_parent(ob, parent)
    return ob


def set_parent(ob, parent):
    ob.parent = parent
    ob.matrix_parent_inverse = parent.matrix_world.inverted()


def empty(name, loc, coll, parent=None, rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.1
    e.location = loc
    e.rotation_euler = rot
    coll.objects.link(e)
    bpy.context.view_layer.update()
    if parent is not None:
        set_parent(e, parent)
    bpy.context.view_layer.update()
    return e


def loft(name, sections, material, coll, n=32, cap_start=True, cap_end=True, parent=None, smooth=True, upper_only=False):
    """sections: (x, y_center, z_center, half_width, half_height_top, half_height_bottom, squareness)
    Superellipse cross-sections in the Y-Z plane, lofted along X."""
    bm = bmesh.new()
    rings = []
    for (x, yc, zc, hw, ht, hb, sq) in sections:
        e = 2.0 / sq
        ring = []
        for i in range(n + 1 if upper_only else n):
            t = (math.pi * i / n) if upper_only else (2 * math.pi * i / n)   # upper_only: open arc, no floor
            c, s = math.cos(t), math.sin(t)
            y = yc + hw * math.copysign(abs(c) ** e, c)
            z = zc + (ht if s >= 0 else hb) * math.copysign(abs(s) ** e, s)
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    m = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(m - 1 if upper_only else m):
            j = (i + 1) % m
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if cap_start and not upper_only:
        bm.faces.new(list(reversed(rings[0])))
    if cap_end and not upper_only:
        bm.faces.new(rings[-1])
    return finish_mesh(name, bm, material, coll, parent, smooth)


def interp_sections(keys, steps=4):
    """Catmull-Rom interpolate a list of section tuples for a smoother loft."""
    out = []
    for i in range(len(keys) - 1):
        p0 = keys[max(0, i - 1)]; p1 = keys[i]; p2 = keys[i + 1]; p3 = keys[min(len(keys) - 1, i + 2)]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(
                0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                       + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
                for k in range(len(p1))))
    out.append(keys[-1])
    # keep half sizes non-negative
    return [tuple(v if k < 3 else max(v, 0.0) for k, v in enumerate(s)) for s in out]


def airfoil_surface(name, stations, material, coll, n_chord=12, parent=None, vertical=False, thickness=0.048):
    """Thin biconvex lifting surface.
    stations: list of (span_pos, le_x, te_x, z_offset) for a horizontal surface (span along +Y),
    or (height_z, le_x, te_x, y_offset) when vertical=True (span along +Z)."""
    bm = bmesh.new()
    rows = []
    for (sp, le, te, off) in stations:
        chord = le - te
        top, bot = [], []
        for i in range(n_chord + 1):
            u = i / n_chord
            x = le - chord * u
            h = 2.0 * thickness * chord * u * (1 - u)  # parabolic half thickness
            h = max(h, 0.002)
            if vertical:
                top.append(bm.verts.new((x, off + h, sp)))
                bot.append(bm.verts.new((x, off - h, sp)))
            else:
                top.append(bm.verts.new((x, sp, off + h)))
                bot.append(bm.verts.new((x, sp, off - h)))
        rows.append(top + list(reversed(bot[1:-1])))
    for a, b in zip(rows, rows[1:]):
        m = len(a)
        for i in range(m):
            j = (i + 1) % m
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    return finish_mesh(name, bm, material, coll, parent, smooth=True)


def cylinder(name, p0, p1, r0, r1, material, coll, n=16, parent=None, caps=True, smooth=True):
    p0, p1 = Vector(p0), Vector(p1)
    axis = (p1 - p0)
    L = axis.length
    rot = axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
    bm = bmesh.new()
    rings = []
    for (z, r) in ((0.0, r0), (L, r1)):
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            v = rot @ Vector((math.cos(a) * r, math.sin(a) * r, z))
            ring.append(bm.verts.new(p0 + v))
        rings.append(ring)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[1])
    return finish_mesh(name, bm, material, coll, parent, smooth)


def box(name, center, size, material, coll, parent=None, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if rot is not None:
            v.co = Euler(rot).to_matrix() @ v.co
        v.co += Vector(center)
    return finish_mesh(name, bm, material, coll, parent, smooth=False)


def disc(name, center, radius, normal, material, coll, n=32, parent=None, uv_full=True):
    """Flat textured disc (gauge face) whose UVs map the full texture square."""
    normal = Vector(normal).normalized()
    rot = normal.to_track_quat("Z", "Y").to_matrix()
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    ctr = bm.verts.new(Vector(center))
    ring = []
    for i in range(n):
        a = 2 * math.pi * i / n
        ring.append((bm.verts.new(Vector(center) + rot @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0))), a))
    for i in range(n):
        (v1, a1), (v2, a2) = ring[i], ring[(i + 1) % n]
        f = bm.faces.new((ctr, v1, v2))
        for l in f.loops:
            if l.vert is ctr:
                l[uv].uv = (0.5, 0.5)
            else:
                a = a1 if l.vert is v1 else a2
                l[uv].uv = (0.5 + 0.5 * math.cos(a), 0.5 + 0.5 * math.sin(a))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    me.materials.append(material)
    if parent is not None:
        set_parent(ob, parent)
    return ob


def quad(name, center, w, h, normal, up, material, coll, parent=None):
    """Textured rectangle facing `normal`, texture top toward `up`."""
    n = Vector(normal).normalized(); u = Vector(up).normalized()
    r = u.cross(n).normalized()
    c = Vector(center)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    vs = [bm.verts.new(c + r * sx * w / 2 + u * sy * h / 2) for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = bm.faces.new(vs)
    for l, (a, b) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        l[uv].uv = (a, b)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    me.materials.append(material)
    if parent is not None:
        set_parent(ob, parent)
    return ob


def mirror_y(ob, name, coll):
    """Duplicate a mesh object mirrored across the X-Z plane (left <-> right)."""
    me = ob.data.copy()
    me.transform(Matrix.Scale(-1, 4, (0, 1, 0)))
    me.flip_normals()
    o2 = bpy.data.objects.new(name, me)
    coll.objects.link(o2)
    return o2


# ----------------------------------------------------------------------------- animation
def animate(ob, arg, label, path, index, keys):
    """keys: {arg_value: property_value}. Creates action '<arg>_<label>'."""
    ob.animation_data_create()
    prop = getattr(ob, path)
    for av, val in sorted(keys.items()):
        prop[index] = val
        ob.keyframe_insert(data_path=path, index=index, frame=100 + av * 100)
    act = ob.animation_data.action
    act.name = "%d_%s" % (arg, label)
    # linear interpolation so the arg maps linearly to motion
    try:
        fcurves = act.fcurves
    except AttributeError:
        fcurves = [fc for layer in act.layers for strip in layer.strips
                   for bag in strip.channelbags for fc in bag.fcurves]
    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    return act


def animate_rot(ob, arg, label, axis, keys_deg):
    idx = "XYZ".index(axis)
    base = ob.rotation_euler[idx]
    return animate(ob, arg, label, "rotation_euler", idx,
                   {k: base + math.radians(v) for k, v in keys_deg.items()})


def animate_scale(ob, arg, label, keys):
    ob.animation_data_create()
    for av, s in sorted(keys.items()):
        ob.scale = s
        ob.keyframe_insert(data_path="scale", frame=100 + av * 100)
    act = ob.animation_data.action
    act.name = "%d_%s" % (arg, label)
    return act


def animate_loc(ob, arg, label, axis, keys):
    idx = "XYZ".index(axis)
    base = ob.location[idx]
    return animate(ob, arg, label, "location", idx, {k: base + v for k, v in keys.items()})


# ----------------------------------------------------------------------------- special objects
def make_collision_shell(ob):
    ob.EDMProps.SPECIAL_TYPE = "COLLISION_SHELL"
    ob.hide_render = True
    return ob


def make_connector(name, loc, coll, parent=None, rot=(0, 0, 0)):
    e = empty(name, loc, coll, parent, rot)
    e.EDMProps.SPECIAL_TYPE = "CONNECTOR"
    return e


# ----------------------------------------------------------------------------- export
def export_edm(path):
    bpy.ops.wm.save_mainfile()
    try:
        bpy.ops.edm.export(filepath=path)
    except RuntimeError as e:
        # The add-on tries to open ModelViewer after exporting; that step may fail headless.
        print("EDM post-export note:", str(e).splitlines()[-1])
    ok = os.path.exists(path)
    print("EDM_EXPORT", path, os.path.getsize(path) if ok else "MISSING")
    return ok


# ----------------------------------------------------------------------------- airfoil slices
def naca_half_thickness(u, tc):
    """NACA 4-digit half-thickness (closed trailing edge) as a fraction of chord."""
    u = max(0.0, min(1.0, u))
    return 5.0 * tc * (0.2969 * math.sqrt(u) - 0.1260 * u - 0.3516 * u * u + 0.2843 * u ** 3 - 0.1036 * u ** 4)


def airfoil_slice(name, stations, u0, u1, material, coll, tc=0.048, n=10, vertical=False, parent=None):
    """Closed solid for the chord band [u0, u1] of a lifting surface.
    stations: (span_pos, le_x, te_x, offset) along +Y (horizontal) or +Z (vertical).
    Thickness is defined on the FULL chord, so adjacent slices (slat / box / flap)
    share identical cut faces and fit together without gaps."""
    bm = bmesh.new()
    rings = []
    # u0 / u1 may be a constant or a per-station list (e.g. a hinge line at fixed x)
    U0 = u0 if isinstance(u0, (list, tuple)) else [u0] * len(stations)
    U1 = u1 if isinstance(u1, (list, tuple)) else [u1] * len(stations)
    for k, (sp, le, te, off) in enumerate(stations):
        # cosine spacing inside the band
        us = [U0[k] + (U1[k] - U0[k]) * (0.5 - 0.5 * math.cos(math.pi * i / n)) for i in range(n + 1)]
        chord = le - te
        top, bot = [], []
        for u in us:
            x = le - chord * u
            h = max(naca_half_thickness(u, tc) * chord, 0.0015)
            if vertical:
                top.append(bm.verts.new((x, off + h, sp)))
                bot.append(bm.verts.new((x, off - h, sp)))
            else:
                top.append(bm.verts.new((x, sp, off + h)))
                bot.append(bm.verts.new((x, sp, off - h)))
        rings.append(top + list(reversed(bot)))
    m = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(m):
            j = (i + 1) % m
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    return finish_mesh(name, bm, material, coll, parent, smooth=True)


def hinge(name, p0, p1, coll, parent=None):
    """Animation pivot on the hinge line p0 -> p1. Returns a child empty whose local Y axis
    is the hinge direction; animate its rotation_euler[1] (right-hand rule about p0->p1)."""
    p0, p1 = Vector(p0), Vector(p1)
    frame = bpy.data.objects.new(name + "_axis", None)
    frame.empty_display_size = 0.1
    coll.objects.link(frame)
    frame.location = (p0 + p1) / 2
    frame.rotation_mode = "QUATERNION"
    frame.rotation_quaternion = (p1 - p0).normalized().to_track_quat("Y", "Z")
    frame.rotation_mode = "XYZ"
    bpy.context.view_layer.update()
    if parent is not None:
        set_parent(frame, parent)
    piv = bpy.data.objects.new(name, None)
    piv.empty_display_size = 0.08
    coll.objects.link(piv)
    piv.parent = frame
    piv.location = (0, 0, 0)
    bpy.context.view_layer.update()
    return piv


def join(objs, name):
    """Join mesh objects into one (keeps the first object's parent)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]
