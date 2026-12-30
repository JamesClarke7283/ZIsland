# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland construction kit and landmark buildings.  Front faces +Y, Z up, metres.

Kit pieces live on a 3 m grid: walls are centred on their edge, floors/stairs on their cell.
"""
import numpy as np, math
from zkit import *

W1, W2, W3 = hexc("#d9954f"), hexc("#c27f3d"), hexc("#e6a862")
WD, WDD = hexc("#8f5a30"), hexc("#6b4024")
ST = [hexc("#b9b4cf"), hexc("#a6a0c0"), hexc("#c9c5da"), hexc("#9a93b5")]
MORT = hexc("#6f6888")
MT, MTD, MTL = hexc("#8fa3b8"), hexc("#5d6f86"), hexc("#b4c4d4")
YEL, BLK, WHT = hexc("#ffc93a"), hexc("#2d2840"), hexc("#fdf8ec")
NAIL = hexc("#5a5570")
G = 3.0


def ship(M, path, ao_dist=.9, floor=-.01, parts=None, strength=.95, rays=26, empties=None):
    """Build the model (split by tag), add colliders, export."""
    c = collection(M.name)
    full = M.pieces
    for t in sorted({p['tag'] for p in full}):
        org = (parts or {}).get(t, (0, 0, 0))
        ob = M.build([p for p in full if p['tag'] == t], t or M.name, ao_dist=ao_dist, ao_strength=strength, rays=rays, floor=floor, col=c, origin=org)
        ob.location = org
        print(M.name, t, tris(ob))
    M.build_colliders(c)
    for n, loc in (empties or {}).items():
        o = bpy.data.objects.new(n, None)
        o.location = loc
        c.objects.link(o)
    export(c, path + "/" + M.name)
    return c


def nail(M, x, y, z, front=1, r=.022):
    M.ball((r, r * .5, r), (x, y, z), col=NAIL, seg=6, rings=3)


def jitter(rs, c, a=.07):
    return np.clip(np.asarray(c) * (1 + (rs.rand() - .5) * 2 * a), 0, 1)


# ------------------------------------------------------------------ modular walls
def _planks(M, rs, x0, x1, z0, z1, n, t=.10, cols=(W1, W2, W3)):
    """Vertical boards, each a little different."""
    if x1 - x0 < .05 or z1 - z0 < .05:
        return
    ws = .8 + rs.rand(n) * .4
    ws = ws / ws.sum() * (x1 - x0)
    x = x0
    for i, w in enumerate(ws):
        M.box((w - .018, t + rs.rand() * .025, z1 - z0 + (rs.rand() - .5) * .03), (x + w / 2, (rs.rand() - .5) * .015, (z0 + z1) / 2), (0, (rs.rand() - .5) * .9, 0),
              jitter(rs, cols[rs.randint(len(cols))]), .020, seg=1)
        x += w


def _stones(M, rs, x0, x1, z0, z1, rows, t=.24):
    if x1 - x0 < .08 or z1 - z0 < .08:
        return
    M.box((x1 - x0 - .02, t - .07, z1 - z0 - .02), ((x0 + x1) / 2, 0, (z0 + z1) / 2), col=MORT, bevel=0, flat=True)
    h = (z1 - z0) / rows
    for r in range(rows):
        n = max(1, int(round((x1 - x0) / .62)) - (r % 2 if (x1 - x0) > 1.2 else 0))
        ws = .75 + rs.rand(n) * .5
        ws = ws / ws.sum() * (x1 - x0)
        x = x0
        for w in ws:
            M.box((w - .035, t + rs.rand() * .04, h - .035), (x + w / 2, 0, z0 + h * (r + .5)), (0, (rs.rand() - .5) * 1.6, 0), jitter(rs, ST[rs.randint(4)], .05), .045, seg=1)
            x += w


def _metal(M, rs, x0, x1, z0, z1, t=.14, stripe=False):
    if x1 - x0 < .08 or z1 - z0 < .08:
        return
    M.box((x1 - x0 - .01, t, z1 - z0 - .01), ((x0 + x1) / 2, 0, (z0 + z1) / 2), col=MT, bevel=.02, seg=1)
    n = max(1, int((x1 - x0) / .33))
    for i in range(n):
        x = x0 + (i + .5) * (x1 - x0) / n
        M.box((.12, t + .07, z1 - z0 - .10), (x, 0, (z0 + z1) / 2), col=jitter(rs, MTL, .04), bevel=.028, seg=1)
    for z in (z0 + .06, z1 - .06):
        M.box((x1 - x0, t + .09, .10), ((x0 + x1) / 2, 0, z), col=MTD, bevel=.02, seg=1)
        for i in range(n + 1):
            x = x0 + .06 + i * (x1 - x0 - .12) / n
            for sd in (1, -1):
                nail(M, x, (t + .09) / 2 * sd, z, r=.026)


FILL = {"wood": lambda M, rs, a, b, c, d: _planks(M, rs, a, b, c, d, max(1, int(round((b - a) / .42)))),
        "stone": lambda M, rs, a, b, c, d: _stones(M, rs, a, b, c, d, max(1, int(round((d - c) / .43)))),
        "metal": _metal}
TRIM = {"wood": (WD, WDD), "stone": (hexc("#857e9f"), hexc("#6d6687")), "metal": (MTD, hexc("#44546a"))}


def _frame(M, tier, w=G, h=G, t=.20):
    a, b = TRIM[tier]
    M.box((w, t, .16), (0, 0, .08), col=a, bevel=.025, seg=1)
    M.box((w, t, .16), (0, 0, h - .08), col=a, bevel=.025, seg=1)
    for sd in (1, -1):
        M.box((.13, t + .015, h), ((w / 2 - .065) * sd, 0, h / 2), col=b, bevel=.025, seg=1)


def wall(tier):
    M, rs = Model("wall_" + tier), np.random.RandomState(3)
    M.aomin = .62
    FILL[tier](M, rs, -1.40, 1.40, .10, 2.90)
    _frame(M, tier)
    if tier == "wood":
        M.box((.20, .05, 3.05), (0, -.085, 1.5), (0, 38, 0), WD, .018, seg=1)
        M.box((2.6, .05, .17), (0, .080, 1.50), (0, 0, 0), WD, .018, seg=1)
        for x in (-1.1, -.55, 0, .55, 1.1):
            nail(M, x, .108, 1.5)
    if tier == "metal":
        M.box((1.0, .035, .42), (0, .115, 1.65), col=YEL, bevel=.008, seg=1)
        for i in range(4):
            M.box((.11, .037, .44), (-.36 + i * .24, .116, 1.65), (0, 28, 0), BLK, .002, seg=1)
    return ship(M, "kit")


def window(tier):
    M, rs = Model("window_" + tier), np.random.RandomState(5)
    M.aomin = .62
    F = FILL[tier]
    a, b = TRIM[tier]
    F(M, rs, -1.40, 1.40, .10, 1.0)
    F(M, rs, -1.40, 1.40, 2.15, 2.90)
    F(M, rs, -1.40, -.70, 1.0, 2.15)
    F(M, rs, .70, 1.40, 1.0, 2.15)
    _frame(M, tier)
    for z in (1.0, 2.15):
        M.box((1.62, .30, .12), (0, 0, z), col=WHT if tier == "wood" else b, bevel=.025, seg=1)
    M.box((1.76, .40, .075), (0, .0, .985), col=WHT if tier == "wood" else a, bevel=.02, seg=1)
    for sd in (1, -1):
        M.box((.12, .28, 1.15), (.72 * sd, 0, 1.575), col=WHT if tier == "wood" else b, bevel=.025, seg=1)
    return ship(M, "kit")


def door(tier):
    M, rs = Model("door_" + tier), np.random.RandomState(7)
    M.aomin = .62
    F = FILL[tier]
    a, b = TRIM[tier]
    F(M, rs, -1.40, -.72, .10, 2.45)
    F(M, rs, .72, 1.40, .10, 2.45)
    F(M, rs, -1.40, 1.40, 2.45, 2.90)
    M.box((G, .20, .16), (0, 0, 2.92), col=a, bevel=.025, seg=1)
    for sd in (1, -1):
        M.box((.13, .215, G), (1.435 * sd, 0, 1.5), col=b, bevel=.025, seg=1)
        M.box((.13, .30, 2.45), (.72 * sd, 0, 1.225), col=WHT if tier == "wood" else b, bevel=.025, seg=1)
        M.box((.72, .20, .14), (1.08 * sd, 0, .07), col=a, bevel=.02, seg=1)
    M.box((1.66, .30, .14), (0, 0, 2.46), col=WHT if tier == "wood" else b, bevel=.025, seg=1)
    # the leaf: hinge on the left edge
    if tier == "wood":
        for i in range(4):
            M.box((.315, .085, 2.32), (-.49 + i * .327, 0, 1.19), col=jitter(rs, hexc("#e2574c"), .06), bevel=.018, seg=1, tag="leaf")
        for z in (.45, 1.93):
            M.box((1.28, .13, .18), (0, 0, z), col=hexc("#a83a3a"), bevel=.018, seg=1, tag="leaf")
        M.box((.17, .125, 1.75), (0, 0, 1.19), (0, 38, 0), hexc("#a83a3a"), .018, seg=1, tag="leaf")
    elif tier == "stone":
        for i in range(4):
            M.box((.315, .11, 2.32), (-.49 + i * .327, 0, 1.19), col=jitter(rs, WD, .06), bevel=.018, seg=1, tag="leaf")
        for z in (.40, 1.19, 1.98):
            M.box((1.30, .15, .13), (0, 0, z), col=NAIL, bevel=.018, seg=1, tag="leaf")
            for x in (-.5, -.17, .17, .5):
                nail(M, x, .078, z, r=.03)
                M.pieces[-1]['tag'] = "leaf"
    else:
        M.box((1.29, .13, 2.32), (0, 0, 1.19), col=MT, bevel=.03, seg=1, tag="leaf")
        for z in (.62, 1.70):
            M.box((1.06, .17, .88), (0, 0, z), col=MTL, bevel=.04, seg=1, tag="leaf")
        M.lathe([(.12, -.10), (.16, -.10), (.16, .10), (.12, .10)], (0, 0, 1.19), (90, 0, 0), YEL, seg=12, tag="leaf")
    for sd in (1, -1):
        M.ball(.062, (.50, .095 * sd, 1.16), col=YEL, seg=8, rings=5, tag="leaf")
    return ship(M, "kit", parts={"leaf": (-.655, 0, 0)})


def fence(tier):
    M, rs = Model("fence_" + tier), np.random.RandomState(9)
    if tier == "wood":
        for i in range(7):
            x = -1.29 + i * .43
            M.prism([(-.0, .0)] * 0 or [(-.13, .02), (.13, .02), (.13, .95), (0, 1.14), (-.13, .95)], .075, (x, 0, 0), (0, (rs.rand() - .5) * 3, 90), jitter(rs, WHT, .04), .015, seg=1)
        for z in (.34, .78):
            M.box((G, .06, .12), (0, -.062, z), col=hexc("#e8dcc8"), bevel=.015, seg=1)
    elif tier == "stone":
        _stones(M, rs, -1.5, 1.5, 0, .95, 2, .30)
        M.box((G + .02, .42, .14), (0, 0, 1.02), col=ST[2], bevel=.035, seg=1)
    else:
        for x in (-1.42, 0, 1.42):
            M.box((.12, .12, 1.10), (x, 0, .55), col=MTD, bevel=.02, seg=1)
        for z in (.30, .62, .94):
            M.box((G, .07, .13), (0, 0, z), col=MTL if z != .62 else YEL, bevel=.02, seg=1)
        M.tube([(-1.45 + i * .097, math.cos(i * 1.9) * .11, 1.13 + math.sin(i * 1.9) * .11) for i in range(31)], .013, NAIL, seg=4, caps=False)
    return ship(M, "kit")


def floor(tier):
    M, rs = Model("floor_" + tier), np.random.RandomState(11)
    if tier == "wood":
        for i in range(8):
            M.box((G - .015, .36, .11), (0, -1.3125 + i * .375, -.055), col=jitter(rs, [W1, W2, W3][rs.randint(3)], .05), bevel=.014, seg=1)
        for x in (-1.38, 0, 1.38):
            M.box((.16, G, .12), (x, 0, -.16), col=WD, bevel=.015, seg=1)
    elif tier == "stone":
        M.box((G, G, .16), (0, 0, -.12), col=MORT, bevel=0, flat=True)
        for i in range(3):
            for j in range(3):
                M.box((.965, .965, .13), (i - 1, j - 1, -.065), (0, 0, 0), jitter(rs, ST[rs.randint(4)], .04), .035, seg=1)
    else:
        M.box((G - .01, G - .01, .16), (0, 0, -.10), col=MTD, bevel=.02, seg=1)
        for i in range(2):
            for j in range(2):
                M.box((1.46, 1.46, .06), (i * 1.5 - .75, j * 1.5 - .75, -.022), col=jitter(rs, MT, .05), bevel=.018, seg=1)
                for a in (-1, 1):
                    for b in (-1, 1):
                        M.ball((.03, .03, .014), (i * 1.5 - .75 + a * .64, j * 1.5 - .75 + b * .64, .008), col=NAIL, seg=6, rings=3)
    return ship(M, "kit")


def stairs(tier):
    """Rises 3 m along +Y across one cell."""
    M, rs = Model("stairs_" + tier), np.random.RandomState(13)
    a, b = TRIM[tier]
    top = {"wood": [W1, W2, W3], "stone": ST, "metal": [MT, MTL]}[tier]
    n = 10
    for i in range(n):
        y, z = -1.5 + (i + .5) * G / n, (i + 1) * G / n
        M.box((2.80, G / n + .05, .085), (0, y, z - .042), col=jitter(rs, top[rs.randint(len(top))], .05), bevel=.018, seg=1)
        M.box((2.62, .05, G / n - .03), (0, y - G / n * .42, z - G / n * .55), col=b, bevel=.008, seg=1)
    for sd in (1, -1):
        M.prism([(-1.5, 0), (-1.5, .22), (1.42, 3.0), (1.5, 3.0), (1.5, 2.62), (-1.18, 0)], .11, (1.42 * sd, 0, 0), col=a, bevel=.02, seg=1)
        M.box((.14, .14, 2.65), (1.42 * sd, 1.40, 1.32), col=b, bevel=.02, seg=1)
    return ship(M, "kit")


def plank():
    """One barricade board with bent nails."""
    M, rs = Model("plank"), np.random.RandomState(1)
    M.box((1.92, .065, .235), col=W2, bevel=.022, seg=1)
    for y in (.006,):
        M.box((1.50, .070, .012), (.08, y, .045), (0, 1.0, 0), WD, .002, seg=1)
        M.box((1.10, .070, .012), (-.15, y, -.05), (0, -1.2, 0), WD, .002, seg=1)
    for x in (-.86, .86):
        for z in (-.055, .055):
            M.ball((.030, .020, .030), (x, .036, z), col=NAIL, seg=6, rings=3)
    return ship(M, "kit", ao_dist=.2, floor=None)


def spikes():
    M, rs = Model("spikes"), np.random.RandomState(4)
    for y in (-.52, .52):
        M.cyl(.095, 1.46, (0, y, .10), (0, 90, 0), WD, seg=9, bevel=.02)
    for x in (-.50, .50):
        M.cyl(.080, 1.40, (x, 0, .19), (90, 0, 0), WDD, seg=9, bevel=.02)
    for i in range(3):
        for j in range(3):
            x, y = (i - 1) * .46, (j - 1) * .46
            tx, ty = (rs.rand() - .5) * 30, (rs.rand() - .5) * 30
            k = len(M.pieces)
            M.lathe([(.062, -.05), (.066, .30), (.066, .46), (0, .82)], (0, 0, 0), (0, 0, 0), jitter(rs, W1, .06), seg=7)
            M.lathe([(.0665, .455), (.046, .565), (0, .825)], col=hexc("#f7d9a6"), seg=7)
            if rs.rand() < .4:
                M.lathe([(.045, .575), (.022, .70), (0, .832)], col=hexc("#d81e3e"), seg=7)
            M.xform(M.since(k), rot=(tx, ty, 0))
            M.xform(M.since(k), loc=(x, y, .10))
    return ship(M, "kit", ao_dist=.5)


def wire():
    M = Model("wire")
    for x in (-1.40, 0, 1.40):
        for a in (-26, 26):
            M.box((.09, .09, 1.20), (x, 0, .50), (a, 0, 0), WD, .02, seg=1)
    n = 78
    M.tube([(-1.42 + 2.84 * i / n, math.cos(i * .80) * .30, .52 + math.sin(i * .80) * .30) for i in range(n + 1)], .016, MTL, seg=4, caps=False)
    for i in range(0, n, 3):
        c = np.array([-1.42 + 2.84 * i / n, math.cos(i * .80) * .30, .52 + math.sin(i * .80) * .30])
        d = np.array([.055, .03 * (-1) ** i, .05])
        M.tube([c - d, c + d], [.012, .004], NAIL, seg=4)
    return ship(M, "kit", ao_dist=.4)


def turret():
    """Sentry gun bolted together from a bin, a desk fan and optimism."""
    M = Model("turret")
    TQ = hexc("#38b6a6")
    for i in range(3):
        a = math.radians(120 * i + 90)
        M.tube([(math.cos(a) * .10, math.sin(a) * .10, .58), (math.cos(a) * .42, math.sin(a) * .42, .08)], [.050, .038], MTD, seg=7)
        M.cyl(.105, .07, (math.cos(a) * .44, math.sin(a) * .44, .035), col=BLK, seg=9, bevel=.02)
    M.lathe([(0, .46), (.17, .46), (.20, .50), (.20, .60), (.13, .68), (.10, .76), (0, .76)], col=YEL, seg=14)
    M.tube([(0, 0, .53), (0, 0, .57)], .206, BLK, seg=14, caps=False)
    h = "head"
    M.box((.42, .46, .34), (0, -.02, .98), col=TQ, bevel=.075, tag=h)
    M.box((.46, .16, .20), (0, -.13, .98), col=YEL, bevel=.04, seg=1, tag=h)
    M.cyl(.105, .07, (0, .215, 1.02), (-90, 0, 0), BLK, seg=14, bevel=.02, tag=h)
    M.cyl(.075, .02, (0, .252, 1.02), (-90, 0, 0), hexc("#ff4a5e"), seg=12, bevel=.004, glow=.9, tag=h)
    M.box((.30, .05, .055), (0, .235, 1.135), (0, 7, 0), BLK, .015, seg=1, tag=h)
    for sd in (1, -1):
        M.cyl(.052, .50, (.155 * sd, .33, .90), (-90, 0, 0), MTL, seg=10, bevel=.01, tag=h)
        M.cyl(.068, .10, (.155 * sd, .56, .90), (-90, 0, 0), BLK, seg=10, bevel=.015, tag=h)
        M.cyl(.036, .012, (.155 * sd, .613, .90), (-90, 0, 0), hexc("#14101f"), seg=8, bevel=0, tag=h)
        M.cyl(.10, .11, (.262 * sd, -.02, .95), (0, 90, 0), MTD, seg=11, bevel=.02, tag=h)
    M.box((.20, .22, .22), (.0, -.27, 1.06), col=hexc("#6f8f4a"), bevel=.03, seg=1, tag=h)
    M.tube([(.10, -.08, 1.14), (.12, -.10, 1.40)], [.012, .008], BLK, seg=5, tag=h)
    M.ball(.030, (.12, -.10, 1.42), col=hexc("#ff4a5e"), seg=7, rings=5, glow=.9, tag=h)
    return ship(M, "kit", ao_dist=.4, parts={h: (0, 0, .78)}, empties={"muzzle": (0, .62, .90)})


def torch():
    M = Model("torch")
    M.lathe([(0, 0), (.055, 0), (.050, .5), (.060, .52), (.050, .54), (.046, 1.05), (.056, 1.07), (.046, 1.09), (.044, 1.62)], col=hexc("#d9a85a"), seg=9)
    M.lathe([(.05, 1.58), (.075, 1.60), (.150, 1.86), (.140, 1.90), (.118, 1.90), (.10, 1.80), (0, 1.78)], col=WD, seg=11)
    for i in range(7):
        a = i * 2 * math.pi / 7
        M.tube([(math.cos(a) * .070, math.sin(a) * .070, 1.60), (math.cos(a) * .152, math.sin(a) * .152, 1.90)], .016, W3, seg=5)
    M.tube([(0, 0, 1.66), (0, 0, 1.69)], .098, hexc("#e2574c"), seg=11, caps=False)
    M.lathe([(0, 0), (.095, .05), (.115, .13), (.080, .25), (.030, .36), (0, .44)], (0, 0, 1.80), col=hexc("#ff8a1e"), seg=9, glow=1.0, tag="flame")
    M.lathe([(0, 0), (.055, .04), (.068, .10), (.045, .19), (0, .29)], (0, .0, 1.82), col=hexc("#ffe25a"), seg=8, glow=1.0, tag="flame")
    M.xform([M.pieces[-1]], loc=(0, .055, 0))
    return ship(M, "kit", ao_dist=.3, parts={"flame": (0, 0, 1.80)})


def mine():
    M = Model("mine")
    M.lathe([(0, 0), (.24, 0), (.27, .03), (.25, .085), (.17, .115), (0, .12)], col=hexc("#5fae4a"), seg=16)
    M.tube([(0, 0, .035), (0, 0, .060)], .268, YEL, seg=16, caps=False)
    M.lathe([(.085, .11), (.095, .12), (.09, .15), (.06, .165), (0, .17)], col=hexc("#ff3b4e"), seg=11, glow=.7)
    for i in range(6):
        a = math.radians(60 * i)
        M.ball((.022, .022, .018), (math.cos(a) * .185, math.sin(a) * .185, .110), col=NAIL, seg=6, rings=3)
    return ship(M, "kit", ao_dist=.25)


# ----------------------------------------------------------------- architecture helpers
def clap(M, w, h, loc, rotz, col, region="none", row=.34, lip=.045, t=.12, gable=None):
    """Clapboard wall panel: a saw-tooth profile extruded along the wall. Faces +Y before rotation."""
    n = max(2, int(round(h / row)))
    r = h / n
    pts = [(-t, 0)]
    for i in range(n):
        pts += [(lip, i * r), (0, (i + 1) * r - .001)]
    pts += [(-t, h)]
    p = M.prism(pts, w, (0, 0, 0), (0, 0, 0), col, 0, flat=True, region=region)
    if gable:       # pull the two upper corners toward a peak
        pass
    M.xform([p], rot=(0, 0, rotz))
    M.xform([p], loc=loc)
    return p


def shingles(M, w, run, rise, loc, rotz, col, region="hair", rows=6, over=.35, tooth=.55, sag=.0):
    """One roof slope facing +Y, tiled shingle by shingle. w = ridge length, run/rise = slope size."""
    L = math.hypot(run, rise)
    ang = math.degrees(math.atan2(rise, run))
    k = len(M.pieces)
    W, Lt = w + over * 2, L + over
    n = max(3, int(round(W / tooth)))
    rs = np.random.RandomState(int(w * 13 + run * 7 + rotz) % 9999)
    rh, tw = Lt / rows, W / n
    for r in range(rows):
        y1 = Lt - (r + 1) * rh                       # upper edge (0 = ridge, Lt = eave)
        cnt = n + (r % 2)
        for i in range(cnt):
            x = -W / 2 + (i + .5) * tw - (tw / 2 if r % 2 else 0)
            hw = tw * .485
            x0, x1 = max(x - hw, -W / 2), min(x + hw, W / 2)
            if x1 - x0 < tw * .2:
                continue
            ln = rh * (1.22 + (rs.rand() - .5) * .16)
            c = (x1 - x0) * .24
            top = max(y1 - .02, 0)
            bot = y1 + ln
            kk = len(M.pieces)
            M.slab([(x0, top), (x0, bot - c), (x0 + c, bot), (x1 - c, bot), (x1, bot - c), (x1, top)][::-1], 0, .055, col=jitter(rs, col, .085), bevel=0, region=region, flat=True, aomin=.80)
            M.xform(M.since(kk), rot=(-5.0 + (rs.rand() - .5) * 2, 0, 0), about=(0, top, 0))
            M.xform(M.since(kk), loc=(0, 0, .085))
    for i in range(10):          # under-boards, in short lengths so they follow the sag
        M.box(((W - .05) / 10 + .004, Lt, .08), (-W / 2 + .025 + (i + .5) * (W - .05) / 10, Lt / 2, -.01), col=WD, bevel=0, flat=True, aomin=.6)
    for p in M.since(k):
        if sag:
            u = np.clip(np.abs(p['v'][:, 0]) / (W / 2), 0, 1)
            p['v'][:, 2] -= sag * (1 - u ** 2)
    M.xform(M.since(k), rot=(-ang, 0, 0))
    M.xform(M.since(k), rot=(0, 0, rotz))
    M.xform(M.since(k), loc=loc)


def gable(M, w, rise, loc, rotz, col, t=.12, region="none"):
    """Triangular end wall facing +Y."""
    k = len(M.pieces)
    M.slab([(-w / 2, 0), (w / 2, 0), (0, rise)], -t, 0, col=col, bevel=0, flat=True, region=region)
    M.xform(M.since(k), rot=(90, 0, 180))
    n = int(rise / .34)
    for i in range(1, n):
        z = i * rise / n
        ww = w * (1 - z / rise) - .05
        if ww > .3:
            M.box((ww, .035, .035), (0, .012, z), col=np.asarray(col) * .78, bevel=0, flat=True, region=region)
    M.xform(M.since(k), rot=(0, 0, rotz))
    M.xform(M.since(k), loc=loc)


def pane(M, w, h, loc, rotz=0, frame=WHT, glass="#ffd98a", shutters=None, box=None, broken=False, lit=.8):
    """Window with frame, muntins, sill, optional shutters and flower box. Glass lights up at night."""
    k = len(M.pieces)
    M.box((w, .06, h), (0, .0, 0), col=hexc(glass) if lit else hexc("#4a5a8f"), bevel=0, flat=True, region="accent", glow=lit)
    for sd in (1, -1):
        M.box((.10, .16, h + .16), ((w / 2 + .03) * sd, .02, 0), col=frame, bevel=.02, seg=1)
        M.box((w + .16, .16, .10), (0, .02, (h / 2 + .03) * sd), col=frame, bevel=.02, seg=1)
    M.box((.055, .11, h), (0, .01, 0), col=frame, bevel=.01, seg=1)
    M.box((w, .11, .055), (0, .01, h * .08), col=frame, bevel=.01, seg=1)
    M.box((w + .34, .26, .08), (0, .06, -h / 2 - .09), col=frame, bevel=.02, seg=1)
    if shutters is not None:
        for sd in (1, -1):
            M.box((w * .46, .07, h + .06), ((w * .76 + .05) * sd, .02, 0), (0, 2.5 * sd, 0), shutters, .018, seg=1)
            for i in range(4):
                M.box((w * .34, .09, .05), ((w * .76 + .05) * sd, .02, -h * .34 + i * h * .22), (0, 2.5 * sd, 0), np.asarray(shutters) * .75, .008, seg=1)
    if box is not None:
        M.box((w + .10, .28, .20), (0, .20, -h / 2 - .22), col=WD, bevel=.02, seg=1)
        rs = np.random.RandomState(int(w * 100))
        for i in range(5):
            x = -w * .42 + i * w * .21
            M.ball((.10, .10, .09), (x, .20, -h / 2 - .08), col=hexc("#58b04a"), seg=7, rings=4)
            M.ball(.055, (x + .02, .25, -h / 2 + .01 + rs.rand() * .04), col=box, seg=6, rings=4)
    if broken:
        for a, z in ((22, .1), (-14, -.2)):
            M.box((w + .5, .06, .17), (0, .13, z), (0, a, 0), W2, .015, seg=1)
    M.xform(M.since(k), rot=(0, 0, rotz))
    M.xform(M.since(k), loc=loc)


def door_leaf(M, w, h, loc, rotz=0, col="#e2574c", frame=WHT, window=True):
    k = len(M.pieces)
    for sd in (1, -1):
        M.box((.12, .18, h + .10), ((w / 2 + .05) * sd, .02, h / 2), col=frame, bevel=.02, seg=1)
    M.box((w + .32, .20, .13), (0, .02, h + .07), col=frame, bevel=.02, seg=1)
    M.box((w, .08, h), (0, 0, h / 2), col=hexc(col), bevel=.015, seg=1)
    for z in (.30, .66 if window else .70):
        M.box((w * .70, .11, h * .26), (0, 0, h * z - .1), col=hexc(col) * .82, bevel=.02, seg=1) if z < .5 or not window else None
    if window:
        M.box((w * .56, .11, h * .26), (0, 0, h * .74), col=hexc("#ffd98a"), bevel=.01, seg=1, region="accent", glow=.8)
    M.ball(.055, (w * .36, .08, h * .46), col=YEL, seg=7, rings=5)
    M.box((w + .5, .55, .12), (0, .25, .02), col=ST[1], bevel=.03, seg=1)
    M.xform(M.since(k), rot=(0, 0, rotz))
    M.xform(M.since(k), loc=loc)


def chimney(M, loc, h=1.6, w=.75):
    x, y, z = loc
    rs = np.random.RandomState(3)
    rows = max(2, int(h / .30))
    for r in range(rows):
        for i in range(2):
            for j in range(2):
                M.box((w / 2 - .02, w / 2 - .02, h / rows - .02), (x + (i - .5) * w / 2, y + (j - .5) * w / 2, z + (r + .5) * h / rows), col=jitter(rs, hexc("#c9705a"), .10), bevel=.025, seg=1)
    M.box((w + .20, w + .20, .16), (x, y, z + h + .06), col=ST[1], bevel=.03, seg=1)
    M.cyl(.18, .28, (x, y, z + h + .24), col=hexc("#a8503f"), r2=.15, seg=10, bevel=.02)


def wonk(M, H, flare=.05, lean=.10, twist=1.5):
    """Cartoon distortion: walls flare outward with height and the whole thing leans a bit."""
    for p in M.pieces:
        v = p['v']
        t = np.clip(v[:, 2] / H, 0, 1.6)
        s = 1 + flare * (t ** 1.3)
        a = np.radians(twist) * t
        x, y = v[:, 0] * s, v[:, 1] * s
        v[:, 0] = x * np.cos(a) - y * np.sin(a) + lean * np.sin(t * 1.9)
        v[:, 1] = x * np.sin(a) + y * np.cos(a)
        p['n'] = face_weighted_normals(v, p['f'])


# ----------------------------------------------------------------- the player's house
def home():
    """Indestructible bones of the player's cabin (12 x 9 m): deck, posts, beams and the big silly roof.
    Walls, windows and doors are placed by the game as ordinary build pieces so they can be broken and upgraded."""
    M, rs = Model("home"), np.random.RandomState(6)
    M.aomin = .5
    X, Y, H = 6.0, 4.5, 3.0
    for i in range(24):
        M.box((12.0, .365, .12), (0, -Y + .1875 + i * .375, -.06), col=jitter(rs, [W1, W2, W3][rs.randint(3)], .05), bevel=.014, seg=1)
    _k = len(M.pieces)
    for r, (x0, x1, y) in enumerate(((-X, X, Y), (-X, X, -Y))):
        for i in range(14):
            M.box((.84, .34, .62), (x0 + .43 + i * .857, y, -.36), (0, 0, 0), jitter(rs, ST[rs.randint(4)], .05), .05, seg=1)
    for x in (-X, X):
        for i in range(10):
            M.box((.34, .84, .62), (x, -Y + .45 + i * .9, -.36), (0, 0, 0), jitter(rs, ST[rs.randint(4)], .05), .05, seg=1)
    posts = [(x, y) for x in (-6, -3, 0, 3, 6) for y in (-4.5, 4.5)] + [(x, y) for x in (-6, 6) for y in (-1.5, 1.5)]
    for x, y in posts:
        M.box((.30, .30, H + .10), (x, y, H / 2), col=jitter(rs, WD, .05), bevel=.035, seg=1)
        M.box((.40, .40, .16), (x, y, H - .04), col=WDD, bevel=.03, seg=1)
        M.box((.38, .38, .18), (x, y, .09), col=WDD, bevel=.03, seg=1)
    for y in (-Y, Y):
        M.box((12.5, .28, .26), (0, y, H + .15), col=WD, bevel=.035, seg=1)
    for x in (-X, 0, X):
        M.box((.28, 9.4, .26), (x, 0, H + .15), col=WD, bevel=.035, seg=1)
    # roof
    rise = 3.3
    RC = hexc("#e4574a")
    for rz in (0, 180):
        shingles(M, 12.0, Y, rise, (0, 0, H + .26 + rise), rz, RC, "none", rows=7, over=.75, tooth=.74, sag=.20)
    for i in range(9):
        x = -6.0 + i * 1.5
        M.cyl(.17, 1.56, (x, 0, H + .40 + rise - .20 * (1 - (x / 6.7) ** 2)), (0, 90, 0), hexc("#b83c3c"), seg=10, bevel=.03)
    for x, rz in ((-X, 90), (X, -90)):
        gable(M, 9.0, rise + .05, (x + (.02 if x > 0 else -.02), 0, H + .24), rz, hexc("#ffe2a8"))
        M.lathe([(.44, -.05), (.58, -.05), (.58, .09), (.44, .09)], (x, 0, H + 1.35), (0, 90 if x > 0 else -90, 0), WHT, seg=16)
        M.cyl(.45, .07, (x, 0, H + 1.35), (0, 90, 0), hexc("#ffd98a"), seg=16, bevel=0, region="accent", glow=.9)
        M.box((.12, .08, .92), (x, 0, H + 1.35), col=WHT, bevel=.01, seg=1)
        M.box((.12, .92, .08), (x, 0, H + 1.35), col=WHT, bevel=.01, seg=1)
        for sd in (1, -1):       # barge boards
            L = math.hypot(Y + .75, rise * (Y + .75) / Y)
            M.box((.10, L, .30), (x + (.72 if x > 0 else -.72), (Y + .75) / 2 * sd, H + .26 + rise - rise * (Y + .75) / Y / 2 - .02), (-math.degrees(math.atan2(rise, Y)) * sd, 0, 0), WHT, .03, seg=1)
    for x in (-3, 3):             # king posts inside
        M.box((.20, .20, rise), (x, 0, H + .2 + rise / 2), col=WD, bevel=.03, seg=1)
        M.box((.24, 9.0, .22), (x, 0, H + .15), col=WD, bevel=.03, seg=1)
    chimney(M, (3.6, -2.2, 3.15), 4.25, .95)
    # patch on the roof, weather vane
    M.box((1.5, 1.1, .06), (-2.8, 2.35, H + .26 + rise - 2.35 * rise / Y + .22), (-math.degrees(math.atan2(rise, Y)), 0, 9), W2, .02, seg=1)
    M.tube([(-5.2, 0, H + rise + .4), (-5.2, 0, H + rise + 1.7)], .035, BLK, seg=6)
    M.prism([(-.55, .0), (-.35, .07), (.30, .07), (.30, .18), (.62, 0), (.30, -.18), (.30, -.07), (-.35, -.07)], .05, (-5.2, 0, H + rise + 1.45), (0, 0, 35), YEL, .01, seg=1)
    M.ball((.16, .05, .15), (-5.2, 0, H + rise + 1.78), (0, 0, 35), WHT, seg=9, rings=6)
    # porch: steps and awning over the front door (door sits in the 2nd bay from the left at x=-1.5)
    for i, (d, z) in enumerate(((.55, -.20), (1.05, -.40))):
        M.box((2.2, .55, .20), (-1.5, Y + d - .10, z + .02), col=jitter(rs, W1, .05), bevel=.03, seg=1)
    M.box((2.5, 1.5, .10), (-1.5, Y + .72, 2.93), (-14, 0, 0), hexc("#38b6a6"), .03, seg=1)
    for i in range(3):
        M.box((.36, 1.52, .115), (-2.35 + i * .84, Y + .72, 2.935), (-14, 0, 0), WHT, .02, seg=1)
    for sd in (1, -1):
        M.tube([(-1.5 + 1.05 * sd, Y + .1, 2.25), (-1.5 + 1.05 * sd, Y + 1.25, 2.74)], .05, WD, seg=7)
    M.box((1.5, .07, .46), (-1.5, Y + .20, 3.42), (0, 3, 0), W3, .025, seg=1)
    C = M.collide
    C((12.0, 9.0, .5), (0, 0, -.25))
    for x, y in posts:
        C((.28, .28, H), (x, y, H / 2))
    ang = math.degrees(math.atan2(rise, Y))
    for sd in (1, -1):
        L = math.hypot(Y + .75, rise * (Y + .75) / Y)
        C((13.4, L, .16), (0, (Y + .75) / 2 * sd, H + .30 + rise - rise * (Y + .75) / Y / 2), (-ang * sd, 0, 0))
    M.collide_mesh([(x + dx, y, z) for x in (-X, X) for dx in (-.1, .1) for y, z in ((-Y, H + .1), (Y, H + .1), (0, H + rise))], [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (0, 3, 4, 1), (1, 4, 5, 2)])
    M.colliders.pop()
    for x in (-X, X):
        v = [(x + dx, y, z) for dx in (-.1, .1) for y, z in ((-Y, H + .1), (Y, H + .1), (0, H + rise))]
        M.collide_mesh(v, [(0, 2, 1), (3, 4, 5), (0, 3, 5, 2), (0, 1, 4, 3), (1, 2, 5, 4)])
    C((1.0, 1.0, 3.0), (3.6, -2.2, 5.9))
    C((2.2, 1.5, .22), (-1.5, Y + .55, -.25), (12, 0, 0))
    return ship(M, "buildings", ao_dist=1.6, floor=-.62)


KIT = [lambda t=t, f=f: f(t) for f in (wall, window, door, fence, floor, stairs) for t in ("wood", "stone", "metal")] + [plank, spikes, wire, turret, torch, mine, home]


# =============================================================== static landmarks
def _walls(M, w, d, h, col, base=.45, region="shirt"):
    """Four clapboard walls on a stone footing with corner boards."""
    M.box((w + .24, d + .24, base), (0, 0, base / 2), col=ST[1], bevel=.05, seg=1)
    for (ww, y, rz) in ((w, d / 2, 0), (w, d / 2, 180), (d, w / 2, 90), (d, w / 2, -90)):
        a = math.radians(rz)
        clap(M, ww, h - base, (-math.sin(a) * y, math.cos(a) * y, base), rz, col, region)
    for sx in (1, -1):
        for sy in (1, -1):
            M.box((.24, .24, h - base), (w / 2 * sx, d / 2 * sy, base + (h - base) / 2), col=WHT, bevel=.03, seg=1)
    M.box((w + .22, d + .22, .20), (0, 0, h), col=WHT, bevel=.03, seg=1)
    M.box((w - .1, d - .1, h - base), (0, 0, base + (h - base) / 2), col=np.asarray(col) * .7, bevel=0, flat=True, region=region)


def _gable_roof(M, w, d, h, rise, col, rows=6, over=.5, wallcol=None, region="hair", sag=.10):
    """Ridge along X."""
    for rz in (0, 180):
        shingles(M, w, d / 2, rise, (0, 0, h + rise + .06), rz, col, region, rows, over, .62, sag)
    M.cyl(.13, w + over * 2, (0, 0, h + rise + .20 - sag * .8), (0, 90, 0), np.asarray(col) * .75, seg=8, bevel=.03, region=region)
    for sx, rz in ((1, -90), (-1, 90)):
        gable(M, d, rise, ((w / 2 + .01) * sx, 0, h + .02), rz, wallcol if wallcol is not None else WHT, region="shirt" if wallcol is not None else "none")
        for sd in (1, -1):
            L = math.hypot(d / 2 + over, rise * (d / 2 + over) / (d / 2))
            M.box((.09, L, .26), ((w / 2 + over) * sx, (d / 2 + over) / 2 * sd, h + rise + .04 - rise * (d / 2 + over) / d), (-math.degrees(math.atan2(rise, d / 2)) * sd, 0, 0), WHT, .025, seg=1)


def house_a():
    """Crooked two-storey cottage."""
    M = Model("house_a"); M.aomin = .45
    B = hexc("#fff3df")
    _walls(M, 6.4, 5.4, 4.9, B)
    _gable_roof(M, 6.4, 5.4, 4.9, 3.0, hexc("#f2f2f2"), 6, .55, B)
    door_leaf(M, 1.15, 2.15, (-1.5, 2.76, .45), col="#e2574c")
    pane(M, 1.25, 1.15, (1.35, 2.76, 1.75), 0, shutters=hexc("#5a8fd0"), box=hexc("#ff6f9a"))
    pane(M, 1.0, 1.05, (-1.5, 2.76, 3.85), 0, shutters=hexc("#5a8fd0"))
    pane(M, 1.0, 1.05, (1.35, 2.76, 3.85), 0, shutters=hexc("#5a8fd0"), broken=True)
    for rz, x in ((90, -3.26), (-90, 3.26)):
        pane(M, 1.0, 1.1, (x, .6, 1.9), rz)
        pane(M, .9, 1.0, (x, -.5, 3.8), rz, lit=.0 if rz > 0 else .8)
        pane(M, .75, .75, (x, 0, 5.75), rz)
    pane(M, 1.2, 1.1, (0, -2.76, 2.0), 180, broken=True)
    M.box((2.1, 1.25, .12), (-1.5, 3.3, 3.0), (-16, 0, 0), hexc("#5a8fd0"), .03, seg=1)
    for sd in (1, -1):
        M.box((.12, .12, 2.55), (-1.5 + .92 * sd, 3.75, 1.4), col=WHT, bevel=.02, seg=1)
    M.box((2.2, 1.5, .30), (-1.5, 3.35, .15), col=W2, bevel=.03, seg=1)
    chimney(M, (1.9, -1.0, 5.6), 2.4, .75)
    wonk(M, 7.5, .055, .22, 2.0)
    M.collide((6.8, 5.8, 5.2), (0, 0, 2.6))
    M.collide((5.6, 2.6, 2.4), (.1, 0, 6.2))
    M.collide((2.2, 1.5, .30), (-1.5, 3.35, .15))
    return ship(M, "buildings", 1.4)


def house_b():
    """Bungalow with a big porch and satellite dish."""
    M = Model("house_b"); M.aomin = .45
    B = hexc("#fff3df")
    _walls(M, 8.0, 5.6, 3.3, B)
    _gable_roof(M, 8.0, 5.6, 3.3, 2.3, hexc("#f2f2f2"), 5, .6, B)
    door_leaf(M, 1.15, 2.1, (.2, 2.86, .45), col="#38b6a6")
    pane(M, 1.6, 1.15, (-2.3, 2.86, 1.85), 0, shutters=hexc("#e2574c"), box=hexc("#ffd23f"))
    pane(M, 1.3, 1.15, (2.6, 2.86, 1.85), 0, shutters=hexc("#e2574c"), broken=True)
    for rz, x in ((90, -4.06), (-90, 4.06)):
        pane(M, 1.2, 1.1, (x, .2, 1.85), rz, broken=rz > 0)
        pane(M, .8, .8, (x, 0, 4.0), rz)
    pane(M, 1.4, 1.1, (-1.6, -2.86, 1.85), 180)
    pane(M, 1.0, 1.1, (2.0, -2.86, 1.85), 180, lit=0)
    M.box((8.0, 2.0, .34), (0, 3.7, .17), col=W2, bevel=.03, seg=1)
    M.box((8.6, 2.3, .14), (0, 3.85, 3.18), (-9, 0, 0), hexc("#f2f2f2"), .04, seg=1, region="hair")
    for x in (-3.8, -1.3, 1.6, 3.8):
        M.box((.17, .17, 2.75), (x, 4.55, 1.65), col=WHT, bevel=.03, seg=1)
    for a, b in ((-3.8, -1.3), (1.6, 3.8)):
        M.box((b - a, .09, .12), ((a + b) / 2, 4.55, 1.22), col=WHT, bevel=.02, seg=1)
        for i in range(5):
            M.box((.08, .07, .80), (a + (i + 1) * (b - a) / 6, 4.55, .78), col=WHT, bevel=.015, seg=1)
    M.lathe([(0, 0), (.30, .06), (.52, .20), (.54, .20), (.32, .03), (0, -.04)][::-1], (-2.7, 1.5, 5.1), (-58, 0, 25), hexc("#d9dcec"), seg=12)
    M.tube([(-2.7, 1.3, 4.45), (-2.7, 1.45, 5.05)], .05, MTD, seg=6)
    chimney(M, (2.6, -1.2, 4.0), 2.0, .7)
    wonk(M, 6.0, .05, -.18, -1.6)
    M.collide((8.4, 6.0, 3.5), (0, 0, 1.75))
    M.collide((8.0, 2.6, 1.9), (0, 0, 4.4))
    M.collide((8.0, 2.0, .34), (0, 3.7, .17))
    return ship(M, "buildings", 1.4)


def _sign(M, w, h, loc, col, rz=0, lights=True):
    x, y, z = loc
    M.box((w, .22, h), loc, (0, 0, rz), col, .05, seg=1)
    if lights:
        n = int(w / .42)
        for i in range(n + 1):
            for sd in (1, -1):
                M.ball(.065, (x - w / 2 + .1 + i * (w - .2) / n, y + .12, z + (h / 2 - .09) * sd), col=hexc("#fff0a0"), seg=6, rings=4, region="accent", glow=1.0)


def burger():
    """Brain Burger diner, giant burger on the roof."""
    M = Model("burger"); M.aomin = .45
    C1, C2 = hexc("#ff6f61"), hexc("#fff3df")
    w, d, h = 9.0, 6.4, 3.6
    M.box((w + .3, d + .3, .35), (0, 0, .17), col=ST[1], bevel=.05, seg=1)
    M.box((w, d, h - .35), (0, 0, .35 + (h - .35) / 2), col=C2, bevel=.10)
    for z, t in ((.80, .5), (h - .25, .34)):
        M.box((w + .12, d + .12, t), (0, 0, z), col=C1, bevel=.06, seg=1)
    M.box((w + .5, d + .5, .26), (0, 0, h + .12), col=hexc("#38b6a6"), bevel=.09)
    for x in (-2.9, -1.0, 2.6):
        pane(M, 1.65, 1.35, (x, d / 2 + .02, 1.95), 0, lit=.9)
    door_leaf(M, 1.2, 2.2, (.95, d / 2 + .03, .35), col="#38b6a6")
    for rz, x in ((90, -w / 2 - .02), (-90, w / 2 + .02)):
        pane(M, 2.2, 1.3, (x, .6, 1.95), rz, lit=.9)
    for i in range(12):
        M.box((w / 12, 1.5, .10), (-w / 2 + (i + .5) * w / 12, d / 2 + .72, 2.98), (-17, 0, 0), C1 if i % 2 else WHT, .03, seg=1)
    # the burger
    bz = h + 1.15
    k = len(M.pieces)
    M.lathe([(0, .0), (1.55, .0), (1.72, .16), (1.70, .42), (1.50, .52), (0, .52)], col=hexc("#e9a24a"), seg=20)
    M.lathe([(0, .50), (1.78, .50), (1.86, .62), (1.80, .84), (1.6, .90), (0, .90)], col=hexc("#7b4428"), seg=20)
    M.slab([(math.cos(a) * (1.88 + .16 * math.cos(a * 9)), math.sin(a) * (1.88 + .16 * math.cos(a * 9))) for a in np.linspace(0, 2 * math.pi, 37)[:-1]], .88, 1.0, col=hexc("#7ed957"), bevel=.03, seg=1)
    M.slab([(1.75, 1.45), (-1.45, 1.75), (-1.75, -1.45), (1.45, -1.75)], .98, 1.09, col=hexc("#ffc93a"), bevel=.03, seg=1)
    M.lathe([(1.55, 1.08), (1.80, 1.10), (1.84, 1.26), (1.72, 1.60), (1.30, 1.98), (.70, 2.18), (0, 2.24)], col=hexc("#e9a24a"), seg=20)
    rs = np.random.RandomState(5)
    for i in range(26):
        a, r = rs.rand() * 6.28, math.sqrt(rs.rand()) * 1.35
        z = 2.24 - (r / 1.72) ** 2.4 * .75
        M.ball((.10, .06, .045), (math.cos(a) * r, math.sin(a) * r, z), (0, 0, rs.rand() * 180), hexc("#fff1cf"), seg=6, rings=3)
    for sd in (1, -1):
        M.ball((.30, .16, .34), (.58 * sd, 1.50, 1.58), (-20, 0, -14 * sd), WHT, seg=12, rings=7)
        M.ball((.12, .06, .15), (.55 * sd, 1.665, 1.55), (-20, 0, -14 * sd), BLK, seg=9, rings=5)
    M.tube([(.10, 1.86, .84), (.16, 2.06, .72), (.20, 2.12, .40)], [.24, .24, .20], hexc("#ff7f9f"), seg=8, flat=.4)
    M.xform(M.since(k), rot=(8, 0, 0))
    M.xform(M.since(k), loc=(0, .4, bz - .15))
    M.cyl(.35, 1.0, (0, .3, h + .6), col=MTD, seg=10)
    _sign(M, 4.6, .95, (0, d / 2 + .42, h + .55), hexc("#6a3fa0"))
    wonk(M, 7.0, .03, .10, 1.0)
    M.collide((w + .3, d + .3, h + .2), (0, 0, h / 2 + .1))
    M.collide((3.4, 3.4, 2.4), (0, .4, bz + 1.0))
    return ship(M, "buildings", 1.3, empties={"sign": (0, d / 2 + .56, h + .55)})


def gunshop():
    """Boomer's Guns: brick shop with a giant rocket through the sign."""
    M = Model("gunshop"); M.aomin = .45
    w, d, h = 7.6, 6.0, 4.0
    BR = hexc("#c86a52")
    M.box((w + .3, d + .3, .35), (0, 0, .17), col=ST[1], bevel=.05, seg=1)
    M.box((w, d, h), (0, 0, h / 2), col=BR, bevel=.06, seg=1)
    rs = np.random.RandomState(2)
    for i in range(46):       # a scatter of proud bricks
        z = .55 + rs.randint(10) * .33
        side = rs.randint(4)
        t = (rs.rand() - .5)
        if side == 0 and abs(t * w) < 3.2 and z < 3.0:
            continue
        p = [(t * (w - .8), d / 2, z), (t * (w - .8), -d / 2, z), (w / 2, t * (d - .8), z), (-w / 2, t * (d - .8), z)][side]
        M.box((.56, .12, .25) if side < 2 else (.12, .56, .25), p, col=jitter(rs, BR, .16), bevel=.025, seg=1)
    M.box((w + .35, d + .35, .35), (0, 0, h), col=hexc("#5b3b57"), bevel=.06, seg=1)
    M.box((w + .1, .35, .95), (0, d / 2, h + .55), col=hexc("#5b3b57"), bevel=.06, seg=1)
    door_leaf(M, 1.2, 2.25, (0, d / 2 + .02, .35), col="#ffc93a")
    for x in (-2.3, 2.3):
        pane(M, 1.9, 1.5, (x, d / 2 + .02, 1.85), 0, frame=hexc("#5b3b57"), lit=.9)
        for i in range(5):
            M.cyl(.035, 1.5, (x - .75 + i * .375, d / 2 + .14, 1.85), col=BLK, seg=6, bevel=0)
    for rz, x in ((90, -w / 2 - .02), (-90, w / 2 + .02)):
        pane(M, 1.2, 1.1, (x, 0, 2.2), rz, frame=hexc("#5b3b57"), broken=True)
    _sign(M, 5.0, 1.15, (0, d / 2 + .34, h + .62), hexc("#e2574c"))
    k = len(M.pieces)
    M.lathe([(0, -1.6), (.36, -1.6), (.42, -1.4), (.42, .7), (.36, 1.15), (.18, 1.6), (0, 1.75)], col=WHT, seg=14)
    M.lathe([(.425, .62), (.37, 1.15), (.19, 1.61), (0, 1.78)], col=hexc("#e8404f"), seg=14)
    for i in range(4):
        M.prism([(.36, -.9), (.95, -1.6), (.95, -1.85), (.36, -1.55)], .09, (0, 0, 0), (0, 0, 90 * i + 45), hexc("#e8404f"), .02, seg=1)
    M.xform(M.since(k), rot=(24, 38, 0))
    M.xform(M.since(k), loc=(2.2, 1.2, h + 1.8))
    wonk(M, 6.0, .035, -.10, -1.2)
    M.collide((w + .3, d + .3, h + .3), (0, 0, h / 2))
    return ship(M, "buildings", 1.3, empties={"sign": (0, d / 2 + .48, h + .62)})


