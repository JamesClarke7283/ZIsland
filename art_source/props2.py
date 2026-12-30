# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland props, part 2: graveyard, camp, beach, harbour, army, ruins, pickups and oddities."""
import numpy as np, math
from zkit import *
from buildings import ship, jitter, _planks, WD, WDD, W1, W2, W3, ST, WHT, YEL, BLK, MT, MTD, MTL, NAIL
from nature import leaf, crown, STEM, STEMD, SANDY, RK, RKL, RKD, MOSS
from props import B, plk, spin, _wheel, RED, TEAL, BLUE, PURP, PINK, ORG, GRN, CREAM, IRON, IRONL, GLASS, GLOWY, DIRT, RUB

GS, GSD, OLIVE, OLIVED, KHAKI, BONE = hexc("#a9a6bd"), hexc("#827e9c"), hexc("#7d8f4a"), hexc("#5d6c38"), hexc("#cdb980"), hexc("#fff4d6")


def _skull(M, s=1.0, glow=0.0, col=BONE):
    """Cartoon skull centred on its own middle, facing +Y."""
    k = len(M.pieces)
    M.ball((.30, .30, .28), (0, 0, .08), col=col, seg=12, rings=8, glow=glow)
    B(M, (.30, .26, .20), (0, .06, -.20), col, bevel=.06, seg=2, glow=glow)
    for x in (1, -1):
        M.ball((.09, .06, .11), (.115 * x, .255, .05), (0, 10 * x, 0), BLK, 8, 6)
    M.ball((.035, .04, .05), (0, .29, -.08), col=BLK, seg=6, rings=4)
    for i in range(4):
        plk(M, (.045, .03, .09), (-.09 + i * .06, .19, -.27), WHT if i % 2 else col, glow=glow)
    M.xform(M.since(k), scale=s)


# ------------------------------------------------------------------------- graveyard
def _mound(M):
    M.ball((.52, 1.0, .20), (0, 1.0, 0), col=DIRT, seg=11, rings=6, top=.5)


def grave_a():
    M = Model("grave_a")
    pts = [(-.40, 0), (.40, 0), (.40, .62)] + [(math.cos(a) * .40, .62 + math.sin(a) * .36) for a in np.linspace(.3, math.pi - .3, 6)] + [(-.40, .62)]
    M.slab(pts, -.10, .10, (0, 0, .04), (90, 0, 180), GS, .04, 1)
    B(M, (1.0, .36, .14), (0, 0, .06), GSD, bevel=.03)
    for z, w in ((.72, .36), (.58, .44), (.44, .30)):
        plk(M, (w, .02, .045), (0, .105, z), GSD)
    leaf(M, (.40, .12, .05), 40, .35, .10, 70, 40, 3, STEMD, STEM, .2)
    _mound(M)
    M.xform(M.pieces[:1], rot=(3, 4, 0))
    M.collide((.85, .3, 1.0), (0, 0, .5))
    return ship(M, "props", .5)


def grave_b():
    M = Model("grave_b")
    B(M, (.26, .20, 1.25), (0, 0, .62), GS, (0, -5, 0), .035)
    B(M, (.86, .20, .26), (.0, 0, .86), GS, (0, -5, 0), .035)
    M.lathe([(.17, -.04), (.26, -.04), (.26, .04), (.17, .04)], (0, 0, .86), (90, 0, 0), GSD, 12)
    B(M, (.70, .44, .16), (0, 0, .07), GSD, bevel=.03)
    _mound(M)
    M.collide((.6, .3, 1.2), (0, 0, .6))
    return ship(M, "props", .5)


def grave_c():
    """Skull headstone."""
    M = Model("grave_c")
    M.box((.74, .26, .95), (0, 0, .48), (0, 0, 0), GS, .05, 1, taper=(.86, .9))
    B(M, (.95, .42, .14), (0, 0, .07), GSD, bevel=.03)
    B(M, (.80, .34, .12), (0, 0, .98), GSD, bevel=.03)
    k = len(M.pieces)
    _skull(M, .62)
    spin(M, k, loc=(0, .06, 1.22))
    plk(M, (.42, .02, .06), (0, .14, .66), GSD)
    plk(M, (.30, .02, .06), (0, .14, .50), GSD)
    M.lathe([(0, 0), (.05, 0), (.045, .16), (0, .17)], (.52, .18, 0), col=CREAM, seg=6)
    M.ball((.025, .025, .05), (.52, .18, .21), col=YEL, seg=5, rings=4, glow=1)
    M.collide((.8, .35, 1.3), (0, 0, .65))
    return ship(M, "props", .5)


def grave_open():
    """Somebody already left."""
    M = Model("grave_open")
    B(M, (1.0, 2.1, .06), (0, 1.1, .02), BLK, bevel=0)
    rs = np.random.RandomState(4)
    for i in range(16):
        t = i / 16 * 2 * math.pi
        x, y = math.cos(t) * .68, 1.1 + math.sin(t) * 1.25
        M.ball((.24, .24, .15), (x, y, .02), (0, 0, t * 57), jitter(rs, DIRT, .12), 7, 4)
    M.ball((.55, .80, .48), (1.25, 1.2, 0), col=DIRT, seg=10, rings=6, top=.5)
    M.tube([(1.25, 1.0, .35), (1.42, .8, 1.35)], .03, W2, 5)
    B(M, (.26, .05, .10), (1.43, .79, 1.38), W2, (0, 0, 10), .02)
    pts = [(-.38, 0), (.38, 0), (.36, .66), (.20, .90), (-.05, .96), (-.32, .80), (-.38, .60)]
    M.slab(pts, -.09, .09, (0, -.10, .0), (90, 8, 180), GS, .04, 1)
    M.collide((.8, .3, .9), (0, -.1, .45))
    return ship(M, "props", .5)


def coffin():
    M = Model("coffin")
    o = [(-.24, -.95), (.24, -.95), (.40, .45), (.24, .98), (-.24, .98), (-.40, .45)]
    M.slab(o, 0, .36, col=WD, bevel=.02, seg=1)
    M.slab([(x * .82, y * .92) for x, y in o], .30, .37, col=PURP, bevel=0, flat=True)
    M.slab([(x * 1.06, y * 1.03) for x, y in o], 0, .08, (.62, .02, .06), (0, 28, 6), W2, .02, 1)
    plk(M, (.06, .62, .02), (.66, .10, .20), YEL, (0, 28, 6))
    plk(M, (.30, .06, .02), (.66, .26, .20), YEL, (0, 28, 6))
    M.collide((.8, 1.9, .4), (0, 0, .2))
    return ship(M, "props", .5)


