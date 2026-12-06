"""Generates the DisplayLab app icon (macOS AppIcon.appiconset). Run: python3 scripts/make_icon.py"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "DisplayLab", "Resources", "Assets.xcassets", "AppIcon.appiconset")
S = 1024

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))

def gradient(w, h, top, bottom):
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(h - 1, 1)))
    return img

def mask_round(w, h, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    return m

icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
# Big Sur grid: 824 px body, centred, radius ~185
body, margin = 824, 100
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle([margin, margin + 14, margin + body, margin + body + 14], 185, fill=(0, 0, 0, 110))
icon.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(18)))
bg = gradient(body, body, (32, 38, 64, 255), (10, 12, 24, 255))
icon.paste(bg, (margin, margin), mask_round(body, body, 185))

# Monitor
mx0, my0, mw, mh = 190, 270, 644, 400
frame = gradient(mw, mh, (70, 76, 96, 255), (40, 44, 58, 255))
icon.paste(frame, (mx0, my0), mask_round(mw, mh, 34))
bez = 22
sw, sh = mw - 2 * bez, mh - 2 * bez
screen = gradient(sw, sh, (90, 120, 255, 255), (170, 70, 230, 255))
# Retina pixel grid on the right half, coarse grid on the left half
d = ImageDraw.Draw(screen)
for x in range(0, sw // 2, 40):
    d.line([(x, 0), (x, sh)], fill=(255, 255, 255, 60), width=3)
for y in range(0, sh, 40):
    d.line([(0, y), (sw // 2, y)], fill=(255, 255, 255, 60), width=3)
for x in range(sw // 2, sw, 14):
    d.line([(x, 0), (x, sh)], fill=(255, 255, 255, 40), width=1)
for y in range(0, sh, 14):
    d.line([(sw // 2, y), (sw, y)], fill=(255, 255, 255, 40), width=1)
d.line([(sw // 2, 0), (sw // 2, sh)], fill=(255, 255, 255, 200), width=4)
icon.paste(screen, (mx0 + bez, my0 + bez), mask_round(sw, sh, 16))

# Stand
dd = ImageDraw.Draw(icon)
dd.polygon([(462, my0 + mh), (562, my0 + mh), (585, 760), (439, 760)], fill=(58, 62, 80, 255))
dd.rounded_rectangle([360, 752, 664, 784], 14, fill=(80, 86, 108, 255))

# "2x" lens badge
cx, cy, r = 700, 640, 120
lens = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ld = ImageDraw.Draw(lens)
ld.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 235))
ld.ellipse([cx - r + 16, cy - r + 16, cx + r - 16, cy + r - 16], fill=(28, 32, 54, 255))
icon.alpha_composite(lens)
from PIL import ImageFont
font = None
for p in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]:
    if os.path.exists(p): font = ImageFont.truetype(p, 120)
txt = "2×"
tb = dd.textbbox((0, 0), txt, font=font)
dd.text((cx - (tb[2] - tb[0]) / 2 - tb[0], cy - (tb[3] - tb[1]) / 2 - tb[1]), txt, font=font, fill=(255, 255, 255, 255))

os.makedirs(OUT, exist_ok=True)
images = []
for pt in [16, 32, 128, 256, 512]:
    for scale in [1, 2]:
        px = pt * scale
        name = f"icon_{pt}x{pt}{'@2x' if scale == 2 else ''}.png"
        icon.resize((px, px), Image.LANCZOS).save(os.path.join(OUT, name))
        images.append({"idiom": "mac", "size": f"{pt}x{pt}", "scale": f"{scale}x", "filename": name})
json.dump({"images": images, "info": {"version": 1, "author": "xcode"}}, open(os.path.join(OUT, "Contents.json"), "w"), indent=2)
icon.save(os.path.join(os.path.dirname(__file__), "..", "docs", "icon.png"))
print("ok")