def clocktower():
    M = Model("clocktower"); M.aomin = .45
    C = hexc("#fff3df")
    M.box((4.6, 4.6, .6), (0, 0, .3), col=ST[1], bevel=.08, seg=1)
    M.box((3.8, 3.8, 9.0), (0, 0, 4.8), col=C, bevel=.08, seg=1, region="shirt")
    rs = np.random.RandomState(4)
    for i in range(14):
        for sx in (1, -1):
            for sy in (1, -1):
                M.box((.62 if i % 2 else .46, .46 if i % 2 else .62, .52), (1.82 * sx, 1.82 * sy, .9 + i * .60), col=jitter(rs, ST[2], .05), bevel=.05, seg=1)
    M.box((4.5, 4.5, .35), (0, 0, 9.3), col=WHT, bevel=.08, seg=1)
    M.box((4.0, 4.0, 2.9), (0, 0, 10.9), col=C, bevel=.08, seg=1, region="shirt")
    for rz in (0, 90, 180, 270):
        k = len(M.pieces)
        M.lathe([(0, 0), (1.22, 0), (1.36, .05), (1.36, .16), (1.20, .18), (1.16, .10), (0, .10)], (0, 2.0, 10.95), (-90, 0, 0), WHT, seg=20)
        M.cyl(1.15, .03, (0, 2.115, 10.95), (-90, 0, 0), hexc("#fff0b8"), seg=20, bevel=0, region="accent", glow=.7)
        for i in range(12):
            a = math.radians(i * 30)
            M.box((.07 if i % 3 else .12, .05, .20), (math.sin(a) * .95, 2.14, 10.95 + math.cos(a) * .95), (0, i * 30, 0), BLK, .01, seg=1)
        M.box((.10, .06, .72), (.18, 2.17, 11.20), (0, 35, 0), BLK, .02, seg=1)
        M.box((.12, .06, .50), (-.16, 2.17, 10.83), (0, 232, 0), BLK, .02, seg=1)
        pane(M, .9, 1.5, (0, 1.92, 6.6), 0)
        M.xform(M.since(k), rot=(0, 0, rz))
    M.box((4.7, 4.7, .35), (0, 0, 12.45), col=WHT, bevel=.08, seg=1)
    M.lathe([(3.3, 12.6), (2.35, 13.6), (1.55, 15.0), (.75, 16.8), (.12, 18.4), (0, 18.5)], (0, 0, 0), (0, 0, 45), hexc("#f2f2f2"), seg=4, region="hair", flat=True)
    M.tube([(0, 0, 18.3), (0, 0, 19.6)], .06, YEL, seg=6)
    M.ball(.22, (0, 0, 19.0), col=YEL, seg=9, rings=6)
    door_leaf(M, 1.35, 2.5, (0, 1.95, .6), col="#7a4fb0")
    wonk(M, 16, .03, .45, 4)
    M.collide((4.6, 4.6, 12.6), (0, 0, 6.3))
    return ship(M, "buildings", 1.6)