def mausoleum():
    M = Model("mausoleum"); M.aomin = .4
    B(M, (4.6, 5.0, .30), (0, 0, .15), GSD, bevel=.05)
    B(M, (4.2, 4.6, .26), (0, 0, .40), GS, bevel=.05)
    B(M, (3.4, 3.7, 2.7), (0, -.25, 1.85), GS, bevel=.05)
    rs = np.random.RandomState(2)
    for i in range(18):
        a, z, x = rs.randint(4), .8 + rs.rand() * 2.0, (rs.rand() - .5) * 2.6
        k = len(M.pieces)
        B(M, (.55, .05, .26), (x, (1.85 if a % 2 == 0 else 1.70), z), jitter(rs, GSD, .08) * 1.12, bevel=.02)
        spin(M, k, (0, 0, a * 90), (0, -.25, 0))
    for x in (-1.55, -.75, .75, 1.55):
        M.lathe([(.24, 0), (.24, .10), (.17, .18), (.15, 2.35), (.24, 2.46), (.24, 2.58)], (x, 1.95, .52), col=WHT, seg=10)
    B(M, (4.1, 4.7, .30), (0, 0, 3.26), GSD, bevel=.05)
    M.prism([(-2.15, 0), (2.15, 0), (0, 1.15)], 4.75, (0, 0, 3.40), (0, 0, 90), GS, .03, 1)
    B(M, (1.35, .12, 2.10), (0, 1.62, 1.55), BLK, bevel=.02)
    for i in range(6):
        M.tube([(-.52 + i * .21, 1.72, .55), (-.52 + i * .21, 1.72, 2.5)], .025, IRONL, 5)
    for z in (.9, 1.7, 2.35):
        plk(M, (1.25, .05, .05), (0, 1.72, z), IRONL)
    k = len(M.pieces)
    _skull(M, 1.5)
    spin(M, k, loc=(0, 2.45, 3.85))
    for s in (1, -1):
        k = len(M.pieces)
        M.lathe([(.20, 0), (.20, .08), (.07, .14), (.06, .55), (.20, .70), (.24, .84), (.18, .84), (0, .74)], col=GSD, seg=9)
        M.lathe([(0, 0), (.12, .06), (.10, .20), (.03, .36), (0, .42)], (0, 0, .76), col=hexc("#59f08a"), seg=7, glow=1)
        spin(M, k, loc=(1.95 * s, 2.35, .52))
    M.collide((4.6, 5.0, .52), (0, 0, .26))
    M.collide((3.6, 3.8, 3.0), (0, -.25, 1.8))
    M.collide((4.4, 4.8, 1.0), (0, 0, 3.6))
    for x in (-1.55, -.75, .75, 1.55):
        M.collide((.34, .34, 2.6), (x, 1.95, 1.8))
    return ship(M, "props", 1.3, empties=dict(fire_a=(1.95, 2.35, 1.6), fire_b=(-1.95, 2.35, 1.6)))


def iron_fence():
    M = Model("iron_fence")
    for z in (.22, 1.12):
        plk(M, (2.0, .05, .06), (0, 0, z), IRON, aomin=.8)
    for i in range(7):
        x = -.86 + i * .285
        M.tube([(x, 0, 0), (x, 0, 1.34)], .02, IRON, 4)
        M.lathe([(.0, -.04), (.05, .02), (0, .14)], (x, 0, 1.36), col=IRONL, seg=4)
    B(M, (.22, .22, 1.30), (-1.0, 0, .65), GSD, bevel=.03)
    B(M, (.30, .30, .10), (-1.0, 0, 1.33), GS, bevel=.03)
    M.collide((2.0, .16, 1.4), (0, 0, .7))
    return ship(M, "props", .4)


def iron_gate():
    """3.4 m gateway with an arch that spells trouble."""
    M = Model("iron_gate")
    for s in (1, -1):
        B(M, (.55, .55, 2.6), (1.7 * s, 0, 1.3), GS, bevel=.04)
        B(M, (.72, .72, .16), (1.7 * s, 0, 2.66), GSD, bevel=.04)
        k = len(M.pieces)
        _skull(M, .7)
        spin(M, k, loc=(1.7 * s, 0, 2.94))
        k = len(M.pieces)       # open leaf
        for i in range(5):
            M.tube([(.12 + i * .27, 0, .08), (.12 + i * .27, 0, 1.70 + .10 * i)], .022, IRON, 4)
        for z in (.25, 1.35):
            plk(M, (1.25, .04, .06), (.66, 0, z), IRON, aomin=.8)
        spin(M, k, (0, 0, 118 if s < 0 else 62), (1.42 * s, .1, 0))
    pts = [(-1.55 + i * .31, 0, 2.75 + .62 * math.sin(math.pi * i / 10)) for i in range(11)]
    M.tube(pts, .04, IRON, 5)
    M.tube([(x, y, z + .30) for x, y, z in pts], .04, IRON, 5)
    for i in range(1, 10, 2):
        M.tube([pts[i], (pts[i][0], 0, pts[i][2] + .30)], .022, IRON, 4)
    for s in (1, -1):
        M.collide((.6, .6, 2.7), (1.7 * s, 0, 1.35))
    return ship(M, "props", .6)


# ------------------------------------------------------------------------------ camp
def campfire():
    M = Model("campfire")
    rs = np.random.RandomState(3)
    for i in range(9):
        a = i * 40
        r = math.radians(a)
        M.ball((.17, .13, .12), (math.cos(r) * .58, math.sin(r) * .58, .06), (0, 0, a), jitter(rs, [RK, RKL, RKD][i % 3], .06), 7, 5)
    for i in range(5):
        a = i * 72
        r = math.radians(a)
        M.tube([(math.cos(r) * .46, math.sin(r) * .46, .04), (math.cos(r) * .05, math.sin(r) * .05, .46)], [.075, .06], jitter(rs, WD, .1), 6)
    M.lathe([(.40, .02), (0, .05)], col=hexc("#4a4052"), seg=9)
    return ship(M, "props", .5, empties=dict(fire=(0, 0, .15)))


def picnic_table():
    M = Model("picnic_table")
    rs = np.random.RandomState(1)
    for i in range(4):
        B(M, (2.1, .19, .05), (0, -.30 + i * .20, .76), jitter(rs, W1), bevel=.01)
    for y in (-.74, .74):
        B(M, (2.1, .26, .05), (0, y, .44), jitter(rs, W1), bevel=.01)
    for x in (-.74, .74):
        for s in (1, -1):
            B(M, (.08, .11, 1.02), (x, .36 * s, .38), WD, (34 * s, 0, 0), .012)
        B(M, (.08, 1.55, .10), (x, 0, .38), WD, bevel=.012)
    M.lathe([(0, 0), (.14, .01), (.16, .03), (0, .02)], (-.4, .1, .79), col=RED, seg=10)
    M.lathe([(0, 0), (.06, 0), (.06, .12), (0, .12)], (.2, -.1, .79), col=ORG, seg=8)
    M.lathe([(0, 0), (.10, 0), (.10, .03), (.09, .09), (0, .11)], (-.4, .1, .82), col=hexc("#e0a050"), seg=9)
    M.collide((2.1, .85, .8), (0, 0, .4))
    M.collide((2.1, 1.75, .46), (0, 0, .23))
    return ship(M, "props", .5)


def sleeping_bag():
    M = Model("sleeping_bag")
    M.box((.72, 1.8, .16), (0, 0, .09), (0, 0, 0), np.array([1, 1, 1.0]), .07, 2, region="shirt", taper=(.94, .97))
    B(M, (.60, .40, .15), (0, -.72, .19), WHT, bevel=.06, seg=2)
    for i in range(4):
        plk(M, (.66, .02, .02), (0, -.32 + i * .32, .175), WHT)
    return ship(M, "props", .4)


def cooler():
    M = Model("cooler")
    B(M, (.72, .44, .36), (0, 0, .20), BLUE, bevel=.05, seg=2)
    B(M, (.76, .48, .12), (0, 0, .43), WHT, bevel=.04, seg=2)
    M.tube([(-.38, 0, .34), (-.42, 0, .52), (.42, 0, .52), (.38, 0, .34)], .018, MTD, 4)
    return ship(M, "props", .4)


