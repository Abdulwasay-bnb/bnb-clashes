"""Draw the office's prayer mat textures (assets/textures/prayer/mat_*.png): a jaynamaz with a border,
a mihrab arch at the qibla end (left of the image = towards the qibla), a patterned field and fringes."""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter

W, H = 512, 300          # long side along the mat (towards the qibla)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "prayer")
STYLES = {
    "red": ((122, 22, 32), (196, 150, 82), (32, 48, 92), (232, 210, 160)),
    "green": ((18, 82, 56), (204, 170, 96), (120, 28, 36), (236, 220, 170)),
    "blue": ((26, 44, 104), (200, 160, 90), (130, 30, 40), (234, 214, 166)),
}


def draw(name, field, gold, accent, cream):
    im = Image.new("RGB", (W, H), field)
    d = ImageDraw.Draw(im)
    fr = 14                                  # fringe at both short ends
    for x in list(range(0, fr)) + list(range(W - fr, W)):
        for y in range(0, H, 6):
            d.line([(x, y), (x, y + 3)], fill=cream)
    x0, x1 = fr + 2, W - fr - 3
    # borders: gold, accent band with a little zigzag, gold
    d.rectangle([x0, 0, x1, H - 1], outline=gold, width=10)
    d.rectangle([x0 + 10, 10, x1 - 10, H - 11], fill=accent)
    for i in range(x0 + 14, x1 - 14, 16):
        for y0, s in ((14, 1), (H - 15, -1)):
            d.polygon([(i, y0), (i + 8, y0 + 8 * s), (i + 16, y0)], fill=gold)
    for j in range(14, H - 14, 16):
        for xx, s in ((x0 + 14, 1), (x1 - 14, -1)):
            d.polygon([(xx, j), (xx + 8 * s, j + 8), (xx, j + 16)], fill=gold)
    ix0, iy0, ix1, iy1 = x0 + 30, 30, x1 - 30, H - 31
    d.rectangle([ix0 - 4, iy0 - 4, ix1 + 4, iy1 + 4], outline=gold, width=4)
    d.rectangle([ix0, iy0, ix1, iy1], fill=field)
    # mihrab: a pointed arch whose tip points to the qibla (left)
    cy = H / 2
    base = ix0 + 170
    pts = [(base, iy0 + 8)]
    for t in range(0, 41):
        s_ = t / 40       # from the side of the arch to its tip on the centre line
        f = 0.6 * math.sqrt(1 - (1 - s_) ** 2) + 0.4 * s_      # curved sides that meet in a point
        pts.append((base - 156 * f, (iy0 + 8) + (cy - (iy0 + 8)) * s_))
    pts += [(x, 2 * cy - y) for x, y in reversed(pts[1:-1])]
    pts.append((base, iy1 - 8))
    d.polygon(pts, fill=accent, outline=gold)
    d.line(pts + [pts[0]], fill=gold, width=4)
    # a hanging lamp in the arch
    d.line([(ix0 + 40, cy), (ix0 + 70, cy)], fill=gold, width=2)
    d.ellipse([ix0 + 70, cy - 10, ix0 + 90, cy + 10], fill=gold)
    # field pattern: rows of small diamonds and rosettes
    for gx in range(base + 30, ix1 - 10, 34):
        for gy in range(iy0 + 16, iy1 - 8, 34):
            r = 7
            d.polygon([(gx, gy - r), (gx + r, gy), (gx, gy + r), (gx - r, gy)], fill=gold)
            d.ellipse([gx - 2, gy - 2, gx + 2, gy + 2], fill=accent)
    for gx in range(base + 47, ix1 - 20, 34):
        for gy in range(iy0 + 33, iy1 - 20, 34):
            d.ellipse([gx - 3, gy - 3, gx + 3, gy + 3], fill=cream)
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    # a little woven texture
    px = im.load()
    for y in range(H):
        for x in range(W):
            n = ((x * 7 + y * 13) % 5 - 2) * 3 + (6 if (x + y) % 4 == 0 else 0)
            r, g, b = px[x, y]
            px[x, y] = (max(0, min(255, r + n)), max(0, min(255, g + n)), max(0, min(255, b + n)))
    im.save(os.path.join(OUT, f"mat_{name}.png"))


for k, v in STYLES.items():
    draw(k, *v)
print("ok")