def gas_station():
    M = Model("gas_station"); M.aomin = .45
    M.box((11, 7.5, .22), (0, 0, .11), col=hexc("#c9c5da"), bevel=.05, seg=1)
    RD = hexc("#ff5b4a")
    for x in (-3.6, 3.6):
        M.box((.5, .5, 4.4), (x, 0, 2.3), col=WHT, bevel=.06, seg=1)
        M.box((1.6, 2.6, .28), (x, 0, .30), col=YEL, bevel=.05, seg=1)
        for y in (-.75, .75):
            M.box((.85, .60, 1.75), (x, y, 1.25), col=RD, bevel=.10)
            M.box((.62, .64, .48), (x, y, 1.62), col=hexc("#bdf4ff"), bevel=.04, seg=1, region="accent", glow=.7)
            M.box((.90, .64, .20), (x, y, 2.18), col=WHT, bevel=.05, seg=1)
            M.tube([(x + .43, y, 1.5), (x + .72, y, 1.25), (x + .66, y, .75), (x + .48, y, 1.05)], .045, BLK, seg=6)
    M.box((10.6, 7.0, .62), (0, 0, 4.7), col=WHT, bevel=.14)
    M.box((10.7, 7.1, .24), (0, 0, 4.70), col=RD, bevel=.05, seg=1)
    for x in (-3, 0, 3):
        M.box((1.5, 1.5, .06), (x, 0, 4.36), col=hexc("#fff6d0"), bevel=0, flat=True, region="accent", glow=1.0)
    k = len(M.pieces)          # price pole
    M.box((.30, .30, 6.2), (0, 0, 3.1), col=MTD, bevel=.04, seg=1)
    M.cyl(1.15, .42, (0, 0, 6.6), (90, 0, 0), RD, seg=20, bevel=.08)
    M.lathe([(0, 0), (.32, .10), (.44, .34), (.36, .62), (.12, .98), (0, 1.12)], (0, .20, 6.1), (0, 0, 0), WHT, seg=12, squash=(1, .35), region="accent", glow=.6)
    M.xform(M.since(k), loc=(5.4, 4.6, 0))
    M.collide((11, 7.5, .22), (0, 0, .11))
    for x in (-3.6, 3.6):
        M.collide((1.4, 2.4, 4.4), (x, 0, 2.2))
    M.collide((10.6, 7.0, .62), (0, 0, 4.7))
    M.collide((.4, .4, 6), (5.4, 4.6, 3))
    return ship(M, "buildings", 1.4)


