#!/usr/bin/env python3
"""The ground round the office (about 420 m each way): what's grass, what's a ploughed or bare dirt
field, what's under trees, the red clay court, what's paved; and where the trees really stand.

Reads satellite imagery (Esri World Imagery tiles, zoom 18, ~0.5 m a pixel; fetched into a cache
folder, never stored in the repo) and writes only what's derived from it:

    tools/data/ground_near.png      one pixel per 2 m (east right, north up), the class in the red channel:
                                    0 nothing known, 1 grass, 2 under trees, 3 dirt or field, 4 paved or built,
                                    5 red clay
    tools/data/ground_trees.json    tree crowns: [east, north, radius] in metres from the office pin

tools/office_city.py puts both in the city (assets/office/city.json), and OfficeCity lays the ground under
the near streets.

    python3 tools/office_ground.py [cache dir]       # needs numpy and pillow
"""
import json
import math
import os
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PIN = (31.389132, 74.2607402)
REACH = 420.0          # metres each way
CELL = 2.0             # metres a ground pixel
Z = 18
OUT_PNG = os.path.join(HERE, 'data', 'ground_near.png')
OUT_TREES = os.path.join(HERE, 'data', 'ground_trees.json')
URL = 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'


def tile_xy(lat, lon, z):
    n = 2 ** z
    return (lon + 180) / 360 * n, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n


def mosaic(cache):
    """The imagery round the pin, and metres a pixel."""
    os.makedirs(cache, exist_ok=True)
    xt, yt = tile_xy(*PIN, Z)
    mpp = 156543.03 * math.cos(math.radians(PIN[0])) / 2 ** Z
    r = REACH / mpp / 256 + 1
    xs = range(int(xt - r), int(xt + r) + 1)
    ys = range(int(yt - r), int(yt + r) + 1)

    def get(xy):
        x, y = xy
        p = os.path.join(cache, f'{Z}_{x}_{y}.jpg')
        if not os.path.exists(p):
            req = urllib.request.Request(URL.format(z=Z, x=x, y=y), headers={'User-Agent': 'bnb-office-ground/1.0'})
            with open(p, 'wb') as f:
                f.write(urllib.request.urlopen(req, timeout=30).read())
        return p

    with ThreadPoolExecutor(8) as ex:
        list(ex.map(get, [(x, y) for x in xs for y in ys]))
    im = Image.new('RGB', (len(xs) * 256, len(ys) * 256))
    for i, x in enumerate(xs):
        for j, y in enumerate(ys):
            im.paste(Image.open(os.path.join(cache, f'{Z}_{x}_{y}.jpg')), (i * 256, j * 256))
    pin_px = ((xt - xs[0]) * 256, (yt - ys[0]) * 256)
    return np.asarray(im).astype(np.float32), pin_px, mpp


def classify(a):
    """Per pixel: 1 grass, 2 tree, 3 dirt, 4 paved/built, 5 clay. The imagery leans green (even asphalt),
    so it goes by each colour's share of the brightness, not by how green it is."""
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    s = r + g + b + 1.0
    v = s / 3.0
    gc, rc = g / s, r / s
    sat = a.max(-1) - a.min(-1)
    bc = b / s
    c = np.full(r.shape, 4, np.uint8)                                  # asphalt, roofs, concrete
    c[(rc > 0.36) & (sat > 24) & (g - b > 14)] = 3                     # brown: dirt, ploughed fields
    c[(r - g > 12) & (g - b < 18) & (v > 85) & (sat > 22)] = 5         # red clay
    green = ((gc > 0.37) & (gc >= rc + 0.015) & (bc < 0.285)) | (gc > 0.42)
    c[green] = 1                                                       # grass (muted, dusty green too)
    # crowns: dark green and blotchy (leaves and their shadows); a mown field is smooth
    c[green & (v < 70) & (_local_std(v, 5) > 7.5)] = 2
    return c


def _local_std(v, k):
    """Standard deviation of v over (2k+1) squares round each pixel."""
    def box(x):
        p = np.pad(x, k + 1, mode='edge').cumsum(0).cumsum(1)
        n = 2 * k + 1
        return (p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n])[:x.shape[0], :x.shape[1]] / (n * n)
    m = box(v)
    return np.sqrt(np.maximum(box(v * v) - m * m, 0.0))


def block_mode(c, k):
    """Each k x k block: its commonest class."""
    h, w = c.shape[0] // k * k, c.shape[1] // k * k
    blocks = c[:h, :w].reshape(h // k, k, w // k, k).transpose(0, 2, 1, 3).reshape(h // k, w // k, k * k)
    counts = np.stack([(blocks == i).sum(-1) for i in range(6)], -1)
    return counts.argmax(-1).astype(np.uint8), counts / float(k * k)


def main():
    cache = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.expanduser('~'), '.cache', 'bnb-office-imagery')
    a, (px, py), mpp = mosaic(cache)
    # resample so a pixel is CELL / 4 metres, centred on the pin, REACH each way
    fine = CELL / 4.0
    size = int(2 * REACH / fine)
    scale = mpp / fine
    img = Image.fromarray(a.astype(np.uint8)).resize((int(a.shape[1] * scale), int(a.shape[0] * scale)), Image.BILINEAR)
    cx, cy = px * scale, py * scale
    img = img.crop((int(cx - size / 2), int(cy - size / 2), int(cx + size / 2), int(cy + size / 2)))
    c = classify(np.asarray(img).astype(np.float32))
    ground, frac = block_mode(c, 4)
    # tidy: a 3x3 majority pass
    pad = np.pad(ground, 1, mode='edge')
    stack = np.stack([pad[i:i + ground.shape[0], j:j + ground.shape[1]] for i in range(3) for j in range(3)], -1)
    counts = np.stack([(stack == i).sum(-1) for i in range(6)], -1)
    ground = counts.argmax(-1).astype(np.uint8)
    os.makedirs(os.path.dirname(OUT_PNG), exist_ok=True)
    out = np.zeros(ground.shape + (3,), np.uint8)
    out[..., 0] = ground
    Image.fromarray(out).save(OUT_PNG)
    # trees: in each 5 m square mostly under crowns, one tree (jittered), crowns grown with the cover round them
    tree = frac[..., 2]
    n = ground.shape[0]
    rng = np.random.default_rng(1102)
    trees = []
    step = 5.0
    k = int(step / CELL + 0.5)
    for i in range(0, n - k, k):
        for j in range(0, n - k, k):
            cover = tree[i:i + k, j:j + k].mean()
            if cover < 0.45:
                continue
            e = -REACH + (j + k / 2) * CELL + rng.uniform(-1.2, 1.2)
            nn = REACH - (i + k / 2) * CELL + rng.uniform(-1.2, 1.2)
            trees.append([round(e, 1), round(nn, 1), round(1.6 + cover * 1.6, 1)])
    with open(OUT_TREES, 'w') as f:
        json.dump({'reach': REACH, 'cell': CELL, 'trees': trees}, f, separators=(',', ':'))
    names = ['none', 'grass', 'trees', 'dirt', 'paved', 'clay']
    print('ground', ground.shape, {names[i]: int((ground == i).sum()) for i in range(6)}, 'trees', len(trees))


if __name__ == '__main__':
    main()
