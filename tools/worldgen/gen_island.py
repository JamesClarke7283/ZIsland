#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Generates everything the island baker needs.  Requires numpy, scipy and pillow.

    python gen_island.py [preview.png]

Writes tools/worldgen/out/{height.bin, splat.png, grass.png, noise.png, minimap.png, layout.json}.
Then run tools/bake_island.gd in Godot (see README) to turn it into scenes/world/island_geometry.scn."""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import island_shape as S, layout as LA, preview

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
os.makedirs(OUT, exist_ok=True)
h, sd, cl, le, st = S.build_height()
# the game mesh uses every second sample, so place things on that surface
h2 = h[::2, ::2].astype(np.float32)
hs = ndi.zoom(h2, (513 / 257, 513 / 257), order=1, grid_mode=False)
sp = S.paint(h)
L = LA.Layout(hs)
for f in (LA.home, LA.beach, LA.town, LA.gas, LA.farm, LA.harbour, LA.graveyard, LA.army, LA.camp, LA.wreck, LA.ufo, LA.lighthouse, LA.ruins, LA.moai, LA.lake, LA.volcano, LA.roadside):
    f(L)
stats = LA.foliage(L, sd, cl, le, st, sp)
stats["weeded out"] = LA.moving_out(L)
multi = LA.finish(L)
h2.tofile(os.path.join(OUT, "height.bin"))
Image.fromarray((np.clip(sp, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "splat.png"))


def tile(sig, seed, m=256):
    n = ndi.gaussian_filter(np.random.default_rng(seed).normal(size=(m, m)), sig, mode="wrap")
    r = np.argsort(np.argsort(n.ravel())).reshape(m, m) / (m * m - 1.0)      # flat histogram: thresholds are predictable
    return (r * 255).astype(np.uint8)


Image.fromarray(np.stack([tile(9, 1), tile(3.2, 2), tile(1.1, 3)], -1), "RGB").save(os.path.join(OUT, "noise.png"))
Image.fromarray((L.mask[:512, :512] * 255).astype(np.uint8), "L").save(os.path.join(OUT, "grass.png"))
json.dump(dict(static=L.static, yard=L.yard, multi=multi, mark=L.mark), open(os.path.join(OUT, "layout.json"), "w"), separators=(",", ":"))
img = preview.ground_image(h, sp, 1024)
img.save(os.path.join(OUT, "minimap.png"))
print("scatter:", stats)
print("static props:", len(L.static), " plants:", sum(map(len, multi.values())), " loot:", len(L.mark["loot"]), " lights:", len(L.mark["lights"]))
if len(sys.argv) > 1:
    k = 2.0
    img = img.resize((int(512 * k * 1.5), int(512 * k * 1.5)), Image.LANCZOS)
    k = img.width / 512
    d = ImageDraw.Draw(img)
    T = lambda x, z: ((x + 256) * k, (z + 256) * k)
    for a, v in multi.items():
        n = a.split("/")[1]
        big = n.startswith(("tree", "palm", "banana"))
        for x, y, z, r, sc, cr, cg, cb, hu in v:
            px, pz = T(x, z)
            q = (1.5 * sc if big else .5 * sc) * k * (.55 if "pine" in n else .8)
            col = (int(cr * 200), int(cg * 200), int(cb * 200)) if big or "bush" in n else (255, 120, 180) if "flower" in n else (140, 130, 160) if "rock" in n else (70, 140, 60)
            d.ellipse((px - q, pz - q, px + q, pz + q), fill=col, outline=(20, 60, 30) if big else None)
    import math
    for x, z, hx, hz, r in L.foot:
        t = math.radians(r)
        pts = [T(x + i * hx * math.cos(t) + j * hz * math.sin(t), z - i * hx * math.sin(t) + j * hz * math.cos(t)) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        d.polygon(pts, outline=(180, 20, 40))
    for v in L.mark["loot"]:
        px, pz = T(v[0], v[2]); d.rectangle((px - 4, pz - 4, px + 4, pz + 4), fill=(90, 80, 240))
    for v in L.mark["vending"]:
        px, pz = T(v[0], v[2]); d.rectangle((px - 4, pz - 4, px + 4, pz + 4), fill=(240, 80, 200))
    img.crop(tuple(int(q * k) for q in (80, 70, 440, 430))).save(sys.argv[1])
