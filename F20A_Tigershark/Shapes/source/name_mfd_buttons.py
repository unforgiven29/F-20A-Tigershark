# Numbers the separated DDI (MFD) bezel buttons of a cockpit .blend and writes them to mfd_buttons.blend,
# which build_native_cockpit.py appends to the cockpit.
#
#   python name_mfd_buttons.py <cockpit.blend>          (bpy module, or: blender -b -P name_mfd_buttons.py -- <cockpit.blend>)
#
# Input: mesh objects whose name starts with "MFDButton" (or already "BTN_DDI_"), in the cockpit frame
# (origin = pilot eye, +X forward, +Y left, +Z up). 20 per screen; the screen is picked by the sign of Y.
# Numbering per NTM 1F-20A-1 fig 1-63 (same as clickabledata.lua):
#   PB-1..5 left column bottom-to-top, PB-6..10 top row left-to-right,
#   PB-11..15 right column top-to-bottom, PB-16..20 bottom row right-to-left.
# Each button gets the name BTN_DDI_<L|R>_PB<nn>, its origin on the centre of its front face, scale applied.
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "mfd_buttons.blend")


def number_side(obs):
    """obs: the 20 buttons of one screen -> {pb_number: object}."""
    c = {o: sum((o.matrix_world @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices) for o in obs}
    ys = sorted(c[o].y for o in obs); zs = sorted(c[o].z for o in obs)
    ymid = (ys[0] + ys[-1]) / 2; zmid = (zs[0] + zs[-1]) / 2
    hy = (ys[-1] - ys[0]) / 2; hz = (zs[-1] - zs[0]) / 2
    left = [o for o in obs if c[o].y > ymid + 0.8 * hy]        # pilot's left is +Y
    right = [o for o in obs if c[o].y < ymid - 0.8 * hy]
    top = [o for o in obs if c[o].z > zmid + 0.8 * hz]
    bottom = [o for o in obs if c[o].z < zmid - 0.8 * hz]
    groups = (left, top, right, bottom)
    if any(len(g) != 5 for g in groups) or len(set().union(*map(set, groups))) != 20:
        sys.exit("expected 5 buttons per edge, got %s" % [len(g) for g in groups])
    pb = {}
    for n, o in enumerate(sorted(left, key=lambda o: c[o].z), 1):          # bottom -> top
        pb[n] = o
    for n, o in enumerate(sorted(top, key=lambda o: -c[o].y), 6):          # left -> right
        pb[n] = o
    for n, o in enumerate(sorted(right, key=lambda o: -c[o].z), 11):       # top -> bottom
        pb[n] = o
    for n, o in enumerate(sorted(bottom, key=lambda o: c[o].y), 16):       # right -> left
        pb[n] = o
    return pb


def origin_to_front(o):
    """Apply the object's transform, then put the origin on the centre of the pilot-facing (-X) face."""
    o.data.transform(o.matrix_world)
    o.matrix_world.identity()
    vs = [v.co.copy() for v in o.data.vertices]
    xf = min(v.x for v in vs)
    front = [v for v in vs if v.x < xf + 0.0002]
    p = Vector((xf, (min(v.y for v in front) + max(v.y for v in front)) / 2,
                (min(v.z for v in front) + max(v.z for v in front)) / 2))
    o.data.transform(__import__("mathutils").Matrix.Translation(-p))
    o.location = p


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    bpy.ops.wm.open_mainfile(filepath=args[0])
    btn = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(("MFDButton", "BTN_DDI_"))]
    if len(btn) != 40:
        sys.exit("expected 40 MFD buttons, found %d" % len(btn))
    for o in btn:
        o.name = "tmp_" + o.name                                          # free the target names first
    named = []
    for side, obs in (("L", [o for o in btn if o.matrix_world.translation.y + o.data.vertices[0].co.y > 0]),
                      ("R", [o for o in btn if o.matrix_world.translation.y + o.data.vertices[0].co.y <= 0])):
        if len(obs) != 20:
            sys.exit("expected 20 buttons on side %s, found %d" % (side, len(obs)))
        for n, o in sorted(number_side(obs).items()):
            old = o.name[4:]
            o.name = o.data.name = "BTN_DDI_%s_PB%02d" % (side, n)
            origin_to_front(o)
            print("%-14s <- %-14s at %s" % (o.name, old, tuple(round(v, 4) for v in o.location)))
            named.append(o)
    for o in named:
        o.parent = None
    bpy.data.libraries.write(OUT, set(named), fake_user=True, path_remap="ABSOLUTE")
    print("wrote", OUT)


main()
