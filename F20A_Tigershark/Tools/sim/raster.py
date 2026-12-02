"""Rasterize Tools/sim/render_page.lua output with DCS-style stencil clipping, check that every drawn pixel lies
inside the display frame, and produce a presentation image (3x supersampled, phosphor glow, hardware bezel).
usage: python3 raster.py <geom.txt> <out.png> <kind: hud|ddi|rwr|panel|mfd> [title]
Clip relations: 0 none, 1 REWRITE_LEVEL (mask), 2 COMPARE, 3 INCREASE_IF_LEVEL, 4 DECREASE_IF_LEVEL.
Text height: HUD (MILLYRADIANS) = stringdefs * 1000 mrad; DDI/RWR/panel (FOV) = stringdefs display units.
Exit code 1 if anything drawn falls outside the frame."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

geom, out, kind = sys.argv[1], sys.argv[2], sys.argv[3]
title = sys.argv[4] if len(sys.argv) > 4 else ""
if kind == "mfd":
    kind = "ddi"
FONT_PATH = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
UI_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
UI_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
GREEN = (70, 255, 130)
if kind == "hud":
    FX0, FX1, FY0, FY1 = -212, 212, -215, 215          # HUD glass (mrad, origin = boresight)
    PAD = 70
    TXT_K = 1000.0
    colors = {"HUD_GREEN": GREEN}
else:
    FX0, FX1, FY0, FY1 = -1, 1, -1, 1
    PAD = {"ddi": 0.42, "rwr": 0.30, "panel": 0.12}[kind]
    TXT_K = 1.0
    colors = {"MFD_GREEN": GREEN, "MFD_WHITE": (160, 255, 185), "MFD_YELLOW": (160, 255, 185),
              "MFD_SKY": (10, 45, 22), "MFD_GROUND": (4, 22, 10), "MFD_BG": (3, 10, 6), "MFD_DIM": (28, 120, 62),
              "MFD_RED": (255, 60, 50)}
VX0, VX1, VY0, VY1 = FX0 - PAD, FX1 + PAD, FY0 - PAD, FY1 + PAD
SS = 3                                                    # supersampling factor
W_OUT = 900
W = W_OUT * SS
H = int(W * (VY1 - VY0) / (VX1 - VX0))
sx = W / (VX1 - VX0)
def tp(x, y): return ((x - VX0) * sx, (VY1 - y) * sx)

# ------------------------------------------------------------------ symbology layer (with stencil clipping)
sym = np.zeros((H, W, 3), dtype=np.uint8)
drawn_any = np.zeros((H, W), dtype=bool)
stencil = np.zeros((H, W), dtype=np.int32)
fx0, fy0 = tp(FX0, FY1); fx1, fy1 = tp(FX1, FY0)
inside = np.zeros((H, W), dtype=bool)
inside[int(round(fy0)):int(round(fy1)) + 1, int(round(fx0)):int(round(fx1)) + 1] = True
outside = []
bg_mask = np.zeros((H, W), dtype=bool)

def cov_poly(pts):
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for i in range(0, len(pts) - 2, 3):
        d.polygon([tp(*p) for p in pts[i:i + 3]], fill=255)
    return np.array(m) > 0

def cov_text(txt, x0, ytop, h):
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    fpx = max(6, int(h * sx * 1.15))
    font = ImageFont.truetype(FONT_PATH, fpx)
    px, py = tp(x0, ytop)
    d.multiline_text((px, py - fpx * 0.15), txt, fill=255, font=font, spacing=0)
    return np.array(m) > 0

def apply(name, cov, rel, lvl, rgb):
    if rel == 1:
        stencil[cov] = lvl; return
    if rel == 3:
        stencil[cov & (stencil == lvl)] = lvl + 1; return
    if rel == 4:
        stencil[cov & (stencil == lvl)] = lvl - 1; return
    drawn = cov & (stencil == lvl) if rel == 2 else cov
    if rgb is not None:
        sym[drawn] = rgb
        drawn_any[drawn] = True
    if (drawn & ~inside).any():
        outside.append((name, int((drawn & ~inside).sum() / SS / SS)))

for line in open(geom):
    tok = line.split()
    if not tok or tok[0] == "BOUNDS":
        continue
    if tok[0] == "POLY":
        mat, name, rel, lvl = tok[1], tok[2], int(tok[3]), int(tok[4])
        v = list(map(float, tok[5:]))
        pts = [(v[i], v[i + 1]) for i in range(0, len(v), 2)]
        if not pts:
            continue
        cov = cov_poly(pts)
        if mat == "MFD_BG" and rel == 1:
            stencil[cov] = lvl; bg_mask |= cov; continue
        rgb = None if mat == "HUD_CLEAR" else colors.get(mat, (200, 200, 200))
        if mat in ("MFD_BG",):
            bg_mask |= cov; continue
        apply(name, cov, rel, lvl, rgb)
    elif tok[0] == "TEXT":
        mat, name, rel, lvl, size, align, x, y = tok[1], tok[2], int(tok[3]), int(tok[4]), float(tok[5]), tok[6], float(tok[7]), float(tok[8])
        txt = " ".join(tok[9:]).replace("|", "\n")
        h = size * TXT_K
        nl = txt.count("\n") + 1
        w = 0.75 * h * max(1, max(len(s) for s in txt.split("\n")))
        x0 = x if align.startswith("Left") else (x - w if align.startswith("Right") else x - w / 2)
        ytop = y if align.endswith("Top") else (y + h * nl if align.endswith("Bottom") else y + h * nl / 2)
        apply(name, cov_text(txt, x0, ytop, h), rel, lvl, GREEN)

# ------------------------------------------------------------------ hardware / background
img = Image.new("RGB", (W, H), (24, 26, 28))
d = ImageDraw.Draw(img)
def R(x0, y0, x1, y1): a = tp(x0, y1); b = tp(x1, y0); return [a[0], a[1], b[0], b[1]]
if kind == "ddi":
    # bezel: dark grey body, recessed CRT face, 5 pushbuttons per side, SYM/BRT/CONT legends, corner knobs
    d.rounded_rectangle(R(VX0 + 0.04, VY0 + 0.04, VX1 - 0.04, VY1 - 0.04), radius=int(0.08 * sx), fill=(46, 48, 50), outline=(70, 72, 75), width=SS * 2)
    d.rounded_rectangle(R(-1.06, -1.06, 1.06, 1.06), radius=int(0.10 * sx), fill=(12, 13, 14))
    pb = 0.135
    pos = [-0.62, -0.31, 0.0, 0.31, 0.62]
    btn = (58, 60, 63)
    for p in pos:
        for (cx, cy, w, h) in ((p, 1.24, pb, 0.10), (p, -1.24, pb, 0.10), (-1.24, p, 0.10, pb), (1.24, p, 0.10, pb)):
            d.rounded_rectangle(R(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), radius=int(0.015 * sx), fill=btn, outline=(90, 92, 95), width=SS)
    lf = ImageFont.truetype(UI_BOLD, int(0.055 * sx))
    for txt, x, y in (("SYM", 1.20, 1.30), ("BRT", 1.30, 1.18), ("CONT", -1.25, -1.30), ("BRT", 1.30, -1.30)):
        d.text(tp(x, y), txt, fill=(210, 210, 205), font=lf, anchor="mm")
    for cx, cy in ((-1.27, 1.27), (1.33, 1.05), (-1.27, -1.05), (1.33, -1.05)):
        d.ellipse(R(cx - 0.06, cy - 0.06, cx + 0.06, cy + 0.06), fill=(34, 35, 37), outline=(85, 87, 90), width=SS)
elif kind == "rwr":
    # round CRT in a square bezel with four screws and the INT knob (ALR-46 azimuth indicator)
    d.rounded_rectangle(R(VX0 + 0.03, VY0 + 0.03, VX1 - 0.03, VY1 - 0.03), radius=int(0.08 * sx), fill=(40, 42, 44), outline=(72, 74, 77), width=SS * 2)
    d.ellipse(R(-1.10, -1.10, 1.10, 1.10), fill=(20, 21, 22), outline=(80, 82, 85), width=SS * 2)
    for cx, cy in ((-1.13, 1.13), (1.13, 1.13), (-1.13, -1.13), (1.13, -1.13)):
        d.ellipse(R(cx - 0.065, cy - 0.065, cx + 0.065, cy + 0.065), fill=(30, 31, 32), outline=(95, 97, 100), width=SS)
        d.line([tp(cx - 0.045, cy - 0.045), tp(cx + 0.045, cy + 0.045)], fill=(95, 97, 100), width=SS)
    d.ellipse(R(-1.24, -1.22, -1.04, -1.02), fill=(160, 158, 150), outline=(90, 90, 88), width=SS)
    d.text(tp(-1.05, 1.22), "INT", fill=(215, 215, 210), font=ImageFont.truetype(UI_BOLD, int(0.075 * sx)), anchor="mm")
elif kind == "hud":
    # combiner glass with frame
    d.rectangle([0, 0, W, H], fill=(18, 22, 26))
    gx0, gy0, gx1, gy1 = R(FX0 - 8, FY0 - 8, FX1 + 8, FY1 + 8)
    d.rounded_rectangle([gx0, gy0, gx1, gy1], radius=int(46 * sx), fill=(30, 40, 44), outline=(70, 76, 80), width=SS * 3)
else:
    d.rectangle([0, 0, W, H], fill=(34, 36, 38))

base = np.array(img).astype(np.float32)
if kind in ("ddi", "rwr", "panel"):
    face = np.zeros((H, W), dtype=bool)
    if kind == "rwr":
        yy, xx = np.mgrid[0:H, 0:W]
        cx, cy = tp(0, 0)
        face = (xx - cx) ** 2 + (yy - cy) ** 2 <= (1.0 * sx) ** 2
    else:
        face[int(round(fy0)):int(round(fy1)), int(round(fx0)):int(round(fx1))] = True
    base[face] = np.array((3, 10, 6), dtype=np.float32)
# symbology with phosphor glow
symf = sym.astype(np.float32)
glow = np.array(Image.fromarray(sym).filter(ImageFilter.GaussianBlur(radius=3 * SS))).astype(np.float32)
glow2 = np.array(Image.fromarray(sym).filter(ImageFilter.GaussianBlur(radius=9 * SS))).astype(np.float32)
comp = base.copy()
comp[drawn_any] = 0.15 * comp[drawn_any] + 0.85 * symf[drawn_any]
comp = np.clip(comp + 0.55 * glow + 0.35 * glow2, 0, 255).astype(np.uint8)
img = Image.fromarray(comp).resize((W_OUT, int(H / SS)), Image.LANCZOS)

# ------------------------------------------------------------------ caption band
cap_h = 46
canvas = Image.new("RGB", (img.width, img.height + cap_h), (16, 17, 18))
canvas.paste(img, (0, 0))
d = ImageDraw.Draw(canvas)
status = "fits display" if not outside else "%d element(s) outside" % len(outside)
d.text((16, img.height + 12), title, fill=(232, 232, 228), font=ImageFont.truetype(UI_BOLD, 19))
col = (110, 220, 140) if not outside else (255, 95, 90)
d.text((img.width - 16, img.height + 14), status, fill=col, font=ImageFont.truetype(UI_FONT, 16), anchor="ra")
canvas.save(out, optimize=True)
for o in outside:
    print("OUTSIDE %-28s %d px" % o)
print(title + ": " + ("FITS IN FRAME" if not outside else "%d ELEMENT(S) OUTSIDE FRAME" % len(outside)))
sys.exit(1 if outside else 0)
