"""Contact sheet of all display renders: python3 contact_sheet.py <dir> <out.png>"""
import sys, os
from PIL import Image, ImageDraw, ImageFont
d, out = sys.argv[1], sys.argv[2]
order = ["hud_nav", "hud_aim9", "hud_gun", "hud_ccip", "hud_ss", "hud_va", "hud_bst", "rws", "tws", "vs", "stt", "warm", "off",
         "hsi", "sms", "sms_mav", "rwr", "rwr_test", "panel"]
files = [os.path.join(d, n + ".png") for n in order if os.path.exists(os.path.join(d, n + ".png"))]
ims = [Image.open(f) for f in files]
cols, tw = 4, 420
th = max(int(im.height * tw / im.width) for im in ims)
rows = (len(ims) + cols - 1) // cols
head = 70
sheet = Image.new("RGB", (cols * tw + (cols + 1) * 16, head + rows * (th + 16) + 16), (12, 13, 14))
dr = ImageDraw.Draw(sheet)
dr.text((16, 18), "F-20A Tigershark - cockpit displays (offline renders, NTM 1F-20A-1 symbology)", fill=(235, 235, 230),
        font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26))
for k, im in enumerate(ims):
    t = im.resize((tw, int(im.height * tw / im.width)), Image.LANCZOS)
    x = 16 + (k % cols) * (tw + 16); y = head + (k // cols) * (th + 16)
    sheet.paste(t, (x, y))
sheet.save(out, optimize=True)
