"""Rasterize Tools/sim/render_page.lua output with DCS-style stencil clipping, and check that every pixel
actually drawn lies inside the display frame.
usage: python3 raster.py <geom.txt> <out.png> <kind: hud|mfd> [title]
Clip relations (h_clip_relations): 0 none, 1 REWRITE_LEVEL (mask sets stencil = level), 2 COMPARE (draw where
stencil == level), 3 INCREASE_IF_LEVEL (stencil == level -> level + 1), 4 DECREASE_IF_LEVEL.
Text height: HUD (MILLYRADIANS) = stringdefs * 1000 mrad; MFD (FOV) = stringdefs display units.
Exit code 1 if anything drawn falls outside the frame."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
geom, out, kind = sys.argv[1], sys.argv[2], sys.argv[3]
title = sys.argv[4] if len(sys.argv) > 4 else ""
if kind == "hud":
    # F-20A HUD glass used for the fit check (mrad, origin = boresight), scaled from NTM 1F-20A-1 fig 1-30/1-69
    FX0, FX1, FY0, FY1 = -212, 212, -215, 215
    VX0, VX1, VY0, VY1 = -260, 260, -250, 250
    TXT_K = 1000.0
    colors = {"HUD_GREEN": (60, 255, 120)}
    bg = (8, 14, 10)
else:
    FX0, FX1, FY0, FY1 = -1, 1, -1, 1        # DDI face (PNT_*_CENTER/_DOWN/_RIGHT span -1..1)
    VX0, VX1, VY0, VY1 = -1.12, 1.12, -1.12, 1.12
    TXT_K = 1.0
    colors = {"MFD_GREEN": (60, 255, 120), "MFD_WHITE": (150, 255, 170), "MFD_YELLOW": (150, 255, 170),
              "MFD_SKY": (10, 45, 22), "MFD_GROUND": (4, 22, 10), "MFD_BG": (2, 8, 4), "MFD_DIM": (25, 110, 55),
              "MFD_RED": (255, 60, 50)}
    bg = (45, 45, 45)
W = 900
H = int(W * (VY1 - VY0) / (VX1 - VX0))
sx = W / (VX1 - VX0)
def tp(x, y): return ((x - VX0) * sx, (VY1 - y) * sx)
img = Image.new("RGB", (W, H), bg)
color = np.array(img)
stencil = np.zeros((H, W), dtype=np.int32)
fx0, fy0 = tp(FX0, FY1); fx1, fy1 = tp(FX1, FY0)
inside = np.zeros((H, W), dtype=bool)
inside[int(round(fy0)):int(round(fy1)) + 1, int(round(fx0)):int(round(fx1)) + 1] = True
FONT_PATH = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
outside = []
def coverage_poly(pts):
    m = Image.new("L", (W, H), 0)
    dd = ImageDraw.Draw(m)
    for i in range(0, len(pts) - 2, 3):
        dd.polygon([tp(*p) for p in pts[i:i + 3]], fill=255)
    return np.array(m) > 0
def coverage_text(txt, x0, ytop, h):
    m = Image.new("L", (W, H), 0)
    dd = ImageDraw.Draw(m)
    fpx = max(6, int(h * sx * 1.15))
    font = ImageFont.truetype(FONT_PATH, fpx)
    px, py = tp(x0, ytop)
    dd.multiline_text((px, py - fpx * 0.15), txt, fill=255, font=font, spacing=0)
    return np.array(m) > 0
def apply(name, cov, rel, lvl, rgb):
    global color, stencil
    if rel == 1:
        stencil[cov] = lvl; return
    if rel == 3:
        stencil[cov & (stencil == lvl)] = lvl + 1; return
    if rel == 4:
        stencil[cov & (stencil == lvl)] = lvl - 1; return
    drawn = cov & (stencil == lvl) if rel == 2 else cov
    if rgb is not None:
        color[drawn] = rgb
    if (drawn & ~inside).any():
        ys, xs = np.nonzero(drawn & ~inside)
        outside.append((name, len(xs)))
for line in open(geom):
    tok = line.split()
    if not tok or tok[0] == "BOUNDS": continue
    if tok[0] == "POLY":
        mat, name, rel, lvl = tok[1], tok[2], int(tok[3]), int(tok[4])
        v = list(map(float, tok[5:]))
        pts = [(v[i], v[i + 1]) for i in range(0, len(v), 2)]
        if not pts: continue
        cov = coverage_poly(pts)
        rgb = None if mat in ("HUD_CLEAR",) else colors.get(mat, (200, 200, 200))
        if mat == "MFD_BG" and rel == 1:
            stencil[cov] = lvl; color[cov] = colors["MFD_BG"]; continue
        apply(name, cov, rel, lvl, rgb)
    elif tok[0] == "TEXT":
        mat, name, rel, lvl, size, align, x, y = tok[1], tok[2], int(tok[3]), int(tok[4]), float(tok[5]), tok[6], float(tok[7]), float(tok[8])
        txt = " ".join(tok[9:]).replace("|", "\n")
        h = size * TXT_K
        nl = txt.count("\n") + 1
        w = 0.75 * h * max(1, max(len(s) for s in txt.split("\n")))
        x0 = x if align.startswith("Left") else (x - w if align.startswith("Right") else x - w / 2)
        ytop = y if align.endswith("Top") else (y + h * nl if align.endswith("Bottom") else y + h * nl / 2)
        cov = coverage_text(txt, x0, ytop, h)
        apply(name, cov, rel, lvl, (60, 255, 120))
img = Image.fromarray(color)
d = ImageDraw.Draw(img)
d.rectangle([tp(FX0, FY1), tp(FX1, FY0)], outline=(255, 60, 60), width=1)
canvas = Image.new("RGB", (W, H + 34), (20, 20, 20)); canvas.paste(img, (0, 0))
d = ImageDraw.Draw(canvas)
status = "FITS IN FRAME" if not outside else "%d ELEMENT(S) OUTSIDE FRAME" % len(outside)
d.text((8, H + 8), "%s  |  %s" % (title, status), fill=(255, 255, 255) if not outside else (255, 90, 90),
       font=ImageFont.truetype(FONT_PATH, 16))
canvas.save(out)
for o in outside:
    print("OUTSIDE %-28s %d px" % o)
print(title + ": " + status)
sys.exit(1 if outside else 0)