def barn():
    """Drive-through barn: open at both ends, so it is a playable building."""
    M = Model("barn"); M.aomin = .45
    R = hexc("#d2463c")
    w, d, h = 9.0, 13.0, 4.4        # ridge along Y
    for sx in (1, -1):
        clap(M, d, h, (w / 2 * sx, 0, 0), -90 * sx, R)
        M.box((.12, d - .1, h), (w / 2 * sx - .15 * sx, 0, h / 2), col=R * .55, bevel=0, flat=True)
        for y in (-3.6, 0, 3.6):
            pane(M, 1.1, 1.0, ((w / 2 + .03) * sx, y, 2.4), -90 * sx, lit=.8 if y else 0)
    prof = [(-w / 2 - .35, h - .15), (-w / 2 + 1.35, h + 2.35), (0, h + 3.75), (w / 2 - 1.35, h + 2.35), (w / 2 + .35, h - .15)]
    for sy in (1, -1):
        y = d / 2 * sy
        for sx in (1, -1):
            M.box((2.4, .16, h), ((w / 2 - 1.2) * sx, y, h / 2), col=R, bevel=.02, seg=1)
            M.box((.20, .24, h - .1), (2.15 * sx, y + .04 * sy, h / 2), col=WHT, bevel=.02, seg=1)
            M.box((.24, .24, h), (w / 2 * sx, y, h / 2), col=WHT, bevel=.02, seg=1)
            k = len(M.pieces)     # open barn doors
            M.box((2.1, .12, 3.7), (0, 0, 1.95), col=R * .92, bevel=.02, seg=1)
            for a in (56, -56):
                M.box((.16, .16, 3.7), (0, 0, 1.95), (0, a * .52, 0), WHT, .02, seg=1)
            for z in (.18, 3.72):
                M.box((2.1, .16, .18), (0, 0, z), col=WHT, bevel=.02, seg=1)
            M.xform(M.since(k), rot=(0, 0, (62 if sx * sy > 0 else -62)))
            M.xform(M.since(k), loc=(2.75 * sx + .35 * sx, y + .95 * sy, 0))
        k = len(M.pieces)
        M.slab([(px, pz) for px, pz in prof] , -.08, .08, col=R, bevel=0, flat=True)
        M.xform(M.since(k), rot=(90, 0, 0))
        M.xform(M.since(k), loc=(0, y, 0))
        M.box((4.5, .24, .22), (0, y + .04 * sy, h - .1), col=WHT, bevel=.02, seg=1)
        M.box((1.5, .18, 1.5), (0, y + .06 * sy, h + 1.55), col=hexc("#7a2a2a"), bevel=.02, seg=1)
        for a in (45, -45):
            M.box((.14, .22, 1.9), (0, y + .08 * sy, h + 1.55), (0, a, 0), WHT, .02, seg=1)
    for (x0, z0), (x1, z1) in zip(prof[:-1], prof[1:]):
        L, a = math.hypot(x1 - x0, z1 - z0), math.degrees(math.atan2(z1 - z0, x1 - x0))
        n = 4 if L > 2.5 else 3
        for i in range(n):
            t = (i + .5) / n
            for j in range(7):
                M.box((L / n + .10, (d + 1.2) / 7 - .04, .12), (x0 + (x1 - x0) * t, -(d + 1.2) / 2 + (j + .5) * (d + 1.2) / 7, z0 + (z1 - z0) * t + .10), (0, -a, 0), jitter(np.random.RandomState(i * 7 + j), hexc("#6d7f9c"), .07), .02, seg=1)
    M.cyl(.18, d + 1.3, (0, 0, h + 3.88), (90, 0, 0), hexc("#4f5f7a"), seg=8)
    for y in (-4.2, 0, 4.2):
        M.box((w - .4, .24, .24), (0, y, h), col=WD, bevel=.03, seg=1)
    for sx in (1, -1):
        M.collide((.3, d, h), (w / 2 * sx, 0, h / 2))
        for sy in (1, -1):
            M.collide((2.35, .3, h), ((w / 2 - 1.17) * sx, d / 2 * sy, h / 2))
    for (x0, z0), (x1, z1) in zip(prof[:-1], prof[1:]):
        L, a = math.hypot(x1 - x0, z1 - z0), math.degrees(math.atan2(z1 - z0, x1 - x0))
        M.collide((L, d + 1.2, .2), ((x0 + x1) / 2, 0, (z0 + z1) / 2 + .1), (0, -a, 0))
    return ship(M, "buildings", 1.6)