def canoe():
    M = Model("canoe")
    N = 11
    V, F = [], []
    for i in range(N):
        t = i / (N - 1) * 2 - 1
        w = .46 * (1 - abs(t) ** 2.6) + .015
        y = t * 2.2
        lift = .30 * abs(t) ** 3
        for q in (-1, -.72, 0, .72, 1):
            V.append((w * q, y, (.40 if abs(q) == 1 else (.12 if q else .04)) + lift))
    m = 5
    for i in range(N - 1):
        for j in range(m - 1):
            a = i * m + j
            F.append((a, a + m, a + m + 1, a + 1))
    V = np.array(V)
    M.add(V, F, np.array([1, 1, 1.0]), region="shirt", n=face_weighted_normals(V, F) * -1 if face_weighted_normals(V, F)[2][2] > 0 else None)
    p = M.pieces[-1]
    n = face_weighted_normals(V, F)
    out = n[N // 2 * m + 2][2] < 0
    if not out:
        p['f'] = [f[::-1] for f in p['f']]
    p['n'] = n if out else -n
    M.add(V * np.array([.94, .97, 1]) + np.array([0, 0, .03]), [f[::-1] for f in p['f']], W2, n=-p['n'])
    for s in (1, -1):
        M.tube([(s * (.46 * (1 - abs(i / 10 * 2 - 1) ** 2.6) + .02), (i / 10 * 2 - 1) * 2.2, .41 + .30 * abs(i / 10 * 2 - 1) ** 3) for i in range(11)], .025, W3, 4)
    for y in (-.8, .8):
        B(M, (.80, .24, .04), (0, y, .33), W3, bevel=.01)
    M.tube([(.15, -.9, .44), (-.12, .9, .50)], .02, W2, 5)
    M.ball((.10, .24, .02), (-.16, 1.10, .51), (0, 0, 8), RED, 8, 4)
    M.collide((.9, 3.8, .5), (0, 0, .25))
    return ship(M, "props", .5)


# ------------------------------------------------------------------------------ beach
def parasol():
    M = Model("parasol")
    k = len(M.pieces)
    M.tube([(0, 0, -.2), (0, 0, 2.3)], .03, WHT, 6)
    seg = 8
    for i in range(seg):
        V, F = [(0, 0, 2.42)], []
        a0, a1 = i * 2 * math.pi / seg, (i + 1) * 2 * math.pi / seg
        am = (a0 + a1) / 2
        ring = [(.62, 2.32), (1.18, 2.05), (1.34, 1.88)]
        for r, z in ring:
            for a, d in ((a0, 0), (am, -.03), (a1, 0)):
                rr = r * (1 if a != am else .97)
                V.append((math.cos(a) * rr, math.sin(a) * rr, z + d))
        F = [(0, 1, 2), (0, 2, 3)]
        for q in range(2):
            b = 1 + q * 3
            F += [(b, b + 3, b + 4, b + 1), (b + 1, b + 4, b + 5, b + 2)]
        V = np.array(V)
        c = np.array([1, 1, 1.0]) if i % 2 else WHT
        n = face_weighted_normals(V, F)
        M.add(V, F, c, region="shirt" if i % 2 else "none", aomin=.8)
        M.add(V - np.array([0, 0, .015]), [f[::-1] for f in F], np.asarray(c) * .8, region="shirt" if i % 2 else "none", n=-n, aomin=.7)
    M.ball(.06, (0, 0, 2.46), col=YEL, seg=6, rings=5)
    spin(M, k, (8, -7, 0))
    M.collide((.12, .12, 2.2), (0, 0, 1.1))
    return ship(M, "props", .5)


def lounger():
    M = Model("lounger")
    for i in range(6):
        plk(M, (.66, .17, .04), (0, .85 - i * .20, .34), W1)
    for i in range(4):
        plk(M, (.66, .17, .04), (0, -.33 - i * .15, .40 + i * .13), W1, (-41, 0, 0))
    for s in (1, -1):
        B(M, (.05, 1.95, .07), (.33 * s, .05, .29), WD, bevel=.01)
        for y in (.8, -.6):
            B(M, (.05, .06, .30), (.33 * s, y, .14), WD, bevel=.01)
    M.box((.50, 1.15, .03), (0, .30, .375), (0, 0, 2), np.array([1, 1, 1.0]), 0, 1, region="shirt", flat=True, aomin=.85)
    M.collide((.7, 1.9, .4), (0, 0, .2))
    return ship(M, "props", .4)


def surfboard():
    """Stuck upright in the sand."""
    M = Model("surfboard")
    pts = [(math.sin(t) * .30 * (1 - .12 * math.cos(t)), -math.cos(t) * 1.05) for t in np.linspace(0, 2 * math.pi, 18, endpoint=False)]
    k = len(M.pieces)
    M.slab(pts, -.035, .035, col=np.array([1, 1, 1.0]), bevel=.025, seg=1, region="shirt")
    plk(M, (.05, 1.9, .085), (0, 0, 0), WHT)
    M.slab([(x * .55, y * .22 + .35) for x, y in pts], -.043, .043, col=YEL, bevel=0, flat=True)
    spin(M, k, (84, 0, 0), (0, 0, .80))
    M.xform(M.since(k), rot=(0, 7, 0))
    M.collide((.5, .15, 1.8), (0, 0, .9))
    return ship(M, "props", .4)


def sandcastle():
    M = Model("sandcastle")
    S1 = hexc("#f2d492")
    M.box((1.1, 1.1, .30), (0, 0, .15), (0, 0, 0), S1, .05, 1, taper=(.86, .86))
    for x in (-.42, .42):
        for y in (-.42, .42):
            M.lathe([(.20, 0), (.16, .50), (.19, .52), (.19, .60), (0, .60)], (x, y, 0), col=S1, seg=8)
            M.lathe([(.17, 0), (0, .24)], (x, y, .60), col=S1 * .94, seg=8)
    M.lathe([(.24, .2), (.20, .85), (.24, .88), (.24, .98), (0, .98)], col=S1, seg=9)
    M.tube([(0, 0, .95), (0, 0, 1.42)], .012, W3, 4)
    M.add(np.array([(0, 0, 1.42), (0, 0, 1.22), (.26, 0, 1.32)]), [(0, 1, 2)], RED, aomin=.9)
    M.add(np.array([(0, 0, 1.42), (0, 0, 1.22), (.26, 0, 1.32)]), [(2, 1, 0)], RED, aomin=.9)
    M.lathe([(0, 0), (.11, 0), (.15, .22), (.13, .22), (.10, .03), (0, .03)], (.85, .3, 0), col=BLUE, seg=9)
    plk(M, (.10, .24, .02), (.70, .75, .02), RED, (0, 0, 30))
    return ship(M, "props", .5)


def beach_ball():
    M = Model("beach_ball")
    M.ball(.30, (0, 0, .30), (20, 15, 0), WHT, 12, 9, paint=lambda v, n, c: np.array([[RED, WHT, BLUE, WHT, YEL, WHT][int(((math.atan2(q[1], q[0]) / (2 * math.pi)) % 1) * 6) % 6] for q in v]))
    return ship(M, "props", .3)


def lifeguard():
    """Lifeguard tower."""
    M = Model("lifeguard")
    for x in (-.95, .95):
        for y in (-.9, .9):
            B(M, (.14, .14, 2.3), (x * 1.08, y * 1.08, 1.05), WHT, (y * -3, x * 3, 0), .02)
    _k = len(M.pieces)
    for i in range(7):
        B(M, (2.3, .32, .07), (0, -1.05 + i * .35, 2.15), W1, bevel=.012)
    B(M, (2.0, .10, 1.4), (0, -1.0, 2.9), RED, bevel=.02)
    for s in (1, -1):
        B(M, (.10, 1.4, 1.4), (.95 * s, -.30, 2.9), RED, bevel=.02)
        B(M, (.14, .14, 2.0), (.95 * s, .95, 3.1), WHT, bevel=.02)
        plk(M, (.12, .10, .40), (.985 * s, -.30, 2.95), WHT)
        plk(M, (.12, .40, .10), (.985 * s, -.30, 2.95), WHT)
        plk(M, (.06, .8, .08), (.98 * s, .60, 2.75), WHT)
    for s in (1, -1):
        B(M, (1.55, 2.9, .08), (.66 * s, 0, 4.12), TEAL, (0, 22 * s, 0), .02)
    for i in range(6):
        plk(M, (.75, .10, .05), (0, 1.25 + (5 - i) * .16, .30 + i * .34), W2)
    for s in (1, -1):
        B(M, (.07, .10, 2.5), (.42 * s, 1.68, 1.05), WHT, (26, 0, 0), .012)
    M.lathe([(.18, -.05), (.24, -.05), (.24, .05), (.18, .05)], (0, 1.10, 2.02), (90, 0, 0), ORG, 12)
    M.collide((2.3, 2.4, .12), (0, 0, 2.15))
    M.collide((2.0, .12, 1.4), (0, -1, 2.9))
    for s in (1, -1):
        M.collide((.12, 1.4, 1.4), (.95 * s, -.3, 2.9))
    M.collide((.8, 2.5, .12), (0, 1.75, 1.08), (-64, 0, 0))
    return ship(M, "props", .9)


def tiki():
    M = Model("tiki")
    rs = np.random.RandomState(2)
    M.lathe([(.36, 0), (.34, .5), (.40, .55), (.40, .95), (.36, 1.0), (.36, 1.75), (.42, 1.85), (.40, 2.15), (.20, 2.25), (0, 2.25)], col=W2, seg=10)
    for z, c in ((.52, RED), (1.86, TEAL), (1.02, YEL)):
        M.lathe([(.41, -.05), (.44, -.05), (.44, .05), (.41, .05)], (0, 0, z), col=c, seg=10)
    for s in (1, -1):
        M.ball((.13, .07, .10), (.16 * s, .34, 1.60), (0, 12 * s, 0), WHT, 8, 6)
        M.ball((.05, .05, .06), (.15 * s, .40, 1.59), col=BLK, seg=6, rings=5)
        B(M, (.26, .10, .07), (.17 * s, .36, 1.74), WDD, (0, -20 * s, 0), .02)
        for i in range(3):
            leaf(M, (.20 * s, 0, 2.15), 90 * s + (i - 1) * 40, .55, .16, 60, 60, 4, hexc("#c94a3a"), ORG, .2)
    B(M, (.16, .14, .24), (0, .38, 1.42), W3, bevel=.04)
    B(M, (.50, .10, .22), (0, .36, 1.17), BLK, bevel=.03)
    for i in range(4):
        plk(M, (.09, .04, .08), (-.17 + i * .113, .41, 1.23), WHT)
        plk(M, (.09, .04, .07), (-.17 + i * .113, .41, 1.10), WHT)
    M.collide((.8, .8, 2.2), (0, 0, 1.1))
    return ship(M, "props", .6)


def tiki_torch():
    M = Model("tiki_torch")
    M.tube([(0, 0, -.1), (0, 0, 1.7)], .035, W3, 6)
    M.lathe([(.05, 0), (.10, .10), (.12, .28), (.09, .30), (0, .28)], (0, 0, 1.62), col=W2, seg=8)
    M.lathe([(0, 0), (.075, .05), (.06, .16), (.02, .28), (0, .32)], (0, 0, 1.90), col=ORG, seg=7, glow=1)
    M.lathe([(0, 0), (.04, .03), (.03, .10), (0, .20)], (0, .03, 1.90), col=YEL, seg=6, glow=1)
    return ship(M, "props", .3, empties=dict(light=(0, 0, 2.1)))


def rowboat():
    M = Model("rowboat")
    N = 9
    V, F = [], []
    for i in range(N):
        t = i / (N - 1)
        w = .68 * math.sin(math.pi * min(1, .28 + .72 * (1 - t) ** .75)) if t > 0 else .56
        w = [.52, .62, .68, .70, .68, .60, .46, .26, .02][i]
        y = -1.5 + t * 3.2
        lift = .22 * t ** 3
        for q in (-1, -.80, 0, .80, 1):
            V.append((w * q, y, (.56 if abs(q) == 1 else (.14 if q else .06)) + lift))
    m = 5
    for i in range(N - 1):
        for j in range(m - 1):
            a = i * m + j
            F.append((a, a + 1, a + m + 1, a + m))
    F.append((4, 3, 2, 1, 0))
    V = np.array(V)
    n = face_weighted_normals(V, F)
    if n[4 * m + 2][2] > 0:
        F = [f[::-1] for f in F]; n = -n
    M.add(V, F, np.array([1, 1, 1.0]), n=n, region="shirt")
    M.add(V * np.array([.92, .97, 1]) + np.array([0, .01, .03]), [f[::-1] for f in F], W2, n=-n)
    for s in (1, -1):
        M.tube([(V[i * m + (4 if s > 0 else 0)][0], V[i * m][1], V[i * m][2]) for i in range(N)], .04, WHT, 5)
        M.tube([(.55 * s, -.2, .64), (1.25 * s, .5, .40)], .025, W3, 5)
        M.ball((.09, .22, .02), (1.40 * s, .66, .35), (0, 10 * s, -45 * s), W3, 7, 4)
    for y in (-.95, 0, .85):
        B(M, (1.15 if y < .5 else .85, .26, .05), (0, y, .42), W3, bevel=.012)
    M.collide((1.3, 3.0, .6), (0, 0, .3))
    return ship(M, "props", .6)


def buoy():
    M = Model("buoy")
    M.lathe([(0, -.3), (.55, -.25), (.70, .0), (.60, .22), (.30, .28), (.22, 1.10), (.12, 1.16), (0, 1.16)], col=RED, seg=11, paint=lambda v, n, c: np.where((v[:, 2:3] > .30) & (v[:, 2:3] < .75), WHT, c))
    M.ball(.12, (0, 0, 1.26), col=GLOWY, seg=8, rings=6, region="accent", glow=1)
    M.collide((1.1, 1.1, 1.0), (0, 0, .4))
    return ship(M, "props", .5, floor=None)


def anchor():
    M = Model("anchor")
    k = len(M.pieces)
    M.tube([(0, 0, .1), (0, 0, 1.5)], .06, MTD, 6)
    M.tube([(math.sin(t) * .58, 0, .66 - math.cos(t) * .58) for t in np.linspace(-1.35, 1.35, 9)], .065, MTD, 6)
    for s in (1, -1):
        M.lathe([(0, .26), (.13, 0), (0, -.06)], (.60 * s, 0, .58), (0, 10 * s, 0), MTD, 4)
    M.tube([(-.36, 0, 1.34), (.36, 0, 1.34)], .05, W2, 6)
    M.lathe([(.09, -.02), (.13, -.02), (.13, .02), (.09, .02)], (0, 0, 1.62), (90, 0, 0), MTD, 10)
    spin(M, k, (-22, 14, 0))
    M.collide((1.1, .4, 1.4), (0, .2, .7))
    return ship(M, "props", .4)


# ---------------------------------------------------------------------------- harbour
def dock():
    """4 m pier section, 2.6 m wide; planks at z = 0, piles go down into the water."""
    M = Model("dock")
    rs = np.random.RandomState(6)
    for i in range(11):
        B(M, (2.6 + (rs.rand() - .5) * .10, .34, .08), ((rs.rand() - .5) * .05, -1.82 + i * .365, -.04), jitter(rs, [W1, W2, W3][rs.randint(3)], .08), (0, 0, (rs.rand() - .5) * 1.6), .012)
    for s in (1, -1):
        B(M, (.16, 4.0, .18), (1.05 * s, 0, -.17), WD, bevel=.015)
        for y in (-1.6, 1.0):
            M.cyl(.14, 3.4, (1.28 * s, y, -1.0), col=WD, seg=8, bevel=.03)
            M.lathe([(.145, -.05), (.17, -.05), (.17, .05), (.145, .05)], (1.28 * s, y, .30), col=W3, seg=8)
    M.collide((2.6, 4.0, .16), (0, 0, -.08))
    for s in (1, -1):
        for y in (-1.6, 1.0):
            M.collide((.28, .28, 1.0), (1.28 * s, y, .2))
    return ship(M, "props", .7, floor=None)


def container():
    """6 m shipping container, body takes the shirt tint."""
    M = Model("container"); M.aomin = .5
    W = np.array([1, 1, 1.0])
    B(M, (2.36, 5.92, 2.44), (0, 0, 1.30), W * .92, bevel=.02, region="shirt")
    for s in (1, -1):
        for i in range(14):
            plk(M, (.07, .20, 2.2), (1.19 * s, -2.72 + i * .418, 1.30), W, region="shirt", aomin=.7)
        for y in (-2.96, 2.96):
            B(M, (.18, .18, 2.60), (1.16 * s, y, 1.30), W * .8, bevel=.02, region="shirt")
        for z in (.08, 2.54):
            B(M, (.14, 6.0, .16), (1.16 * s, 0, z), W * .8, bevel=.02, region="shirt")
    for x in (-.56, .56):
        B(M, (1.06, .06, 2.20), (x, 2.98, 1.30), W, bevel=.015, region="shirt")
        for d in (-.24, .24):
            M.tube([(x + d, 3.04, .2), (x + d, 3.04, 2.4)], .025, MTL, 5)
        B(M, (.44, .05, .05), (x, 3.07, 1.1), MTL, bevel=.01)
    plk(M, (.07, 1.3, .60), (1.235, .8, 1.75), WHT)
    M.collide((2.4, 6.0, 2.6), (0, 0, 1.3))
    return ship(M, "props", 1.0)


def lobster_trap():
    M = Model("lobster_trap")
    B(M, (.90, .60, .05), (0, 0, .03), WD, bevel=.01)
    for x in (-.43, 0, .43):
        M.tube([(x, math.cos(a) * .29, .04 + math.sin(a) * .36) for a in np.linspace(0, math.pi, 7)], .02, WD, 4)
    for i in range(7):
        a = i * math.pi / 6
        plk(M, (.90, .05, .02), (0, math.cos(a) * .30, .04 + math.sin(a) * .37), W1, (90 - math.degrees(a), 0, 0))
    M.ball((.14, .10, .07), (0, 0, .12), col=RED, seg=7, rings=5)
    return ship(M, "props", .4)


def rope_coil():
    M = Model("rope_coil")
    for i in range(3):
        M.lathe([(.22 - i * .02, -.05), (.30, -.055), (.36, 0), (.30, .055), (.22 - i * .02, .05)], (.01 * i, 0, .06 + i * .10), col=W3 * (1 - .06 * (i % 2)), seg=11)
    M.tube([(.30, 0, .08), (.55, .12, .04), (.80, .02, .04)], .045, W3, 5)
    return ship(M, "props", .3)


def crane():
    """Harbour crane."""
    M = Model("crane"); M.aomin = .45
    for x in (-1.6, 1.6):
        for y in (-1.6, 1.6):
            B(M, (.30, .30, 5.2), (x, y, 2.6), YEL, bevel=.04)
        for z0 in (0, 2.6):
            M.tube([(x, -1.6, z0 + .2), (x, 1.6, z0 + 2.4)], .07, YEL * .9, 5)
    for y in (-1.6, 1.6):
        B(M, (3.5, .26, .30), (0, y, 5.1), YEL, bevel=.04)
        B(M, (3.5, .20, .22), (0, y, 2.6), YEL, bevel=.04)
    B(M, (3.9, 3.9, .24), (0, 0, 5.36), MTD, bevel=.04)
    M.cyl(1.0, .4, (0, 0, 5.66), col=MTD, seg=14, bevel=.05)
    B(M, (1.9, 2.3, 1.9), (0, -.4, 6.8), YEL, bevel=.10, seg=2)
    B(M, (1.3, .08, .9), (0, .78, 7.05), GLASS, bevel=.03, glow=.1)
    for s in (1, -1):
        M.tube([(.55 * s, .6, 6.0), (.35 * s, 8.6, 11.4)], .10, YEL, 6)
        M.tube([(.55 * s, .6, 7.7), (.25 * s, 8.6, 11.8)], .07, YEL * .9, 5)
    for i in range(7):
        t = i / 6
        y, z = .6 + 8.0 * t, 6.0 + 5.4 * t
        plk(M, (1.05 - .4 * t, .09, .09), (0, y, z), YEL * .9)
        M.tube([(.5 - .2 * t, y, z), (-.5 + .2 * t, y + 1.1, z + 1.0 + .3 * (1 - t))], .045, YEL * .9, 4)
    M.tube([(0, 8.5, 11.4), (0, 8.5, 4.6)], .035, BLK, 4)
    B(M, (.34, .24, .40), (0, 8.5, 4.4), RED, bevel=.05)
    M.tube([(0, 8.5, 4.2), (0, 8.5, 3.95), (.16, 8.5, 3.78), (.10, 8.5, 3.60), (-.06, 8.5, 3.66)], .05, MTD, 5)
    for x in (-1.6, 1.6):
        for y in (-1.6, 1.6):
            M.collide((.35, .35, 5.2), (x, y, 2.6))
    M.collide((3.9, 3.9, .3), (0, 0, 5.36))
    M.collide((1.9, 2.3, 2.0), (0, -.4, 6.7))
    return ship(M, "props", 1.4)


# --------------------------------------------------------------------------- military
def sandbags():
    M = Model("sandbags")
    rs = np.random.RandomState(5)
    S1 = hexc("#d8bf87")
    for r in range(3):
        n = 4 if r % 2 == 0 else 3
        for i in range(n):
            x = (i - (n - 1) / 2) * .54
            B(M, (.56, .36, .22), (x, (rs.rand() - .5) * .05, .12 + r * .20), jitter(rs, S1, .10), ((rs.rand() - .5) * 6, (rs.rand() - .5) * 6, (rs.rand() - .5) * 10), .085, 2)
    M.collide((2.1, .4, .66), (0, 0, .33))
    return ship(M, "props", .4)


def ammo_crate():
    M = Model("ammo_crate")
    B(M, (1.0, .52, .42), (0, 0, .24), OLIVE, bevel=.03)
    B(M, (1.04, .56, .10), (0, 0, .48), OLIVED, bevel=.025)
    for x in (-.32, .32):
        B(M, (.08, .60, .48), (x, 0, .26), OLIVED, bevel=.015)
    plk(M, (.38, .02, .14), (0, .265, .26), YEL)
    for s in (1, -1):
        M.tube([(.52 * s, -.12, .30), (.58 * s, -.10, .24), (.58 * s, .10, .24), (.52 * s, .12, .30)], .02, W3, 4)
    M.collide((1.05, .6, .53), (0, 0, .27))
    return ship(M, "props", .4)


def tank():
    """Chubby cartoon tank, very abandoned."""
    M = Model("tank"); M.aomin = .4
    for s in (1, -1):
        pr = [(-2.3, .55), (-1.8, .10), (1.8, .10), (2.4, .62), (2.2, 1.05), (-2.1, 1.05)]
        k = len(M.pieces)
        M.prism(pr, .62, col=RUB, bevel=.10, seg=2)
        for i in range(5):
            M.lathe([(0, -.36), (.20, -.36), (.33, -.34), (.34, .34), (.20, .36), (0, .36)], (0, -1.5 + i * .75, .46), (0, 90, 0), OLIVED, 11)
        for i in range(10):
            plk(M, (.66, .12, .07), (0, -2.0 + i * .44, 1.08), RUB * 1.2)
        spin(M, k, loc=(1.15 * s, 0, 0))
        B(M, (.80, 4.6, .10), (1.18 * s, 0, 1.16), OLIVE, bevel=.03)
    M.prism([(-2.1, .45), (1.7, .45), (2.45, .95), (1.7, 1.45), (-2.1, 1.40)], 1.75, col=OLIVE, bevel=.08, seg=2)
    k = len(M.pieces)
    M.lathe([(1.05, 0), (1.12, .12), (1.02, .52), (.72, .74), (0, .80)], (0, 0, 0), col=OLIVE, seg=14, squash=(1, 1.12))
    M.tube([(0, .9, .36), (0, 2.6, .50), (0, 3.0, .53)], [.17, .14, .14], OLIVED, 9)
    M.lathe([(.14, -.20), (.22, -.18), (.24, .0), (.22, .18), (.15, .20), (.13, .06), (0, .04)], (0, 3.1, .54), (-85, 0, 0), OLIVED, 10)
    M.cyl(.36, .16, (-.30, -.20, .84), col=OLIVED, seg=11, bevel=.04)
    M.box((.68, .68, .06), (-.30, -.62, 1.14), (62, 0, 0), OLIVED, .02, 1)
    M.tube([(.6, -.6, .6), (.72, -.75, 2.0)], .015, BLK, 4)
    leaf(M, (.1, .5, .74), 20, .5, .14, 60, 60, 4, STEMD, STEM, .2)
    leaf(M, (.2, .4, .74), 130, .5, .14, 60, 60, 4, STEMD, STEM, .2)
    M.ball((.10, .10, .09), (.15, .45, .86), col=PINK, seg=7, rings=5)
    spin(M, k, (0, 0, -24), (0, -.10, 1.44))
    plk(M, (.03, .30, .30), (1.50, .2, .72), WHT)
    for s in (1, -1):
        M.collide((.75, 4.5, 1.15), (1.15 * s, 0, .6))
    M.collide((1.8, 4.2, 1.45), (0, 0, .75))
    M.collide((2.1, 2.3, .8), (0, -.1, 1.8))
    return ship(M, "props", 1.0)


def radar():
    M = Model("radar")
    B(M, (2.2, 2.2, .25), (0, 0, .12), ST[1], bevel=.04)
    B(M, (1.1, 1.1, 1.6), (0, 0, 1.0), OLIVE, bevel=.06)
    B(M, (.70, .05, .60), (0, .57, 1.1), BLK, bevel=.02)
    for i in range(6):
        M.ball(.035, (-.22 + (i % 3) * .22, .61, 1.0 + (i // 3) * .22), col=[RED, GRN, YEL][i % 3], seg=5, rings=4, glow=.9)
    M.cyl(.16, 1.0, (0, 0, 2.2), col=MTD, seg=9)
    k = len(M.pieces)
    M.lathe([(0, 0), (.6, .10), (1.15, .42), (1.40, .80), (1.44, .80), (1.18, .36), (.6, .02), (0, -.10)][::-1], col=MTL, seg=16)
    for i in range(3):
        a = math.radians(i * 120)
        M.tube([(math.cos(a) * 1.2, math.sin(a) * 1.2, .6), (0, 0, 1.25)], .03, MTD, 4)
    M.ball(.11, (0, 0, 1.28), col=RED, seg=7, rings=5, glow=.4)
    spin(M, k, (-52, 0, 24), (0, .1, 2.8))
    M.collide((2.2, 2.2, .25), (0, 0, .12))
    M.collide((1.1, 1.1, 2.6), (0, 0, 1.3))
    return ship(M, "props", .9)


def floodlight():
    M = Model("floodlight")
    for a in (90, 210, 330):
        r = math.radians(a)
        M.tube([(0, 0, 1.0), (math.cos(r) * .75, math.sin(r) * .75, 0)], .035, MTD, 5)
    M.tube([(0, 0, .8), (0, 0, 2.9)], .045, MTD, 6)
    B(M, (1.5, .08, .08), (0, 0, 2.9), MTD, bevel=.01)
    for x in (-.48, .48):
        B(M, (.62, .26, .48), (x, .10, 3.1), YEL, (-18, 0, 0), .04)
        B(M, (.52, .05, .38), (x, .235, 3.06), GLOWY, (-18, 0, 0), .02, region="accent", glow=1)
    M.collide((.3, .3, 3), (0, 0, 1.5))
    return ship(M, "props", .5, empties=dict(light=(0, .4, 3.0)))


# ----------------------------------------------------------------------- ruins & weird
def moai():
    """Big stone head on the hill."""
    M = Model("moai")
    s = rbx((0, -.05, 1.55), (.78, .66, 1.75), .32).u(rbx((0, .45, 1.25), (.62, .42, .95), .25), .2)
    s = s.u(rbx((0, .72, 2.42), (.74, .26, .15), .10), .12).u(rbx((0, .88, 1.85), (.19, .24, .55), .12), .10).u(rbx((0, .82, 1.40), (.30, .20, .13), .10), .08)
    s = s.u(rbx((0, .84, .92), (.44, .18, .09), .07), .06).u(rbx((0, .82, .72), (.40, .18, .08), .07), .06).u(rbx((0, .72, .38), (.52, .26, .22), .14), .14)
    for x in (1, -1):
        s = s.u(rbx((.84 * x, -.05, 1.75), (.12, .20, .62), .09), .06).sub(ell((.36 * x, .86, 2.08), (.24, .16, .14)), .06)
    s = s.disp(lambda p: .018 * np.sin(p[..., 0] * 9) * np.sin(p[..., 1] * 8 + 1) * np.sin(p[..., 2] * 7))
    M.clay(s, (-1.2, -1.0, -.4), (1.2, 1.4, 3.5), .10, GS, .16, paint=lambda v, n, c: np.where((n[:, 2:3] > .62 + .2 * np.sin(v[:, 0:1] * 5)), MOSS, c * (.86 + .14 * np.clip(v[:, 2:3] / 3, 0, 1))))
    M.collide((1.8, 1.8, 3.3), (0, .1, 1.6))
    return ship(M, "props", 1.0, strength=.9)


def pillar():
    M = Model("pillar")
    B(M, (1.1, 1.1, .30), (0, 0, .15), GS, bevel=.05)
    for i, (h, r) in enumerate(((.95, .42), (.90, .40), (.92, .39))):
        M.cyl(r, h, (.02 * i, .015 * (i % 2), .30 + .47 + i * .95), (0, 0, i * 20), jitter(np.random.RandomState(i), GS, .10), seg=11, bevel=.05)
    B(M, (1.05, 1.05, .28), (.03, 0, 3.32), GSD, (0, 2, 8), .05)
    leaf(M, (.2, .3, 3.45), 10, .7, .14, 30, 110, 5, STEMD, STEM, .2)
    leaf(M, (-.3, .3, 3.45), 330, .6, .14, 30, 110, 5, STEMD, STEM, .2)
    M.collide((.95, .95, 3.4), (0, 0, 1.7))
    return ship(M, "props", .7)


def pillar_broken():
    M = Model("pillar_broken")
    B(M, (1.1, 1.1, .30), (0, 0, .15), GS, bevel=.05)
    M.cyl(.42, .95, (0, 0, .77), col=GS, seg=11, bevel=.05)
    M.lathe([(.40, 0), (.39, .45), (.28, .62), (.10, .38), (0, .40)], (0, 0, 1.24), col=GS * .94, seg=11)
    M.cyl(.40, .95, (1.25, .4, .38), (90, 0, 35), GS * .95, seg=11, bevel=.05)
    M.cyl(.38, .60, (1.9, -.55, .36), (80, 0, -20), GSD, seg=11, bevel=.05)
    M.collide((.95, .95, 1.8), (0, 0, .9))
    M.collide((.8, 1.0, .75), (1.25, .4, .37), (0, 0, 35))
    return ship(M, "props", .7)


def ufo():
    """The reason for all of this, probably."""
    M = Model("ufo"); M.aomin = .4
    k = len(M.pieces)
    C1, C2 = hexc("#b9c3e0"), hexc("#8f9ac4")
    M.lathe([(0, -.70), (1.0, -.66), (2.2, -.30), (3.3, .10), (3.5, .26), (3.35, .42), (2.2, .72), (1.5, .92), (1.45, .98), (0, .98)], col=C1, seg=22, paint=lambda v, n, c: np.where(v[:, 2:3] < .15, C2, c))
    M.ball((1.42, 1.42, 1.20), (0, 0, .95), col=hexc("#8ff0d0"), seg=16, rings=9, top=.5, glow=.35)
    M.lathe([(1.42, -.08), (1.58, -.08), (1.58, .10), (1.42, .10)], (0, 0, .96), col=PURP, seg=18)
    for i in range(12):
        a = math.radians(i * 30)
        M.ball((.19, .19, .15), (math.cos(a) * 2.85, math.sin(a) * 2.85, .54), col=[hexc("#7dff6a"), YEL, PINK][i % 3], seg=8, rings=5, glow=1)
    for i in range(3):
        a = math.radians(i * 120 + 40)
        M.tube([(math.cos(a) * 1.6, math.sin(a) * 1.6, -.4), (math.cos(a) * 2.2, math.sin(a) * 2.2, -1.2)], .09, C2, 6)
        M.ball((.30, .30, .12), (math.cos(a) * 2.25, math.sin(a) * 2.25, -1.25), col=C2, seg=8, rings=5)
    # small green passenger, unimpressed
    M.ball((.30, .28, .34), (0, .1, 1.42), col=hexc("#7dff6a"), seg=10, rings=7)
    for x in (1, -1):
        M.ball((.10, .06, .14), (.12 * x, .34, 1.46), (0, 24 * x, 0), BLK, 7, 5)
    spin(M, k, (17, -11, 0), (0, 0, 1.05))
    rs = np.random.RandomState(5)
    for i in range(22):
        t = i / 22 * 2 * math.pi
        r = 3.9 + rs.rand() * .5
        M.ball((.7 + rs.rand() * .3, .55, .42), (math.cos(t) * r, math.sin(t) * r, -.05), (0, 0, math.degrees(t) + 90), jitter(rs, DIRT, .12), 7, 5)
    M.collide((4.8, 4.8, 1.3), (0, 0, 1.1), (17, -11, 0))
    M.collide((6.4, 2.6, .8), (0, 0, 1.2), (17, -11, 0))
    M.collide((2.6, 6.4, .8), (0, 0, 1.2), (17, -11, 0))
    return ship(M, "props", 1.4, floor=None, empties=dict(smoke=(1.6, -1.5, 2.0)))


def balloon():
    """Hot-air balloon that drifts over the island."""
    M = Model("balloon")
    seg = 16
    prof = [(.55, 0), (.70, .3), (1.9, 2.4), (2.9, 4.4), (3.1, 5.6), (2.8, 7.0), (1.9, 8.1), (.8, 8.65), (0, 8.75)]
    M.lathe(prof, (0, 0, 2.6), col=RED, seg=seg, paint=lambda v, n, c: np.array([[RED, CREAM, ORG, CREAM][int(((math.atan2(q[1], q[0]) / (2 * math.pi)) % 1) * 16 + .5) % 4] for q in v]))
    B(M, (1.3, 1.3, .95), (0, 0, .5), W2, bevel=.08, seg=2)
    B(M, (1.45, 1.45, .14), (0, 0, 1.0), WD, bevel=.05)
    for x in (-.6, .6):
        for y in (-.6, .6):
            M.tube([(x, y, 1.0), (x * .8, y * .8, 2.7)], .025, W3, 4)
            M.ball((.13, .13, .20), (x * 1.2, y * 1.2, .55), col=KHAKI, seg=7, rings=5)
    M.lathe([(0, 0), (.13, .05), (.10, .25), (0, .5)], (0, 0, 2.0), col=YEL, seg=6, glow=1)
    return ship(M, "props", 1.0, floor=None)


def bridge():
    """10 m arched footbridge, runs along Y."""
    M = Model("bridge")
    rs = np.random.RandomState(4)
    N = 20
    arch = lambda y: .55 * math.cos(y / 5.0 * math.pi / 2)
    for i in range(N):
        y = -4.75 + i * .5
        sl = math.degrees(math.atan2(arch(y + .1) - arch(y - .1), .2))
        B(M, (2.6, .46, .09), (0, y, arch(y)), jitter(rs, [W1, W2, W3][rs.randint(3)], .07), (sl, 0, (rs.rand() - .5) * 1.5), .012)
    for s in (1, -1):
        M.tube([(1.15 * s, y, arch(y) - .16) for y in np.linspace(-5, 5, 9)], .11, WD, 6)
        for y in np.linspace(-4.6, 4.6, 6):
            B(M, (.13, .13, 1.15), (1.22 * s, y, arch(y) + .50), WD, bevel=.02)
        M.tube([(1.22 * s, y, arch(y) + 1.02) for y in np.linspace(-4.7, 4.7, 9)], .055, W3, 6)
        M.tube([(1.22 * s, y, arch(y) + .60) for y in np.linspace(-4.7, 4.7, 9)], .035, W3, 5)
    for i in range(8):
        y = -4.4 + i * 1.257
        sl = math.degrees(math.atan2(arch(y + .3) - arch(y - .3), .6))
        M.collide((2.6, 1.32, .14), (0, y, arch(y)), (sl, 0, 0))
    for s in (1, -1):
        M.collide((.14, 9.6, 1.4), (1.25 * s, 0, .8))
    return ship(M, "props", .7, floor=None)


def swamp_sign():
    """Crooked danger board."""
    M = Model("swamp_sign")
    B(M, (.12, .12, 1.5), (0, 0, .7), WD, (0, 6, 0), .02)
    B(M, (1.1, .07, .62), (.08, .08, 1.36), YEL, (0, -5, 0), .02)
    k = len(M.pieces)
    _skull(M, .62, col=BLK * 1.6)
    M.xform(M.since(k), scale=(1, .25, 1))
    spin(M, k, (0, -5, 0), (.08, .12, 1.38))
    return ship(M, "props", .4)


# ---------------------------------------------------------------------- loot & pickups
def loot_crate():
    """Supply crate; the lid is a separate part so it can pop open."""
    M = Model("loot_crate")
    P1, P2 = hexc("#5a54c8"), hexc("#7d78ea")
    B(M, (1.15, .78, .58), (0, 0, .31), P1, bevel=.05, seg=2)
    for x in (-.46, .46):
        B(M, (.13, .84, .62), (x, 0, .31), YEL, bevel=.03)
    B(M, (.90, .05, .32), (0, .39, .31), P2, bevel=.02)
    for i, (w, z) in enumerate(((.26, .41), (.26, .21))):
        plk(M, (w, .04, .055), (0, .42, z), YEL, glow=.4)
    plk(M, (.05, .04, .27), (0, .42, .31), YEL, (0, -48, 0), glow=.4)
    plk(M, (1.02, .66, .04), (0, 0, .585), BLK)
    B(M, (1.20, .83, .20), (0, 0, .69), P2, bevel=.06, seg=2, tag="lid")
    for x in (-.46, .46):
        B(M, (.14, .88, .23), (x, 0, .69), YEL, bevel=.03, tag="lid")
    B(M, (.20, .08, .20), (0, .42, .62), YEL, bevel=.02, tag="lid", glow=.3)
    M.collide((1.2, .84, .8), (0, 0, .4))
    return ship(M, "props", .5, parts=dict(lid=(0, -.42, .60)))


def chest():
    """Pirate treasure chest."""
    M = Model("chest")
    B(M, (1.1, .72, .46), (0, 0, .24), W2, bevel=.03)
    for x in (-.50, 0, .50):
        B(M, (.10, .76, .50), (x, 0, .24), YEL, bevel=.02)
    for i in range(9):
        a = i * 2.4
        M.ball((.10, .10, .05), (math.cos(a) * .32 * (i / 9 + .3), math.sin(a) * .20 * (i / 9 + .3), .47 + .015 * (i % 3)), (i * 17 % 30, i * 23 % 30, 0), YEL, 7, 4, glow=.25)
    pr = [(-.36, 0), (.36, 0)] + [(math.cos(a) * .36, math.sin(a) * .28) for a in np.linspace(.25, math.pi - .25, 6)]
    M.prism(pr, 1.1, (0, 0, .48), col=W2, bevel=.02, seg=1, tag="lid")
    for x in (-.50, 0, .50):
        M.prism([(y * 1.06, z * 1.08) for y, z in pr], .10, (x, 0, .48), col=YEL, bevel=.012, seg=1, tag="lid")
    B(M, (.18, .08, .20), (0, .38, .48), YEL, bevel=.02, tag="lid", glow=.3)
    M.collide((1.1, .75, .75), (0, 0, .38))
    return ship(M, "props", .5, parts=dict(lid=(0, -.36, .48)))


def parachute():
    M = Model("parachute")
    seg = 12
    prof = [(2.2, 0), (2.05, .55), (1.55, 1.15), (.8, 1.50), (0, 1.62)]
    pt = lambda v, n, c: np.array([[ORG, WHT][int(((math.atan2(q[1], q[0]) / (2 * math.pi)) % 1) * 12 + .5) % 2] for q in v])
    M.lathe(prof, (0, 0, 3.2), col=ORG, seg=seg, paint=pt)
    p = M.lathe([(r * .98, z - .02) for r, z in prof], (0, 0, 3.2), col=ORG, seg=seg, paint=lambda v, n, c: pt(v, n, c) * .75)
    p['f'] = [f[::-1] for f in p['f']]
    p['n'] = -p['n']
    for i in range(8):
        a = math.radians(i * 45)
        M.tube([(math.cos(a) * 2.18, math.sin(a) * 2.18, 3.2), (math.cos(a) * .15, math.sin(a) * .15, .8)], .012, WHT, 3)
    return ship(M, "props", .6, floor=None)


def pk_ammo():
    M = Model("pk_ammo")
    B(M, (.44, .26, .28), (0, 0, 0), OLIVE, bevel=.035, seg=2)
    B(M, (.47, .29, .07), (0, 0, .15), OLIVED, bevel=.02)
    for i in range(3):
        x = -.11 + i * .11
        M.lathe([(0, 0), (.035, 0), (.035, .10), (.018, .16), (0, .17)], (x, .15, -.09), col=YEL, seg=7, glow=.2)
    return ship(M, "pickups", .3, floor=None)


def pk_health():
    """Chunky heart."""
    M = Model("pk_health")
    H = hexc("#ff4a63")
    s = sph((.13, 0, .10), .17).mirx().u(cap((.10, 0, .04), (0, 0, -.20), .15, .03).mirx(), .06)
    s = S(lambda p, f=s.f: f(p * np.array([1, 1.35, 1])))
    M.clay(s, (-.4, -.3, -.35), (.4, .3, .4), .035, H, .25)
    B(M, (.20, .045, .065), (0, .135, .05), WHT, bevel=.012, glow=.3)
    B(M, (.065, .045, .20), (0, .135, .05), WHT, bevel=.012, glow=.3)
    return ship(M, "pickups", .3, floor=None)


def pk_nuke():
    M = Model("pk_nuke")
    M.lathe([(0, -.34), (.10, -.30), (.17, -.12), (.18, .06), (.12, .26), (0, .34)][::1], (0, 0, 0), (0, 0, 0), OLIVE, 11)
    M.lathe([(.182, -.10), (.19, -.10), (.187, .02), (.18, .02)], col=YEL, seg=11, glow=.3)
    for a in range(4):
        k = len(M.pieces)
        plk(M, (.03, .16, .20), (0, .16, -.32), RED)
        spin(M, k, (0, 0, a * 90 + 45))
    for a in range(3):
        k = len(M.pieces)
        plk(M, (.05, .02, .06), (0, .19, -.04), BLK)
        spin(M, k, (0, 0, a * 24 - 24))
    M.xform(M.pieces, rot=(0, 22, 0))
    return ship(M, "pickups", .3, floor=None)


def pk_insta():
    M = Model("pk_insta")
    _skull(M, .95, .25)
    return ship(M, "pickups", .3, floor=None)


def pk_double():
    """2x"""
    M = Model("pk_double")
    C = YEL
    M.tube([(-.05, 0, .16), (-.11, 0, .27), (-.23, 0, .29), (-.33, 0, .20), (-.31, 0, .08), (-.05, 0, -.22), (-.38, 0, -.22)], .065, C, 8, glow=.35)
    M.tube([(.06, 0, .05), (.34, 0, -.23)], .06, ORG, 8, glow=.35)
    M.tube([(.34, 0, .05), (.06, 0, -.23)], .06, ORG, 8, glow=.35)
    return ship(M, "pickups", .3, floor=None)


def pk_max():
    """Max ammo: a bouquet of giant bullets."""
    M = Model("pk_max")
    for i, (x, y, h) in enumerate(((0, 0, .12), (.15, 0, 0), (-.15, 0, 0), (.07, .12, -.03), (-.07, .12, -.03), (.07, -.12, -.03), (-.07, -.12, -.03))):
        M.lathe([(0, -.28), (.075, -.28), (.08, -.24), (.075, .02), (.06, .06)], (x, y, h), col=YEL, seg=8, glow=.25)
        M.lathe([(.06, .06), (.055, .14), (.03, .22), (0, .25)], (x, y, h), col=hexc("#e07a4a"), seg=8, glow=.2)
    B(M, (.42, .36, .06), (0, 0, -.10), RED, bevel=.03)
    return ship(M, "pickups", .3, floor=None)


def pk_coin():
    M = Model("pk_coin")
    M.lathe([(0, -.045), (.22, -.045), (.26, -.03), (.26, .03), (.22, .045), (0, .045)], (0, 0, 0), (90, 0, 0), YEL, 16, glow=.25)
    for s in (1, -1):
        for z in (.10, -.10):
            plk(M, (.22, .03, .05), (0, .055 * s, z), ORG, glow=.2)
        plk(M, (.05, .03, .27), (0, .055 * s, 0), ORG, (0, -42 * s, 0), glow=.2)
    return ship(M, "pickups", .3, floor=None)


GRAVE = [grave_a, grave_b, grave_c, grave_open, coffin, mausoleum, iron_fence, iron_gate]
CAMP = [campfire, picnic_table, sleeping_bag, cooler, canoe]
BEACH = [parasol, lounger, surfboard, sandcastle, beach_ball, lifeguard, tiki, tiki_torch, rowboat, buoy, anchor]
HARBOUR = [dock, container, lobster_trap, rope_coil, crane]
ARMY = [sandbags, ammo_crate, tank, radar, floodlight]
WEIRD = [moai, pillar, pillar_broken, ufo, balloon, bridge, swamp_sign]
LOOT = [loot_crate, chest, parachute, pk_ammo, pk_health, pk_nuke, pk_insta, pk_double, pk_max, pk_coin]
ALL = GRAVE + CAMP + BEACH + HARBOUR + ARMY + WEIRD + LOOT
