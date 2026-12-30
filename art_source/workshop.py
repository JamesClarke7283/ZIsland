# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland tools, roofs, ore, material piles and the home-made Brain-O-Matic.

Tools: origin = where the working hand holds the handle (along Z), blade towards +Y.
Everything else: front faces +Y, Z up, metres, origin on the ground.
"""
import numpy as np, math
from zkit import *
from weapons import done, STEEL, DARK, BLACK, WOOD, WOOD_D, GOLD, RED, FWD
from buildings import ship, jitter, nail, W1, W2, W3, WD, WDD, ST, MORT, MT, MTD, MTL, YEL, BLK, WHT, TRIM, G
from nature import _rock

ROPE, ROPED = hexc("#f0d79c"), hexc("#cda75f")
PALE, BARK = hexc("#f8dcaa"), hexc("#a8703f")
FLINT = [hexc("#a59fc0"), hexc("#8f88ad"), hexc("#bdb7d3"), hexc("#7f789e")]
SHINE = hexc("#e6eefc")
TIERS = ["wood", "stone", "metal"]


def facet(p, rs=None, amt=0.0):
    """Every face gets its own corners, so chipped things look chipped."""
    v, f, c = [], [], []
    for q in p['f']:
        k = 1 + (rs.rand() - .5) * 2 * amt if rs is not None else 1
        f.append(tuple(range(len(v), len(v) + len(q))))
        v += [p['v'][i] for i in q]
        c += [np.clip(p['c'][i] * k, 0, 1) for i in q]
    p['v'], p['f'], p['c'] = np.array(v), f, np.array(c)
    p['n'] = face_weighted_normals(p['v'], f)
    return p


def blade(M, st, cols, k=5, chip=0.0, seed=1, **kw):
    """Lofts a blade through stations (y, low z, high z, thickness, bow), one colour per strip."""
    rs = np.random.RandomState(seed)

    def ring(s):
        y, lo, hi, w, bow = s
        t = np.linspace(0, 1, k)
        a = np.stack([np.zeros(k), y + bow * (1 - (2 * t - 1) ** 2), lo + (hi - lo) * t], -1)
        a += rs.normal(size=a.shape) * [0, chip, chip]
        d = np.zeros_like(a)
        d[:, 0] = w / 2 * (1 + rs.normal(size=k) * chip * 18)
        return a - d, a + d
    R = [ring(s) for s in st]
    n = len(st) - 1
    for i in range(n):
        (la, ra), (lb, rb) = R[i], R[i + 1]
        v = np.concatenate([la, ra, lb, rb])
        L0, R0, L1, R1 = 0, k, 2 * k, 3 * k
        f = []
        for j in range(k - 1):
            f.append((R0 + j, R1 + j, R1 + j + 1, R0 + j + 1))
            f.append((L0 + j + 1, L1 + j + 1, L1 + j, L0 + j))
            if i == n - 1:
                f.append((R1 + j, L1 + j, L1 + j + 1, R1 + j + 1))
            if i == 0:
                f.append((L0 + j, R0 + j, R0 + j + 1, L0 + j + 1))
        f.append((R0 + k - 1, R1 + k - 1, L1 + k - 1, L0 + k - 1))
        f.append((L0, L1, R1, R0))
        p = M.add(v, f, cols[i], **kw)
        if chip:
            facet(p, rs, .10)


def haft(M, tier, top=.575):
    """The handle: a branch, a whittled stick or a proper one."""
    col = [BARK, WOOD, WOOD_D][tier]
    M.tube([(0, -.022, -.140), (0, -.014, -.118), (0, -.002, -.070), (0, .003, .02), (0, .003, .18), (0, -.002, .34), (0, 0, .47), (0, 0, top)],
           [.017, .029, .0225, .0195, .0200, .0210, .0225, .0195], col, seg=9)
    if tier == 0:
        for z in np.linspace(-.062, .042, 6):
            M.tube([(0, 0, z), (0, .001, z + .015)], .0245, ROPE if int(z * 1000) % 2 else ROPED, seg=9, caps=False)
        # a twig that has not noticed yet
        M.tube([(.012, .006, .285), (.040, .020, .315), (.052, .024, .345)], [.008, .006, .004], BARK, seg=5)
        for a, l in ((35, .058), (-40, .046)):
            r = math.radians(a)
            M.ball((.018, .006, l * .5), (.052 + math.sin(r) * l * .45, .026, .347 + math.cos(r) * l * .45), (0, a, 0), hexc("#76c442"), seg=7, rings=4)
        for z, s in ((.115, 1), (.225, -1)):
            M.ball((.010, .010, .015), (.013 * s, .012, z), col=BARK * .8, seg=6, rings=4)
    elif tier == 1:
        for i in range(5):
            M.tube([(0, 0, -.066 + i * .024), (0, .002, -.045 + i * .024)], .0245, [hexc("#8c4a35"), hexc("#a35a40")][i % 2], seg=9, caps=False)
        M.tube([(.022, 0, -.060), (.040, -.004, -.095), (.034, -.006, -.135)], [.006, .005, .008], hexc("#a35a40"), seg=5)
    else:
        M.lathe([(.0215, -.074), (.0275, -.068), (.0285, -.02), (.0270, .040), (.0285, .058), (.0215, .066)], col=RED, seg=11)
        for i in range(4):
            M.tube([(0, 0, -.052 + i * .026), (0, .001, -.044 + i * .026)], .0300, RED * .72, seg=11, caps=False)
        M.tube([(0, .001, .068), (0, .001, .082)], .0255, GOLD, seg=11, caps=False)
        M.tube([(0, -.014, -.128), (0, -.012, -.116)], .0305, GOLD, seg=11, caps=False)


def lash(M, z, w, d=.034, r=.0095, cols=(ROPE, ROPED)):
    """Rope that ties a head to its handle: turns above and below, a cross on both sides."""
    for i in range(3):
        for s in (1, -1):
            zz = z + s * (.058 + i * .015)
            M.tube([(0, 0, zz - .0072), (0, 0, zz + .0072)], .0285 - i * .0015, cols[i % 2], seg=9, caps=False)
    for sx in (1, -1):
        x = sx * (w / 2 + .004)
        for s in (1, -1):
            M.tube([(x * .55, -d * s, z - .058), (x, -d * .55 * s, z - .032), (x * 1.06, 0, z), (x, d * .55 * s, z + .032), (x * .55, d * s, z + .058)], r, cols[0 if s > 0 else 1], seg=5)


def axe(tier):
    M = Model("axe_" + TIERS[tier])
    haft(M, tier)
    z = .490
    if tier == 0:       # split out of a log, sharpened with great optimism
        blade(M, [(-.062, z - .040, z + .040, .058, 0), (.022, z - .046, z + .048, .064, 0), (.100, z - .088, z + .076, .040, .006), (.150, z - .122, z + .104, .022, .016), (.176, z - .126, z + .108, .007, .018)],
              [W2, W1, W3, PALE])
        for i in range(3):      # growth rings
            M.tube([(.0335 - i * .006, .012 + i * .034, z - .030 - i * .014), (.0350 - i * .006, .030 + i * .034, z), (.0335 - i * .006, .012 + i * .034, z + .034 + i * .010)], .0032, WD, seg=4)
            M.tube([(-.0335 + i * .006, .012 + i * .034, z - .030 - i * .014), (-.0350 + i * .006, .030 + i * .034, z), (-.0335 + i * .006, .012 + i * .034, z + .034 + i * .010)], .0032, WD, seg=4)
        lash(M, z, .060)
    elif tier == 1:
        blade(M, [(-.082, z - .036, z + .040, .042, -.008), (-.030, z - .056, z + .054, .070, 0), (.040, z - .060, z + .058, .072, 0), (.108, z - .098, z + .084, .048, .006), (.154, z - .118, z + .100, .026, .016), (.182, z - .112, z + .098, .006, .022)],
              [FLINT[1], FLINT[0], FLINT[2], FLINT[0], hexc("#dcd8ea")], k=5, chip=.0032, seed=4)
        lash(M, z, .074, .040, cols=(hexc("#a35a40"), hexc("#c9785a")))
    else:
        M.box((.064, .092, .098), (0, -.006, z), col=DARK, bevel=.012, seg=1)
        M.box((.052, .040, .076), (0, -.070, z), col=STEEL, bevel=.010, seg=1)
        blade(M, [(.030, z - .044, z + .046, .056, 0), (.092, z - .066, z + .060, .044, .004), (.128, z - .104, z + .090, .034, .010), (.166, z - .142, z + .120, .018, .022), (.188, z - .150, z + .126, .005, .026)],
              [RED, STEEL, STEEL * 1.12, SHINE], k=6)
        for sx in (1, -1):
            for zz in (-.028, .028):
                M.ball((.007, .010, .010), (.033 * sx, -.006, z + zz), col=GOLD, seg=7, rings=3)
        M.box((.030, .046, .022), (0, 0, .578), col=GOLD, bevel=.006, seg=1)
    return done(M, (0, .17, z), scale=1.22)


def pickaxe(tier):
    M = Model("pickaxe_" + TIERS[tier])
    haft(M, tier)
    z = .500
    t = np.linspace(-1, 1, 13)
    reach, droop, fat = [(.225, .115, .038), (.240, .120, .046), (.262, .150, .034)][tier]
    pts = [(0, reach * a, z + .012 - droop * a * a * (1 + .15 * abs(a))) for a in t]
    rad = [max(fat * (1 - abs(a) ** 1.7), 0) + .0045 for a in t]
    tip = [PALE, hexc("#dcd8ea"), SHINE][tier]
    body = [W1, FLINT[0], STEEL][tier]

    def paint(v, n, c):
        k = np.clip((np.abs(v[:, 1:2]) / reach - .70) / .16, 0, 1)
        return c * (1 - k) + tip * k
    p = M.tube(pts, rad, body, seg=7 if tier < 2 else 8, flat=1.20, paint=paint)
    if tier == 0:
        for s in (1, -1):
            for i in range(3):
                y = s * (.060 + i * .036)
                M.tube([(0, y, z + .010 - droop * (y / reach) ** 2), (0, y + .008 * s, z + .010 - droop * ((y + .008 * s) / reach) ** 2)], fat * (1.04 - (abs(y) / reach) ** 1.7) + .005, WD, seg=7, caps=False, flat=1.20)
        lash(M, z, .074)
    elif tier == 1:
        rs = np.random.RandomState(6)
        p['v'] += rs.normal(size=p['v'].shape) * .0034
        facet(p, rs, .12)
        lash(M, z, .088, .040, cols=(hexc("#a35a40"), hexc("#c9785a")))
    else:
        M.box((.070, .100, .088), (0, 0, z), col=DARK, bevel=.014, seg=1)
        for s in (1, -1):
            M.box((.074, .022, .082), (0, .046 * s, z - .002), col=RED, bevel=.007, seg=1)
            for sx in (1, -1):
                M.ball((.007, .011, .011), (.0365 * sx, .019 * s, z), col=GOLD, seg=7, rings=3)
        M.box((.030, .046, .022), (0, 0, .580), col=GOLD, bevel=.006, seg=1)
    return done(M, (0, reach, z - droop), scale=1.22)


def clock():
    """The Snooze Button. Hitting it works on zombies too, for a while."""
    M = Model("clock")
    TQ, z = hexc("#2cc4b4"), .115
    M.cyl(.098, .080, (0, 0, z), FWD, TQ, seg=22, bevel=.020)
    for s in (1, -1):           # a face on both sides, so its owner sees one too
        k = len(M.pieces)
        M.cyl(.082, .006, (0, .041, z), FWD, YEL, seg=22, bevel=.002)
        M.cyl(.073, .006, (0, .044, z), FWD, WHT, seg=22, bevel=0, glow=.18)
        for i in range(12):
            a = math.radians(i * 30)
            l = .018 if i % 3 == 0 else .009
            M.box((.007 if i % 3 == 0 else .0045, .004, l), (math.sin(a) * (.066 - l / 2), .048, z + math.cos(a) * (.066 - l / 2)), (0, math.degrees(a), 0), BLK, 0)
        M.tube([(0, .050, z), (.020, .050, z + .030)], [.0058, .0042], BLK, seg=5)
        M.tube([(0, .051, z), (-.034, .051, z + .034)], [.0048, .0034], BLK, seg=5)
        M.ball((.009, .006, .009), (0, .051, z), col=RED, seg=8, rings=4)
        for sx in (1, -1):      # fast asleep
            M.tube([(sx * (.026 + .013 * math.cos(a)), .049, z - .018 - .010 * math.sin(a)) for a in np.linspace(0, math.pi, 6)], .0032, BLK, seg=5)
            M.ball((.010, .003, .007), (sx * .046, .048, z - .036), col=hexc("#ff9cb4"), seg=8, rings=3)
        M.ball((.007, .003, .009), (0, .048, z - .042), col=hexc("#7a2f4f"), seg=8, rings=3)
        if s < 0:
            M.xform(M.since(k), rot=(0, 0, 180))
    for s in (1, -1):
        M.tube([(.052 * s, 0, z - .078), (.076 * s, 0, z - .112)], [.015, .019], DARK, seg=7)
        M.tube([(.052 * s, 0, z + .080), (.066 * s, 0, z + .104)], .008, DARK, seg=6)
        M.lathe([(.048, 0), (.050, .006), (.044, .026), (.026, .042), (0, .048)], (.068 * s, 0, z + .098), (0, 32 * s, 0), GOLD, seg=14)
        M.lathe([(.047, .001), (0, .001)][::-1], (.068 * s, 0, z + .098), (0, 32 * s, 0), GOLD * .6, seg=14)
        M.ball(.009, (.096 * s, 0, z + .144), col=GOLD * .8, seg=7, rings=4)
    M.cyl(.036, .030, (0, 0, z + .110), col=DARK, seg=14, bevel=.006)
    M.lathe([(.046, .0), (.048, .010), (.042, .026), (.024, .036), (0, .039)], (0, 0, z + .122), col=RED, seg=16, glow=.25)
    for i, (x, h, w) in enumerate(((.112, .20, .026), (.146, .245, .034), (.190, .30, .046))):
        q = [(x, 0, z + h), (x + w, 0, z + h), (x, 0, z + h - w), (x + w, 0, z + h - w)]
        M.tube(q, .0052 + i * .0014, hexc("#8fd8ff"), seg=5, glow=.6)
    return done(M, (0, 0, .24), scale=1.30)


# ------------------------------------------------------------------ roofs
def roof(tier):
    """A pointy hat for one square: four slopes, 1.5 m to the tip."""
    t = TIERS[tier]
    M, rs = Model("roof_" + t), np.random.RandomState(21 + tier)
    a, b = TRIM[t]
    z0, tip = .12, 1.44
    # underside: what you see from inside
    if tier == 0:
        for i in range(6):
            M.box((G - .02, .485, .09), (0, -1.25 + i * .5, .055), col=jitter(rs, [W1, W2, W3][rs.randint(3)], .05), bevel=0, flat=True)
    else:
        M.box((G - .02, G - .02, .09), (0, 0, .055), col=[None, MORT, MT][tier], bevel=0, flat=True)
        for i in (-.75, .75):
            M.box((.14, G - .04, .05), (i, 0, .0), col=a, bevel=0, flat=True)
    for i in range(4):
        k = len(M.pieces)
        M.box((G + .06, .11, .17), (0, 1.475, .085), col=a if i % 2 else b, bevel=.018, seg=1)
        M.xform(M.since(k), rot=(0, 0, 90 * i))
    run, rise = 1.56, tip - z0
    L = math.hypot(run, rise)
    up, nrm = np.array([0, -run / L, rise / L]), np.array([0, rise / L, run / L])
    org = np.array([0, run, z0])
    at = lambda u, v, h: org + np.array([u, 0, 0]) + up * v + nrm * h
    rows = [5, 5, 1][tier]
    cols = [[hexc("#b8643c"), hexc("#a65532"), hexc("#c97748")], [hexc("#8f89ae"), hexc("#7b749c"), hexc("#a39dbd")], [MT, MTL]][tier]
    for face in range(4):
        k = len(M.pieces)
        for r in range(rows):
            v0, v1 = L * r / rows - (.05 if r == 0 else .02), min(L * (r + 1) / rows + .05, L)
            h0, h1 = 1.56 * (1 - v0 / L), 1.56 * (1 - v1 / L)
            n = [max(1, 5 - r), max(1, 4 - r + r % 2), 1][tier]
            cut = np.concatenate([[0], np.cumsum(.8 + rs.rand(n) * .4)])
            cut = cut / cut[-1] * 2 - 1
            for i in range(n):
                g = .010 if n > 1 else 0
                u0, u1 = cut[i] * h0 + g, cut[i + 1] * h0 - g
                w0, w1 = cut[i] * h1 + g * .5, cut[i + 1] * h1 - g * .5
                dv = (rs.rand() - .5) * .05 if tier < 2 else 0
                lo, hi = (.105 + rs.rand() * .018, .030) if tier < 2 else (.055, .050)
                v = [at(u0, v0 + dv, 0), at(u1, v0 + dv, 0), at(u1, v0 + dv, lo), at(u0, v0 + dv, lo), at(w0, v1, 0), at(w1, v1, 0), at(w1, v1, hi), at(w0, v1, hi)]
                M.add(v, [(2, 1, 0, 3), (7, 6, 2, 3), (6, 5, 1, 2), (4, 7, 3, 0)], jitter(rs, cols[rs.randint(len(cols))], .06), flat=True, aomin=.6)
        if tier == 2:           # standing seams and rivets
            for x in (-1.12, -.75, -.375, 0, .375, .75, 1.12):
                top = L * (1 - (abs(x) + .10) / 1.56)
                M.tube([at(x, -.03, .055), at(x, top, .055)], [.045, .040], MTL, seg=6)
            for x in np.linspace(-1.31, 1.31, 8):
                p = at(x, .10, .058)
                M.ball((.032, .032, .022), tuple(p), (0, 0, 0), hexc("#5a5570"), seg=5, rings=2)
        M.xform(M.since(k), rot=(0, 0, 90 * face))
    trim = [hexc("#8a4326"), hexc("#635c84"), MTD][tier]
    for sx in (1, -1):
        for sy in (1, -1):
            M.tube([(1.55 * sx, 1.55 * sy, z0 + .03), (.78 * sx, .78 * sy, (z0 + tip) / 2 + .085), (0, 0, tip + .03)], [.075, .070, .060], trim, seg=6)
    if tier == 0:
        M.ball((.11, .11, .10), (0, 0, tip + .03), col=W3, seg=9, rings=6)
    elif tier == 1:
        facet(M.ball((.13, .13, .11), (0, 0, tip + .02), col=ST[2], seg=7, rings=4), rs, .08)
    else:
        M.cyl(.12, .07, (0, 0, tip + .0), col=MTD, seg=10, bevel=.015, r2=.09)
        M.ball((.065, .065, .055), (0, 0, tip + .055), col=YEL, seg=9, rings=5)
    return ship(M, "kit", ao_dist=.6)


# ------------------------------------------------------------------ the home-made shop
def brain(M, at, s=1.0):
    P = hexc("#ff8fbe")
    x, y, z = at

    def folds(p):
        q = (p - np.array(at)) / s
        return s * (.012 * np.sin(q[..., 0] * 62 + 2.2 * np.sin(q[..., 1] * 26)) * np.cos(q[..., 1] * 44 + 1.8 * np.sin(q[..., 2] * 32)) + .020 * np.exp(-(q[..., 0] / .012) ** 2))
    d = ell((x, y, z), (.205 * s, .235 * s, .165 * s)).u(ell((x, y - .13 * s, z - .07 * s), (.13 * s, .11 * s, .09 * s)), .04 * s).disp(folds)
    M.clay(d, (x - .26 * s, y - .30 * s, z - .24 * s), (x + .26 * s, y + .28 * s, z + .22 * s), .020 * s, P, .20,
           paint=lambda v, n, c: c * (.80 + .20 * np.clip((v[:, 2:3] - z + .12 * s) / (.26 * s), 0, 1)))


def vendor():
    """The Brain-O-Matic you build yourself from slabs, planks, sheet metal and a donated brain."""
    M = Model("vendor"); M.aomin = .5
    rs = np.random.RandomState(5)
    P, PK = hexc("#7a3fd0"), hexc("#ff4fa0")
    for i in range(3):
        M.box((.455, .70, .18), (-.465 + i * .465, 0, .09), (0, 0, (rs.rand() - .5) * 3), jitter(rs, ST[i], .04), .04, seg=1)
    M.box((1.18, .56, 1.50), (0, -.01, .92), col=P, bevel=.05, seg=1)
    # sheet metal around the sides and the back
    for s in (1, -1):
        M.box((.035, .44, .66), (.598 * s, -.01, 1.28), (0, 0, 0), MT, .012, seg=1)
        M.box((.035, .46, .60), (.600 * s, -.01, .56), (0, 0, 0), MTL, .012, seg=1)
        for yy in (-.19, .17):
            for zz in (.34, .78, 1.03, 1.53):
                M.ball((.012, .022, .022), (.620 * s, yy, zz), col=hexc("#5a5570"), seg=6, rings=3)
    M.box((.98, .035, 1.20), (0, -.30, .95), col=MT, bevel=.012, seg=1)
    # posts and planks
    for s in (1, -1):
        M.box((.12, .11, 1.62), (.575 * s, .27, .99), (0, .8 * s, 0), jitter(rs, W1, .05), .022, seg=1)
        M.box((.11, .10, 1.62), (.575 * s, -.28, .99), (0, -.6 * s, 0), jitter(rs, W2, .05), .022, seg=1)
    for i, zz in enumerate((.29, .47, .65)):
        M.box((1.20, .06, .165), (0, .300, zz), (0, (rs.rand() - .5) * 3, 0), jitter(rs, [W3, W2, W1][i], .05), .018, seg=1)
        for s in (1, -1):
            nail(M, .50 * s, .332, zz, r=.024)
    # window with goods
    M.box((.74, .05, .66), (-.13, .278, 1.17), col=hexc("#bff6ff"), bevel=.015, seg=1, glow=.55)
    for s in (1, -1):
        M.box((.075, .09, .80), (-.13 + .40 * s, .300, 1.17), (0, 1.2 * s, 0), jitter(rs, W3, .05), .016, seg=1)
        M.box((.88, .09, .075), (-.13, .300, 1.17 + .365 * s), (0, -.9 * s, 0), jitter(rs, W3, .05), .016, seg=1)
    M.box((.72, .08, .035), (-.13, .305, 1.13), col=MTL, bevel=.008, seg=1)
    for x, zz, c in ((-.31, 1.225, "#ffd02e"), (.05, 1.225, "#5fae5a"), (-.13, .925, "#ff7a30")):
        M.box((.23, .045, .065), (x, .325, zz + .03), col=hexc(c), bevel=.012, seg=1)
        M.box((.05, .045, .11), (x + .05, .325, zz - .03), col=BLK, bevel=.012, seg=1)
        M.box((.12, .035, .032), (x - .14, .325, zz + .038), col=MTD, bevel=.006, seg=1)
    # buttons and slot
    M.box((.20, .07, .34), (.42, .300, 1.27), (0, 2, 0), BLK, .02, seg=1)
    for i in range(6):
        M.ball(.024, (.385 + (i % 2) * .07, .340, 1.18 + (i // 2) * .085), col=[hexc("#ff5b6e"), hexc("#7dff7a"), YEL][i % 3], seg=6, rings=4, glow=.7)
    M.box((.13, .06, .13), (.42, .300, .99), col=YEL, bevel=.018, seg=1)
    M.box((.018, .02, .075), (.42, .335, .99), col=BLK, bevel=0)
    # sign board with bulbs
    k = len(M.pieces)
    M.box((1.42, .13, .40), (0, .27, 1.90), col=PK, bevel=.05)
    M.box((1.22, .06, .22), (0, .325, 1.90), col=WHT, bevel=.03, seg=1, glow=.35)
    for i in range(3):      # brains on the menu
        x = -.36 + i * .36
        for s in (1, -1):
            M.ball((.055, .022, .060), (x + .040 * s, .362, 1.90), col=PK, seg=8, rings=4)
        M.ball((.075, .020, .030), (x, .362, 1.855), col=PK * .85, seg=8, rings=3)
    for i in range(7):
        for s in (1, -1):
            M.ball(.030, (-.60 + i * .20, .342, 1.90 + .160 * s), col=hexc("#fff3a0"), seg=6, rings=4, glow=1.0)
    M.xform(M.since(k), rot=(0, -2.0, 0), about=(0, .27, 1.90))
    # the brain that runs it all
    M.cyl(.27, .10, (0, -.05, 1.71), col=MTD, seg=16, bevel=.02)
    M.tube([(0, -.05, 1.760), (0, -.05, 1.785)], .265, YEL, seg=16, caps=False)
    brain(M, (0, -.05, 2.235), 1.12)
    M.cyl(.10, .32, (0, -.05, 1.93), col=hexc("#e8609a"), seg=10, bevel=.02)
    for s in (1, -1):
        M.tube([(.235 * s, -.05, 1.74), (.33 * s, -.05, 1.98), (.255 * s, -.05, 2.20)], [.018, .018, .014], BLK, seg=6)
        M.ball(.036, (.232 * s, -.05, 2.225), col=YEL, seg=8, rings=5, glow=.6)
    return ship(M, "kit", ao_dist=.5)


# ------------------------------------------------------------------ ore and what comes out of it
def _ore(name, half, seed, cuts, n, buddy=None):
    """A dark boulder full of shiny blue lumps. They glint at night so nobody has to search."""
    M = _rock(name, half, seed, cuts, .10, .24, 0, hexc("#5f5a7c"), .22)
    if buddy:
        size, at, sd = buddy
        M2 = _rock("_t", size, sd, cuts, .09, .24, 0, hexc("#5f5a7c"), .22)
        M.pieces += M.xform(M2.pieces, loc=at)
        (v, f), (v2, f2) = M.colliders[0], M2.colliders[0]      # one hull around both
        M.colliders = [(np.concatenate([v, v2 + np.array(at)]), list(f) + [tuple(i + len(v) for i in q) for q in f2])]
    rs = np.random.RandomState(seed)
    for p in M.pieces:
        p['c'] = p['c'] * [.80, .77, .88]
    a = M.merged()
    tree = BVHTree.FromPolygons([tuple(v) for v in a['v']], a['f'], all_triangles=False, epsilon=0.0)
    big = max(half)
    for q in range(n):          # spread evenly over the dome, every other one with a little one beside it
        e = .10 + .86 * (q + .5) / n
        w = q * 2.39996 + seed + (rs.rand() - .5) * .5
        d = np.array([math.cos(w) * math.sqrt(1 - e * e), math.sin(w) * math.sqrt(1 - e * e), e])
        c = np.array([0, 0, half[2] * .55])
        hit = tree.ray_cast(Vector(c + d * 4), Vector(-d), 4)
        if hit[0] is None:
            continue
        at, nn = np.array(hit[0]), np.array(hit[1])
        for j in range(1 + (q % 2)):
            s = (.205 if j == 0 else .125) * big * (.85 + rs.rand() * .4)
            off = np.zeros(3)
            if j:
                off = np.cross(nn, rs.normal(size=3))
                off = off / max(np.linalg.norm(off), 1e-6) * .20 * big
            tilt = math.degrees(math.acos(np.clip(nn[2], -1, 1)))
            turn = math.degrees(math.atan2(nn[1], nn[0]))
            k = len(M.pieces)
            b = M.ball((s * .85, s * .85, s), col=[hexc("#8fb4ea"), hexc("#b7d0fa"), hexc("#6f97d8")][(q + j) % 3], seg=6, rings=3, glow=.16)
            facet(b, rs, .20)
            M.xform(M.since(k), rot=(0, 0, rs.rand() * 60))
            M.xform(M.since(k), rot=(0, tilt + (rs.rand() - .5) * 40, 0))
            M.xform(M.since(k), rot=(0, 0, turn), loc=tuple(at - nn * s * .28 + off))
    return ship(M, "nature", .7, strength=.8)


def ore_a():
    return _ore("ore_a", (1.00, .85, .74), 12, 15, 15)


def ore_b():
    return _ore("ore_b", (.72, .66, .98), 27, 15, 14, ((.52, .48, .40), (.72, .34, 0), 33))


def stuff_wood():
    M = Model("stuff_wood")
    rs = np.random.RandomState(3)
    for x, z, y in ((-.19, .18, .02), (.19, .18, -.03), (0, .50, .0)):
        k = len(M.pieces)
        M.cyl(.185, .86, (0, 0, 0), FWD, jitter(rs, hexc("#a8683a"), .06), seg=11, bevel=.02)
        for s in (1, -1):
            M.cyl(.158, .02, (0, .428 * s, 0), FWD, hexc("#f3cd90"), seg=11, bevel=0)
            for r in (.055, .108):
                M.tube([(math.cos(q) * r, .440 * s, math.sin(q) * r) for q in np.linspace(0, 2 * math.pi, 13)], .009, hexc("#c98f52"), seg=4, caps=False)
        M.xform(M.since(k), loc=(x, y, z))
    return ship(M, "pickups", .4)


def stuff_stone():
    M = Model("stuff_stone")
    rs = np.random.RandomState(9)
    for at, r in (((-.22, .04, .19), .26), ((.24, -.04, .17), .23), ((.02, .20, .13), .19), ((.02, .0, .47), .22)):
        b = M.ball((r, r * .92, r * .82), at, (rs.rand() * 40, rs.rand() * 40, rs.rand() * 90), hexc("#b9b3d0"), seg=7, rings=4)
        b['v'] += rs.normal(size=b['v'].shape) * r * .07
        facet(b, rs, .12)
    return ship(M, "pickups", .4)


def stuff_metal():
    M = Model("stuff_metal")
    rs = np.random.RandomState(4)
    for x, z, turn in ((-.235, .12, 0), (.235, .12, 0), (0, .365, 0)):
        k = len(M.pieces)
        M.box((.43, .86, .23), (0, 0, 0), col=jitter(rs, hexc("#8fb4ea"), .06), bevel=.03, seg=1, taper=(.74, .88))
        M.box((.24, .62, .02), (0, 0, .112), col=hexc("#c3d9ff"), bevel=.006, seg=1)
        M.xform(M.since(k), loc=(x, 0, z))
    return ship(M, "pickups", .4)


# ---------------------------------------------------------------------- the yard sale
def sale_sign():
    """A board for the yard sale, with three balloons so that nobody walks past it."""
    M = Model("sale_sign")
    for x, a in ((-.62, -3), (.62, 2)):
        M.box((.10, .09, 1.62), (x, 0, .74), (0, a, 0), WD, .015, 1)
    M.box((1.66, .07, .94), (0, .06, 1.14), (0, -2, 0), RED, .035, 2)
    M.box((1.48, .03, .76), (0, .100, 1.14), (0, -2, 0), WHT, .02, 1)
    for x in (-.76, .76):
        for z in (.76, 1.52):
            nail(M, x, .10, z - x * .035, r=.03)
    knot = (.63, -.02, 1.56)
    for dx, dy, dz, r, c in ((-.20, .02, .92, .20, hexc("#38b6a6")), (.10, -.10, 1.20, .22, YEL), (.34, .06, .82, .19, hexc("#ff6f9f"))):
        p = np.array(knot) + (dx, dy, dz)
        M.tube([knot, np.array(knot) + (dx * .35, dy * .35, dz * .45), p - (0, 0, r * 1.12)], .008, WHT, seg=4)
        M.lathe([(.0, -r * 1.24), (.045, -r * 1.22), (.018, -r * 1.10), (r * .52, -r * .80), (r * .90, -r * .30), (r, r * .10), (r * .86, r * .55), (r * .5, r * .90), (0, r * 1.02)], tuple(p), col=c, seg=14, glow=.12)
    return ship(M, "props", .4)


ALL = [lambda t=t, f=f: f(t) for f in (axe, pickaxe, roof) for t in range(3)] + [clock, vendor, ore_a, ore_b, stuff_wood, stuff_stone, stuff_metal, sale_sign]