def silo():
    M = Model("silo"); M.aomin = .5
    M.lathe([(2.1, 0), (2.2, .3), (2.0, .5), (2.0, 8.5), (2.15, 8.6), (2.15, 8.8), (1.7, 9.9), (.9, 10.6), (0, 10.85)], col=hexc("#c9d3e6"), seg=18)
    for z in (1.6, 3.2, 4.8, 6.4, 8.0):
        M.tube([(0, 0, z - .08), (0, 0, z + .08)], 2.05, hexc("#8fa0c0"), seg=18, caps=False)
    M.lathe([(2.18, 8.75), (1.74, 9.92), (.93, 10.64), (0, 10.90)], col=hexc("#e2574c"), seg=18)
    M.collide((3.7, 3.7, 10), (0, 0, 5))
    return ship(M, "buildings", 1.2)


def windmill():
    M = Model("windmill"); M.aomin = .45
    for sx in (1, -1):
        for sy in (1, -1):
            M.tube([(1.5 * sx, 1.5 * sy, 0), (.42 * sx, .42 * sy, 9.0)], [.13, .09], WHT, seg=6)
    for i in range(5):
        t0, t1 = i / 5, (i + 1) / 5
        r0, r1, z0, z1 = 1.5 - 1.08 * t0, 1.5 - 1.08 * t1, 9 * t0, 9 * t1
        for a in range(4):
            k = len(M.pieces)
            M.tube([(-r0, r0, z0), (r1, r1, z1)], .05, WHT, seg=5)
            M.tube([(-r1, r1, z1), (r1, r1, z1)], .055, WHT, seg=5)
            M.xform(M.since(k), rot=(0, 0, 90 * a))
    M.box((1.25, 1.25, .16), (0, 0, 9.0), col=WD, bevel=.03, seg=1)
    M.box((.55, 1.3, .55), (0, .1, 9.45), col=hexc("#e2574c"), bevel=.10)
    M.prism([(-.5, 0), (-2.0, .60), (-2.4, .55), (-2.4, -.55), (-2.0, -.60)], .06, (0, -.2, 9.45), (0, 0, 0), hexc("#e2574c"), .015, seg=1)
    for i in range(10):
        k = len(M.pieces)
        M.prism([(-.02, .35), (.02, .35), (.02, 2.05), (-.02, 2.05)], .62, (0, 0, 0), (0, 0, 28), WHT if i % 2 else hexc("#ffd98a"), .008, seg=1, tag="blades")
        M.xform(M.since(k), rot=(0, 36 * i, 0))
        M.xform(M.since(k), loc=(0, .95, 9.45))
    M.cyl(.24, .30, (0, .95, 9.45), (90, 0, 0), YEL, seg=10, bevel=.05, tag="blades")
    M.collide((2.6, 2.6, 4), (0, 0, 2))
    return ship(M, "buildings", 1.0, parts={"blades": (0, .95, 9.45)})


