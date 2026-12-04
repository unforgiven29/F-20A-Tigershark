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
import os
FONT_PATH = next((p for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", "C:/Windows/Fonts/consolab.ttf", "C:/Windows/Fonts/courbd.ttf") if os.path.exists(p)), "DejaVuSansMono-Bold.ttf")
UI_FONT = next((p for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf") if os.path.exists(p)), "DejaVuSans.ttf")
UI_BOLD = next((p for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf") if os.path.exists(p)), "DejaVuSans-Bold.ttf")
GREEN = (70, 255, 130)
if kind == "hud":
    FX0, FX1, FY0, FY1 = -82, 82, -82, 82              # HUD glass (mrad): PERIPH 0.38 x the +/-212 layout
    PAD = 20
    TXT_K = 5000.0                                     # DCS text calibration: stringdefs x ~5000 mrad
    colors = {"HUD_GREEN": GREEN}
else:
    FX0, FX1, FY0, FY1 = -1, 1, -1, 1
    PAD = {"ddi": 0.10, "rwr": 0.10, "panel": 0.08}[kind]
    TXT_K = 5.0                                        # DCS text calibration (x5)
    colors = {"MFD_GREEN": GREEN, "MFD_WHITE": GREEN, "MFD_YELLOW": GREEN,
              "MFD_SKY": (10, 45, 22), "MFD_GROUND": (4, 22, 10), "MFD_BG": (3, 10, 6), "MFD_DIM": (28, 120, 62),
              "MFD_RED": (255, 60, 50), "MFD_VID1": (12, 60, 28), "MFD_VID2": (30, 140, 66), "MFD_VID3": (70, 235, 120)}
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
vid = np.zeros((H, W), dtype=np.float32)               # sensor video (soft sprites, additive)
VID_RGB = np.array((80, 255, 130), dtype=np.float32)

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
    elif tok[0] == "SPRITE":
        lvl, rel = int(tok[4]), int(tok[3])
        x, y, w, h, a = map(float, tok[5:10])
        rot = float(tok[10]) if len(tok) > 10 else 0.0          # clockwise from "up" (PPI dots lie along their radial)
        cx, cy = tp(x, y)
        rx, ry = w / 2 * sx, h / 2 * sx
        rb = max(rx, ry)
        x0, x1 = max(0, int(cx - rb)), min(W, int(cx + rb) + 1)
        y0, y1 = max(0, int(cy - rb)), min(H, int(cy + rb) + 1)
        if x1 <= x0 or y1 <= y0:
            continue
        yy, xx = np.mgrid[y0:y1, x0:x1]
        pX, pY = xx + 0.5 - cx, -(yy + 0.5 - cy)                # display axes (y up), pixels
        c, s = np.cos(rot), np.sin(rot)
        dx, dy = (pX * c - pY * s) / rx, (pX * s + pY * c) / ry
        r2 = dx * dx + dy * dy
        g = np.exp(-r2 / (2 * 0.38 ** 2)) * (r2 <= 1) * a
        if rel == 2:
            g = g * (stencil[y0:y1, x0:x1] == lvl)
        vid[y0:y1, x0:x1] += g
        if ((g > 0.05) & ~inside[y0:y1, x0:x1]).any():
            outside.append((tok[2], 1))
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
# plain surround: these are offline previews of the symbology, not pictures of the cockpit hardware (the real
# bezels / buttons are the cockpit model's own geometry). Display face outlined so the fit check is visible.
d.rectangle([0, 0, W, H], fill=(22, 23, 24))
if kind == "hud":
    gx0, gy0, gx1, gy1 = R(FX0, FY0, FX1, FY1)
    d.rounded_rectangle([gx0, gy0, gx1, gy1], radius=int(15 * sx), fill=(26, 32, 34), outline=(60, 64, 66), width=SS)
elif kind == "rwr":
    d.ellipse(R(-1.0, -1.0, 1.0, 1.0), outline=(60, 64, 66), width=SS)
else:
    d.rectangle(R(FX0, FY0, FX1, FY1), outline=(60, 64, 66), width=SS)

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
comp = base.copy() + np.clip(vid / 1.6, 0, 1.0)[..., None] * VID_RGB * 0.9     # overlap ~1.6x at 2.2 spacing
comp[drawn_any] = 0.15 * comp[drawn_any] + 0.85 * symf[drawn_any]
comp = np.clip(comp + 0.55 * glow + 0.35 * glow2, 0, 255).astype(np.uint8)
img = Image.fromarray(comp).resize((W_OUT, int(H / SS)), Image.LANCZOS)

# ------------------------------------------------------------------ caption band
cap_h = 46
canvas = Image.new("RGB", (img.width, img.height + cap_h), (16, 17, 18))
canvas.paste(img, (0, 0))
d = ImageDraw.Draw(canvas)
status = ("offline preview - fits display" if not outside else "%d element(s) outside" % len(outside))
d.text((16, img.height + 12), title, fill=(232, 232, 228), font=ImageFont.truetype(UI_BOLD, 19))
col = (110, 220, 140) if not outside else (255, 95, 90)
d.text((img.width - 16, img.height + 14), status, fill=col, font=ImageFont.truetype(UI_FONT, 16), anchor="ra")
canvas.save(out, optimize=True)
for o in outside:
    print("OUTSIDE %-28s %d px" % o)
print(title + ": " + ("FITS IN FRAME" if not outside else "%d ELEMENT(S) OUTSIDE FRAME" % len(outside)))
sys.exit(1 if outside else 0)