def lighthouse():
    M = Model("lighthouse"); M.aomin = .5
    rs = np.random.RandomState(1)
    for i in range(18):
        a = i / 18 * 2 * math.pi
        M.box((1.25, .9, .9 + rs.rand() * .3), (math.cos(a) * 3.6, math.sin(a) * 3.6, .35), (0, 0, math.degrees(a) + 90), jitter(rs, ST[rs.randint(4)], .06), .12, seg=1)
    M.cyl(3.5, .9, (0, 0, .45), col=ST[2], seg=22, bevel=.08)
    H = 17.0
    def r(z):
        return 2.75 - 1.05 * (z / H) ** .8
    n = 7
    for i in range(n):
        z0, z1 = .9 + i * (H - .9) / n, .9 + (i + 1) * (H - .9) / n
        M.lathe([(r(z0), z0), (r((z0 + z1) / 2), (z0 + z1) / 2), (r(z1), z1)], col=hexc("#e8404f") if i % 2 == 0 else WHT, seg=22)
    for z, rz in ((3.8, 25), (7.2, 80), (10.8, 140), (14.0, 200)):
        a = math.radians(rz)
        pane(M, .75, 1.05, (-math.sin(a) * (r(z) + .01), math.cos(a) * (r(z) + .01), z), rz)
    door_leaf(M, 1.25, 2.3, (0, r(1.2) + .02, .9), col="#4a7fc0")
    M.lathe([(1.7, H - .1), (2.6, H + .1), (2.6, H + .32), (0, H + .32)], col=ST[1], seg=22)
    for i in range(16):
        a = i / 16 * 2 * math.pi
        M.tube([(math.cos(a) * 2.45, math.sin(a) * 2.45, H + .3), (math.cos(a) * 2.45, math.sin(a) * 2.45, H + 1.25)], .045, WHT, seg=5)
    for z in (.80, 1.25):
        M.tube([(math.cos(a) * 2.45, math.sin(a) * 2.45, H + z) for a in np.linspace(0, 2 * math.pi, 25)], .05, WHT, seg=5, caps=False)
    M.lathe([(1.25, H + .3), (1.25, H + .9), (1.32, H + .95)], col=hexc("#e8404f"), seg=16)
    M.lathe([(1.22, H + .9), (1.22, H + 2.5)], col=hexc("#ffe9a0"), seg=16, region="accent", glow=1.0)
    for i in range(8):
        a = i / 8 * 2 * math.pi
        M.tube([(math.cos(a) * 1.26, math.sin(a) * 1.26, H + .9), (math.cos(a) * 1.26, math.sin(a) * 1.26, H + 2.5)], .055, BLK, seg=5)
    M.lathe([(1.75, H + 2.45), (1.75, H + 2.62), (1.0, H + 3.35), (.35, H + 3.75), (0, H + 3.8)], col=hexc("#e8404f"), seg=18)
    M.ball(.25, (0, 0, H + 4.0), col=YEL, seg=10, rings=7)
    M.lathe([(1.2, H + 2.46), (1.72, H + 2.46)], col=WD, seg=16)
    M.collide((4.9, 4.9, H), (0, 0, H / 2))
    M.collide((3.5, 6.0, 17), (0, 0, 8.5), (0, 0, 45))
    M.collide((6.6, 6.6, .9), (0, 0, .45))
    return ship(M, "buildings", 1.6, empties={"lamp": (0, 0, H + 1.7)})


def shipwreck():
    """Captain Rotbeard's ship, bow up on the sand."""
    M = Model("shipwreck"); M.aomin = .42
    rs = np.random.RandomState(9)
    L = 17.0
    def sect(t):         # half-width, keel z, deck z at t=0 stern .. 1 bow
        w = 3.1 * (1 - max(0, (t - .45) / .55) ** 2.2) * (.80 + .20 * min(1, t / .2))
        return max(w, .06), .2 + 2.0 * max(0, (t - .6) / .4) ** 2, 3.2 + 1.0 * max(0, (t - .55) / .45) ** 1.6 + .9 * max(0, (.25 - t) / .25)
    N, rows = 15, 7
    for sd in (1, -1):
        for j in range(rows):
            for i in range(N):
                if rs.rand() < .13 or (sd > 0 and 5 <= i <= 7 and 2 <= j <= 4):
                    continue
                q = []
                for (ii, jj) in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                    w, k0, d0 = sect(ii / N)
                    u = jj / rows
                    ww = w * (math.sin(min(1, u * 1.15 + .12) * math.pi / 2) ** .7)
                    q.append(np.array([ww * sd, ii / N * L - L / 2, k0 + (d0 - k0) * u]))
                q = np.array(q)
                c = q.mean(0)
                q = c + (q - c) * .965
                n = np.cross(q[1] - q[0], q[3] - q[0])
                n = n / np.linalg.norm(n) * .13 * sd * (1 if True else -1)
                v = np.concatenate([q, q + n])
                f = [(4, 5, 6, 7), (3, 2, 1, 0), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
                if sd < 0:
                    f = [x[::-1] for x in f]
                M.add(v, f, jitter(rs, [hexc("#a8683a"), hexc("#8f5630"), hexc("#b9773f")][rs.randint(3)] if j != rows - 1 else hexc("#ffc53a"), .06), flat=True)
    for i in range(N + 1):       # ribs
        w, k0, d0 = sect(i / N)
        y = i / N * L - L / 2
        for sd in (1, -1):
            pts = [(w * (math.sin(min(1, u * 1.15 + .12) * math.pi / 2) ** .7) * sd * .97, y, k0 + (d0 - k0) * u) for u in np.linspace(0, 1, 5)]
            if rs.rand() < .3:
                pts[-1] = (pts[-1][0], y, pts[-1][2] + .7)
            M.tube(pts, .13, WDD, seg=5)
    M.tube([(0, -L / 2, .1), (0, L * .1, .1), (0, L * .33, .9), (0, L / 2, 2.2), (0, L / 2 + .6, 4.0)], .22, WDD, seg=6)
    for i in range(9):          # deck planks
        y = -L / 2 + 1.0 + i * 1.35
        w = sect((y + L / 2) / L)[0]
        if i in (3, 4):
            continue
        M.box((w * 1.86, 1.28, .14), (0, y, 2.45), (0, (rs.rand() - .5) * 3, 0), jitter(rs, W2, .10), .02, seg=1)
    M.tube([(0, -1.0, 2.4), (.5, -1.6, 7.0), (1.1, -2.2, 10.5)], [.30, .26, .20], WD, seg=8)
    M.lathe([(.55, 0), (.85, .1), (.85, .75), (.75, .8), (.70, .15), (0, .12)], (.83, -1.95, 8.4), (0, 8, 0), W2, seg=10)
    M.tube([(-2.6, -1.2, 6.2), (3.9, -1.9, 7.3)], .13, WD, seg=6)
    # tattered sail with a grin
    k = len(M.pieces)
    M.slab([(-2.4, 0), (2.4, 0), (2.5, -2.4), (1.7, -3.3), (1.0, -2.8), (.2, -3.6), (-.7, -2.9), (-1.5, -3.5), (-2.3, -2.5)][::-1], -.03, .03, col=hexc("#f7ecd2"), bevel=0, flat=True)
    M.ball((.62, .52, .06), (0, -1.25, .04), col=BLK, seg=14, rings=6)
    M.box((.70, .34, .10), (0, -1.85, .04), col=BLK, bevel=.03, seg=1)
    for sd in (1, -1):
        M.ball((.17, .19, .05), (.24 * sd, -1.25, .10), col=hexc("#f7ecd2"), seg=9, rings=4)
    M.xform(M.since(k), rot=(90, 10, 6))
    M.xform(M.since(k), loc=(.75, -1.35, 6.6))
    M.tube([(0, L / 2 + .3, 3.9), (0, L / 2 + 3.4, 5.3)], [.17, .08], WD, seg=7)
    for x, y, a in ((-1.9, 1.4, 25), (1.7, -4.6, -30)):
        k = len(M.pieces)
        M.lathe([(0, -.7), (.24, -.66), (.28, -.45), (.20, .5), (.24, .72), (.16, .74), (.12, .4), (0, .4)], col=BLK, seg=11)
        M.xform(M.since(k), rot=(-90, 0, a))
        M.xform(M.since(k), loc=(x, y, 2.85))
    for p in M.pieces:
        pass
    M.xform(M.pieces, rot=(7, 13, 0))
    M.xform(M.pieces, loc=(0, 0, -.5))
    k = [((1.0, L * .72, 3.0), (2.55, -1.6, 1.4), (7, 24, 0)), ((1.0, L * .72, 3.4), (-2.65, -1.6, 2.2), (7, 2, 0)), ((1.6, L * .34, 3.2), (.6, 6.0, 2.9), (12, 13, 0)), ((5.0, .8, 3.4), (.3, -8.2, 1.0), (7, 13, 0)), ((5.4, 12.0, .3), (.45, -2.4, 1.75), (7, 13, 0)), ((.6, .6, 9), (1.2, -1.6, 6), (0, 18, 0))]
    for c in k:
        M.collide(*c)
    return ship(M, "buildings", 1.6)


def tent():
    M = Model("tent"); M.aomin = .5
    G1 = hexc("#7d9a4a")
    k = len(M.pieces)
    prof = [(-2.2, 0), (-2.1, 1.0), (0, 2.6), (2.1, 1.0), (2.2, 0)]
    for (x0, z0), (x1, z1) in zip(prof[:-1], prof[1:]):
        L, a = math.hypot(x1 - x0, z1 - z0), math.degrees(math.atan2(z1 - z0, x1 - x0))
        for i in range(3):
            M.box((L + .04, 1.72, .07), ((x0 + x1) / 2, -1.75 + i * 1.75, (z0 + z1) / 2), (0, -a, 0), G1 * (1 if i % 2 else .92), .02, seg=1)
    M.slab([(-2.1, 0), (2.1, 0), (2.05, 1.0), (0, 2.5), (-2.05, 1.0)], -.03, .03, col=G1 * .8, bevel=0, flat=True)
    M.xform([M.pieces[-1]], rot=(90, 0, 0)); M.xform([M.pieces[-1]], loc=(0, -2.5, 0))
    for sd in (1, -1):
        M.slab([(0, 0), (1.3, 0), (.9, 1.7), (0, 2.45)] if sd > 0 else [(0, 0), (0, 2.45), (-.9, 1.7), (-1.3, 0)], -.03, .03, col=G1 * 1.1, bevel=0, flat=True)
        M.xform([M.pieces[-1]], rot=(90, 0, 28 * sd)); M.xform([M.pieces[-1]], loc=(.85 * sd, 2.55, 0))
        M.tube([(2.1 * sd, 2.4, 1.0), (3.2 * sd, 3.2, .05)], .025, WHT, seg=4)
        M.box((.12, .12, .4), (3.2 * sd, 3.2, .12), (0, 20 * sd, 0), WD, .02, seg=1)
    M.box((1.3, .02, .75), (-1.5, 0, 1.70), (0, -37, 0), WHT, .01, seg=1)
    M.pieces.pop()
    for x, z in ((0, 0),):
        M.tube([(0, 2.6, 0), (0, 2.6, 2.75)], .06, WD, seg=6)
        M.tube([(0, -2.55, 0), (0, -2.55, 2.75)], .06, WD, seg=6)
    for sd in (1, -1):
        M.collide((.2, 5.2, 1.2), (2.15 * sd, 0, .6))
        M.collide((2.75, 5.2, .15), (1.05 * sd, 0, 1.8), (0, 37 * sd, 0))
    M.collide((4.2, .15, 2.0), (0, -2.5, 1.0))
    return ship(M, "buildings", 1.0)


def watchtower():
    """Climbable army tower with a ladder-ramp."""
    M = Model("watchtower"); M.aomin = .45
    rs = np.random.RandomState(3)
    H = 5.0
    for sx in (1, -1):
        for sy in (1, -1):
            M.box((.28, .28, H + 3.0), (1.6 * sx, 1.6 * sy, (H + 3.0) / 2), col=WD, bevel=.04, seg=1)
    for rz in range(4):
        k = len(M.pieces)
        if rz != 0:
            M.box((.16, .14, 4.9), (0, 1.62, 2.4), (0, 40, 0), W2, .02, seg=1)
            M.box((.16, .14, 4.9), (0, 1.62, 2.4), (0, -40, 0), W2, .02, seg=1)
            for z in (.45, .95):
                M.box((3.2, .12, .26), (0, 1.62, H + z), col=jitter(rs, W1, .08), bevel=.02, seg=1)
        M.xform(M.since(k), rot=(0, 0, 90 * rz))
    for i in range(9):
        M.box((.38, 3.7, .14), (-1.64 + i * .41, 0, H - .07), col=jitter(rs, W1, .08), bevel=.02, seg=1)
    M.lathe([(3.1, H + 2.9), (3.05, H + 3.05), (0, H + 4.3)], (0, 0, 0), (0, 0, 45), hexc("#7d9a4a"), seg=4, flat=True)
    n = 12
    for i in range(n):
        t = (i + .5) / n
        M.box((1.3, .34, .10), (0, 1.8 + 5.2 * (1 - t), H * (t + .5 / n) - .05), col=jitter(rs, W2, .08), bevel=.02, seg=1)
    for sd in (1, -1):
        M.tube([(.70 * sd, 7.1, 0), (.70 * sd, 1.8, H)], .11, WD, seg=6)
    for i in range(7):
        a = i / 7 * 3.4 - .1
        M.ball((.44, .26, .19), (-1.0 + (i % 4) * .72, -1.3, H + .17 + (i // 4) * .30), col=jitter(rs, hexc("#d9c08a"), .05), seg=8, rings=5)
    M.collide((3.7, 3.7, .2), (0, 0, H - .1))
    a = math.degrees(math.atan2(H, 5.25))
    M.collide((1.4, math.hypot(H, 5.25), .15), (0, 4.42, H / 2 - .06), (-a, 0, 0))
    for sx in (1, -1):
        for sy in (1, -1):
            M.collide((.28, .28, H + 3), (1.6 * sx, 1.6 * sy, (H + 3) / 2))
    for (x, y, w, d) in ((0, -1.62, 3.2, .12), (1.62, 0, .12, 3.2), (-1.62, 0, .12, 3.2)):
        M.collide((w, d, 1.1), (x, y, H + .55))
    return ship(M, "buildings", 1.2)


def plane():
    """The crashed prop plane that got everyone stuck here."""
    M = Model("plane"); M.aomin = .5
    Y1, RD = hexc("#ffc93a"), hexc("#e2574c")
    M.lathe([(0, -5.2), (.35, -5.0), (.75, -3.0), (1.05, -.5), (1.10, 1.4), (.95, 2.6), (.80, 3.0), (0, 3.05)], (0, 0, 1.0), (-90, 0, 0), Y1, seg=16)
    M.lathe([(1.115, .3), (1.12, .8)], (0, 0, 1.0), (-90, 0, 0), RD, seg=16)
    M.lathe([(.80, 0), (.86, .1), (.70, .7), (.25, 1.05), (0, 1.1)], (0, 3.0, 1.0), (-90, 0, 0), RD, seg=14)
    M.ball((.70, 1.15, .62), (0, .9, 1.75), col=hexc("#9fe6ff"), seg=14, rings=8)
    M.box((.12, 2.2, .10), (0, .9, 2.36), col=RD, bevel=.02, seg=1)
    for sd, a in ((1, 9), (-1, -22)):
        M.box((4.6, 1.7, .22), (2.9 * sd, .6, 1.05 + (.35 if sd > 0 else -.62)), (0, -a if sd > 0 else a * -1 * -1, 0), Y1, .09)
        M.box((.9, 1.72, .23), (4.6 * sd, .6, 1.05 + (.62 if sd > 0 else -1.02)), (0, -a if sd > 0 else a * -1 * -1, 0), RD, .09)
        M.box((1.7, .85, .14), (.95 * sd, -4.6, 1.15), (0, 0, 0), RD, .06)
    M.prism([(-4.0, 1.3), (-5.0, 2.9), (-5.6, 2.9), (-5.3, 1.1)], .16, col=RD, bevel=.05)
    M.box((.20, .12, 1.9), (.12, 4.05, 1.0), (12, 22, 0), WD, .05)
    M.box((.20, .12, 1.1), (-.55, 4.05, .55), (-10, -68, 0), WD, .05)
    M.xform(M.pieces, rot=(-9, 6, 0))
    M.xform(M.pieces, loc=(0, 0, .05))
    M.collide((2.0, 8.4, 2.2), (0, -.6, 1.1), (-9, 0, 0))
    M.collide((9.6, 1.6, .5), (0, .6, 1.0), (0, 8, 0))
    return ship(M, "buildings", 1.2, empties={"smoke": (0, 3.4, 1.9)})


def vending():
    """GUN-O-MATIC. The shop. Must be visible from orbit."""
    M = Model("vending"); M.aomin = .5
    P, PK = hexc("#7a3fd0"), hexc("#ff4fa0")
    M.box((1.75, 1.05, .22), (0, 0, .11), col=BLK, bevel=.05, seg=1)
    M.box((1.70, 1.00, 2.45), (0, 0, 1.42), col=P, bevel=.14)
    M.box((1.16, .10, 1.36), (-.18, .485, 1.62), col=hexc("#bff6ff"), bevel=.03, seg=1, glow=.55)
    for sd in (1, -1):
        M.box((.09, .16, 1.50), (-.18 + .62 * sd, .50, 1.62), col=YEL, bevel=.03, seg=1)
        M.box((1.33, .16, .09), (-.18, .50, 1.62 + .72 * sd), col=YEL, bevel=.03, seg=1)
    for z in (1.30, 1.72):
        M.box((1.14, .13, .05), (-.18, .50, z), col=MTL, bevel=.01, seg=1)
    # little guns on the shelves
    for x, z, c in ((-.48, 1.44, "#ffd02e"), (.12, 1.44, "#5fae5a"), (-.48, 1.86, "#4d86c6"), (.12, 1.86, "#e8553f"), (-.18, 1.08, "#ff7a30")):
        M.box((.36, .06, .10), (x, .555, z + .05), col=hexc(c), bevel=.02, seg=1)
        M.box((.08, .06, .16), (x + .08, .555, z - .04), col=BLK, bevel=.02, seg=1)
        M.box((.18, .05, .05), (x - .22, .555, z + .06), col=MTD, bevel=.01, seg=1)
    M.box((.24, .12, .42), (.66, .48, 1.85), col=BLK, bevel=.03, seg=1)
    for i in range(6):
        M.ball(.033, (.61 + (i % 2) * .10, .545, 1.72 + (i // 2) * .11), col=[hexc("#ff5b6e"), hexc("#7dff7a"), YEL][i % 3], seg=6, rings=4, glow=.7)
    M.box((.10, .10, .22), (.66, .50, 1.38), col=YEL, bevel=.02, seg=1)
    M.box((1.10, .10, .34), (-.12, .49, .62), col=BLK, bevel=.04, seg=1)
    # marquee with bullets
    M.box((2.05, .60, .66), (0, .10, 2.92), (0, 0, 0), PK, .12)
    for i in range(8):
        for sd in (1, -1):
            M.ball(.055, (-.88 + i * .251, .42, 2.92 + .26 * sd), col=hexc("#fff3a0"), seg=6, rings=4, glow=1.0)
    for sd in (1, -1):
        M.lathe([(0, 0), (.13, 0), (.13, .40), (.10, .55), (0, .68)], (.80 * sd, 0, 3.22), (0, 14 * sd, 0), YEL, seg=11)
        M.lathe([(.131, .38), (.101, .55), (0, .69)], (.80 * sd, 0, 3.22), (0, 14 * sd, 0), hexc("#e2574c"), seg=11)
    M.cyl(.36, .10, (0, .0, 3.55), (90, 0, 0), YEL, seg=16, bevel=.03)
    M.tube([(.18, .08, 3.68), (.02, .09, 3.74), (-.12, .09, 3.66), (.12, .09, 3.45), (-.02, .09, 3.36), (-.18, .08, 3.43)], .038, BLK, seg=6)
    M.box((.055, .05, .52), (0, .075, 3.55), col=BLK, bevel=.01, seg=1)
    M.tube([(.88, -.2, 1.2), (1.10, -.2, 1.3), (1.12, -.2, 1.9), (.90, -.2, 2.0)], .05, MTD, seg=6)
    wonk(M, 3.2, .07, .05, 2)
    M.collide((1.8, 1.1, 3.2), (0, 0, 1.6))
    return ship(M, "buildings", .8, empties={"sign": (0, .43, 2.92)})


TOWN = [house_a, house_b, burger, gunshop, clocktower, gas_station, barn, silo, windmill, lighthouse, shipwreck, tent, watchtower, plane, vending]
