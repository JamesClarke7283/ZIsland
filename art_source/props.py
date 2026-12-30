# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland props, part 1: street, garden, farm and house interior.  Front = +Y, Z up, metres."""
import numpy as np, math
from zkit import *
from buildings import ship, jitter, _planks, WD, WDD, W1, W2, W3, ST, WHT, YEL, BLK, MT, MTD, MTL, NAIL
from nature import leaf, crown, STEM, STEMD

RED, TEAL, BLUE, PURP, PINK, ORG, GRN, CREAM = [hexc(h) for h in ("#e5483f", "#38b6a6", "#4f8fdc", "#7a4fb5", "#ff6f9a", "#ff8a26", "#58b04a", "#fff0d0")]
IRON, IRONL, GLASS, GLOWY, DIRT = hexc("#3b3a52"), hexc("#565573"), hexc("#8fd8ee"), hexc("#ffe08a"), hexc("#8a5c3c")
RUB = hexc("#33303f")


def B(M, size, loc, col, rot=(0, 0, 0), bevel=.02, seg=1, **kw):
    return M.box(size, loc, rot, col, bevel, seg, **kw)


def plk(M, size, loc, col, rot=(0, 0, 0), **kw):
    """Cheap flat-shaded board (12 tris)."""
    return M.box(size, loc, rot, col, 0, flat=True, aomin=kw.pop("aomin", .6), **kw)


def spin(M, k, rot=(0, 0, 0), loc=(0, 0, 0), about=(0, 0, 0)):
    M.xform(M.since(k), rot=rot, about=about)
    M.xform(M.since(k), loc=loc)


# ------------------------------------------------------------------------------ street
def lamp_post():
    M = Model("lamp_post")
    M.lathe([(.24, 0), (.24, .10), (.16, .16), (.13, .42), (.075, .50), (.06, 2.2), (.05, 3.35), (0, 3.36)], col=IRON, seg=9)
    M.tube([(0, 0, 3.3), (0, .10, 3.75), (0, .42, 3.98), (0, .72, 3.88), (0, .78, 3.70)], .045, IRON, 6)
    M.lathe([(.05, .30), (.24, .06), (.26, .0), (.20, .0)], (0, .78, 3.42), col=IRON, seg=9)
    M.lathe([(0, -.20), (.12, -.16), (.16, .0), (.14, .06)], (0, .78, 3.42), col=GLOWY, seg=9, region="accent", glow=1.0)
    for i in range(2):
        M.ball(.05, (0, .04 - i * .0, 3.36 - i * 2.8), col=YEL, seg=6, rings=4)
    M.collide((.25, .25, 3.4), (0, 0, 1.7))
    return ship(M, "props", .8, empties=dict(light=(0, .78, 3.3)))


def bench():
    M = Model("bench")
    for i in range(3):
        B(M, (1.8, .13, .05), (0, -.10 + i * .16, .46), jitter(np.random.RandomState(i), W1), bevel=.012)
        B(M, (1.8, .05, .13), (0, -.27 - i * .035, .62 + i * .16), jitter(np.random.RandomState(i + 5), W1), (12, 0, 0), .012)
    for x in (-.78, .78):
        M.tube([(x, .28, 0), (x, .24, .40), (x, -.20, .42), (x, -.38, 1.02)], .032, IRON, 5)
        M.tube([(x, -.30, 0), (x, -.18, .42)], .032, IRON, 5)
        M.tube([(x, .24, .40), (x, .26, .66), (x, -.26, .70)], .026, IRON, 5)
    M.collide((1.8, .6, .5), (0, 0, .25))
    M.collide((1.8, .15, .6), (0, -.33, .75))
    return ship(M, "props", .6)


def mailbox():
    M = Model("mailbox")
    B(M, (.10, .10, 1.05), (0, 0, .52), WD, bevel=.015)
    B(M, (.10, .46, .08), (0, .02, .98), WD, bevel=.015)
    pr = [(-.13, 0), (.13, 0), (.13, .16)] + [(math.cos(a) * .13, .16 + math.sin(a) * .13) for a in np.linspace(.35, math.pi - .35, 5)] + [(-.13, .16)]
    k = len(M.pieces)
    M.prism(pr, .52, (0, 0, 0), (0, 0, 0), BLUE, .012, 1)
    spin(M, k, (0, 0, 90), (0, .02, 1.02))
    B(M, (.02, .16, .05), (.145, -.02, 1.27), RED, bevel=.005)
    B(M, (.02, .05, .20), (.145, .06, 1.20), RED, bevel=.005)
    B(M, (.09, .03, .03), (0, .29, 1.20), YEL, bevel=.005)
    return ship(M, "props", .4)


def trash_can():
    M = Model("trash_can")
    M.lathe([(0, .02), (.25, .02), (.27, .0), (.28, .04), (.28, .24), (.30, .26), (.30, .29), (.29, .31), (.31, .54), (.33, .56), (.33, .60), (.31, .62), (.32, .76), (.34, .78), (.29, .78)], col=MT, seg=11)
    k = len(M.pieces)
    M.lathe([(.36, 0), (.36, .04), (.22, .13), (0, .16)], col=MTL, seg=11)
    M.tube([(-.08, 0, .15), (-.06, 0, .22), (.06, 0, .22), (.08, 0, .15)], .02, MTD, 5)
    spin(M, k, (14, -8, 0), (.05, -.02, .80))
    for i in range(3):       # banana peel
        leaf(M, (.10, .24, .82), 20 + i * 70, .26, .09, 40, 150, 4, hexc("#ffe14d"), hexc("#f5c832"), .2, "petal")
    M.collide((.6, .6, .85), (0, 0, .42))
    return ship(M, "props", .5)


def trash_bags():
    M = Model("trash_bags")
    for x, y, r, c in ((0, 0, .34, "#3c3a55"), (.48, .10, .28, "#34324a"), (.18, .42, .25, "#454365")):
        M.lathe([(0, 0), (r * .8, .01), (r, r * .35), (r * .92, r * .9), (r * .45, r * 1.45), (r * .12, r * 1.62), (r * .22, r * 1.85), (0, r * 1.80)], (x, y, 0), col=hexc(c), seg=9)
    return ship(M, "props", .5)


def hydrant():
    M = Model("hydrant")
    M.lathe([(0, 0), (.20, 0), (.20, .07), (.14, .09), (.13, .50), (.17, .52), (.17, .57), (.13, .59), (.11, .68), (.05, .74), (.05, .80), (0, .80)], col=RED, seg=10)
    for a in (90, -90, 0):
        k = len(M.pieces)
        M.cyl(.075, .13, (0, .17, .40), (-90, 0, 0), hexc("#c93a35"), seg=8, bevel=.015)
        M.cyl(.05, .05, (0, .245, .40), (-90, 0, 0), YEL, seg=6, bevel=.01)
        spin(M, k, (0, 0, a))
    M.collide((.4, .4, .8), (0, 0, .4))
    return ship(M, "props", .4)


def signpost():
    M = Model("signpost")
    B(M, (.14, .14, 2.5), (0, 0, 1.25), WD, (0, 1.5, 0), .025)
    M.ball(.10, (.03, 0, 2.52), col=YEL, seg=7, rings=5)
    for z, a, c, s in ((2.18, 24, W3, 1), (1.82, -38, TEAL, -1), (1.46, 78, RED, 1)):
        k = len(M.pieces)
        M.prism([(-.12, -.13), (.60, -.13), (.78, 0), (.60, .13), (-.12, .13)], .055, (0, 0, 0), (0, 0, 0), c, .012, 1)
        plk(M, (.065, .42, .035), (0, .24, .035), WHT)
        plk(M, (.065, .28, .035), (0, .17, -.045), WHT)
        spin(M, k, (0, 0, a), (0, 0, z))
        spin(M, k, (0, 0, 0), (.09 * math.cos(math.radians(a)), .09 * math.sin(math.radians(a)), 0))
    M.collide((.2, .2, 2.4), (0, 0, 1.2))
    return ship(M, "props", .5)


def cone():
    M = Model("cone")
    B(M, (.42, .42, .05), (0, 0, .025), ORG * .9, bevel=.02)
    M.lathe([(.17, .05), (.145, .18), (.115, .33), (.09, .46), (.055, .62), (.03, .64), (0, .64)], col=ORG, seg=10)
    M.lathe([(.152, .20), (.158, .20), (.128, .35), (.120, .35)], col=WHT, seg=10)
    return ship(M, "props", .4)


def barrier():
    M = Model("barrier")
    for z in (.92, .56):
        for i in range(6):
            plk(M, (.34, .05, .24), (-.85 + i * .34, 0, z), RED if i % 2 else WHT)
    for x in (-.75, .75):
        for s in (1, -1):
            B(M, (.07, .06, 1.12), (x, s * .20, .52), MTD, (s * 20, 0, 0), .01)
        M.cyl(.08, .12, (x, 0, 1.12), (-90, 0, 0), ORG, seg=8, bevel=.02, region="accent", glow=.8)
    M.collide((2.0, .4, 1.1), (0, 0, .55))
    return ship(M, "props", .5)


def stop_sign():
    M = Model("stop_sign")
    M.tube([(0, 0, 0), (.05, 0, 1.2), (.02, .02, 2.2)], .04, MT, 6)
    k = len(M.pieces)
    M.cyl(.36, .05, (0, 0, 0), (-90, 22.5, 0), WHT, seg=8, bevel=.01)
    M.cyl(.32, .06, (0, .005, 0), (-90, 22.5, 0), RED, seg=8, bevel=.01)
    plk(M, (.36, .07, .08), (0, .005, 0), WHT)
    spin(M, k, (0, 9, 0), (.02, .05, 2.05))
    return ship(M, "props", .4)


def phone_box():
    M = Model("phone_box")
    B(M, (1.0, 1.0, .14), (0, 0, .07), ST[0], bevel=.03)
    for x in (-.42, .42):
        for y in (-.42, .42):
            B(M, (.13, .13, 2.25), (x, y, 1.25), RED, bevel=.025)
    B(M, (1.06, 1.06, .30), (0, 0, 2.42), RED, bevel=.05)
    M.ball((.50, .50, .16), (0, 0, 2.56), col=RED, seg=10, rings=6, top=.5)
    for a in (0, 90, 180, 270):
        k = len(M.pieces)
        plk(M, (.74, .03, 1.95), (0, .40, 1.22), GLASS, region="accent", glow=.45)
        for i in range(4):
            plk(M, (.74, .06, .05), (0, .41, .52 + i * .42), RED)
        plk(M, (.05, .06, 1.95), (0, .41, 1.22), RED)
        plk(M, (.66, .03, .14), (0, .545, 2.42), WHT)
        spin(M, k, (0, 0, a))
    M.collide((1.0, 1.0, 2.6), (0, 0, 1.3))
    return ship(M, "props", .6)


def fountain():
    """Town square centrepiece: two basins and a very proud duck."""
    M = Model("fountain")
    M.lathe([(2.75, 0), (2.75, .18), (2.50, .22), (2.45, .55), (2.65, .60), (2.65, .74), (2.25, .74), (2.20, .30), (0, .30)], col=ST[2], seg=20)
    M.lathe([(2.24, .58), (0, .58)], col=hexc("#5fd0ee"), seg=20, glow=.10, aomin=.8)
    M.lathe([(.55, .30), (.42, .55), (.30, .75), (.28, 1.25), (.55, 1.40), (1.15, 1.62), (1.22, 1.75), (1.08, 1.75), (.95, 1.66), (0, 1.62)], col=ST[0], seg=16)
    M.lathe([(1.06, 1.70), (0, 1.70)], col=hexc("#6fdcf5"), seg=16, glow=.12, aomin=.8)
    for i in range(6):
        a = math.radians(i * 60)
        c, s = math.cos(a), math.sin(a)
        M.tube([(c * 1.12, s * 1.12, 1.76), (c * 1.38, s * 1.38, 1.66), (c * 1.52, s * 1.52, 1.15), (c * 1.56, s * 1.56, .56)], [.06, .07, .06, .08], hexc("#a6ecfb"), 5, glow=.2, aomin=.85)
    k = len(M.pieces)
    _duck(M, .62)
    spin(M, k, loc=(0, 0, 1.70))
    M.collide((4.9, 4.9, .74), (0, 0, .37))
    M.collide((3.6, 5.4, .72), (0, 0, .36))
    M.collide((5.4, 3.6, .72), (0, 0, .36))
    M.collide((1.5, 1.5, 1.9), (0, 0, .95))
    return ship(M, "props", 1.2)


def _duck(M, s, col=YEL):
    k = len(M.pieces)
    body = ell((0, -.05, .52), (.62, .82, .50)).u(ell((0, -.78, .82), (.26, .34, .24), (-35, 0, 0)), .25).u(sph((0, .42, 1.25), .46), .22)
    M.clay(body, (-.9, -1.4, -.1), (.9, 1.1, 1.9), .10, col, .22, paint=lambda v, n, c: c * (1 - .12 * np.clip(-n[:, 2:3], 0, 1)))
    for x in (1, -1):
        M.ball((.13, .40, .24), (.58 * x, -.12, .62), (12, 0, -14 * x), np.asarray(col) * .92, 8, 6)
        M.ball((.09, .06, .12), (.21 * x, .80, 1.40), col=WHT, seg=8, rings=6)
        M.ball((.05, .04, .07), (.21 * x, .85, 1.41), col=BLK, seg=7, rings=5)
    M.ball((.22, .24, .06), (0, .93, 1.20), (-8, 0, 0), ORG, 9, 5)
    M.ball((.18, .20, .05), (0, .90, 1.11), (10, 0, 0), ORG * .85, 9, 5)
    M.xform(M.since(k), scale=s)


def duck():
    """Giant rubber duck for the lake."""
    M = Model("duck")
    _duck(M, 2.1)
    M.collide((2.4, 3.0, 2.2), (0, 0, 1.0))
    M.collide((1.6, 1.6, 1.8), (0, .9, 2.6))
    return ship(M, "props", 1.5, floor=None)


def bus_stop():
    M = Model("bus_stop")
    for x in (-1.45, 1.45):
        for y in (-.55, .55):
            B(M, (.09, .09, 2.3), (x, y, 1.15), MTD, bevel=.015)
    B(M, (3.3, 1.5, .12), (0, 0, 2.36), TEAL, (-4, 0, 0), .04)
    B(M, (3.3, .06, .30), (0, .74, 2.30), WHT, bevel=.015)
    plk(M, (2.8, .03, 1.5), (0, -.55, 1.35), GLASS, glow=.08)
    B(M, (2.4, .42, .07), (0, -.28, .48), W2, bevel=.015)
    for x in (-.9, .9):
        B(M, (.08, .34, .46), (x, -.28, .23), MTD, bevel=.01)
    B(M, (.05, .95, 1.4), (-1.45, 0, 1.3), PURP, bevel=.015)
    plk(M, (.07, .78, 1.2), (-1.45, 0, 1.3), PINK, glow=.25)
    M.collide((3.0, .12, 2.2), (0, -.55, 1.1))
    M.collide((.12, 1.1, 2.2), (-1.45, 0, 1.1))
    M.collide((3.3, 1.5, .14), (0, 0, 2.36))
    M.collide((2.4, .42, .5), (0, -.28, .25))
    return ship(M, "props", .9)


def _wheel(M, x, y, r=.36, w=.26, hub=MTL):
    s = 1 if x > 0 else -1
    M.lathe([(0, -w / 2), (r * .62, -w / 2), (r * .92, -w / 2), (r, -w / 2 + .05), (r, w / 2 - .05), (r * .92, w / 2), (r * .62, w / 2), (r * .58, w / 2 - .04), (r * .30, w / 2 - .03), (r * .22, w / 2 + .01), (0, w / 2 + .02)], (x, y, r), (0, 90 * s, 0), RUB, 12,
            paint=lambda v, n, c: np.where(np.hypot(v[:, 1:2] - y, v[:, 2:3] - r) < r * .60, hub, c))


def car():
    """Small round family car; body takes the shirt tint."""
    M = Model("car")
    W = np.array([1, 1, 1.0])
    M.prism([(-2.0, .42), (-1.95, .30), (1.95, .30), (2.02, .42), (2.02, .72), (1.80, .92), (.95, 1.02), (-1.0, 1.06), (-1.85, .98), (-2.02, .74)], 1.72, col=W, bevel=.13, seg=2, region="shirt")
    M.box((1.48, 2.15, .66), (0, -.22, 1.30), col=W, bevel=.14, seg=2, taper=(.84, .72), region="shirt")
    k = len(M.pieces)
    M.box((1.30, .10, .44), (0, .72, 1.30), (34, 0, 0), GLASS, .03, 1, taper=(.88, 1))
    M.box((1.28, .10, .42), (0, -1.16, 1.31), (-34, 0, 0), GLASS * .8, .03, 1, taper=(.88, 1))
    for s in (1, -1):
        for y, l in ((.22, .74), (-.62, .70)):
            M.box((.06, l, .40), (.705 * s, y, 1.31), (0, -10 * s, 0), GLASS * .9, .02, 1, taper=(1, .84))
        for y in (1.22, -1.22):
            M.lathe([(.50, -.02), (.50, .05), (.40, .06), (.38, -.02)], (.86 * s, y, .38), (0, 90 * s, 0), W * .86, 12, region="shirt")
            _wheel(M, .80 * s, y)
        M.ball((.17, .08, .17), (.58 * s, 1.97, .66), col=GLOWY, seg=9, rings=6, region="accent", glow=.8)
        B(M, (.26, .07, .14), (.62 * s, -2.0, .74), RED, bevel=.02, glow=.25)
        B(M, (.05, .16, .04), (.88 * s, .05, .98), MTD, bevel=.01)
        M.ball((.11, .06, .08), (.94 * s, .70, 1.10), col=W, seg=7, rings=5, region="shirt")
    for y, z in ((2.04, .40), (-2.04, .42)):
        B(M, (1.70, .14, .16), (0, y, z), MTL, bevel=.05, seg=2)
    for i in range(5):
        plk(M, (.10, .05, .13), (-.24 + i * .12, 2.03, .63), BLK)
    M.collide((1.7, 4.0, .95), (0, 0, .60))
    M.collide((1.35, 1.9, .65), (0, -.22, 1.32))
    return ship(M, "props", .9)


def pickup():
    M = Model("pickup")
    W = np.array([1, 1, 1.0])
    M.prism([(-2.3, .50), (2.2, .50), (2.3, .62), (2.3, 1.02), (2.1, 1.14), (.85, 1.18), (.80, .98), (-2.3, .98)], 1.86, col=W, bevel=.09, seg=2, region="shirt")
    M.box((1.70, 1.45, .80), (0, .10, 1.55), col=W, bevel=.13, seg=2, taper=(.86, .74), region="shirt")
    M.box((1.50, .10, .52), (0, .76, 1.56), (27, 0, 0), GLASS, .03, 1, taper=(.88, 1))
    M.box((1.40, .10, .42), (0, -.58, 1.58), (-20, 0, 0), GLASS * .8, .03, 1, taper=(.88, 1))
    for s in (1, -1):
        M.box((.06, .96, .46), (.80 * s, .10, 1.58), (0, -9 * s, 0), GLASS * .9, .02, 1, taper=(1, .80))
        B(M, (.12, 1.70, .42), (.87 * s, -1.45, 1.16), W, bevel=.04, region="shirt")
        for y in (1.42, -1.42):
            M.lathe([(.58, -.02), (.58, .07), (.47, .08), (.44, -.02)], (.93 * s, y, .46), (0, 90 * s, 0), W * .84, 12, region="shirt")
            _wheel(M, .86 * s, y, .44, .30)
        M.ball((.16, .08, .16), (.68 * s, 2.28, .86), col=GLOWY, seg=9, rings=6, region="accent", glow=.8)
        B(M, (.20, .07, .20), (.80 * s, -2.32, .95), RED, bevel=.02, glow=.25)
    B(M, (1.80, .12, .42), (0, -2.26, 1.16), W, bevel=.04, region="shirt")
    plk(M, (1.62, 1.66, .06), (0, -1.40, 1.0), WD)
    B(M, (1.86, .16, .20), (0, 2.36, .56), MTL, bevel=.05)
    B(M, (.86, .06, .26), (0, 2.31, .86), BLK, bevel=.02)
    B(M, (.60, .50, .46), (.40, -1.80, 1.26), W2, (0, 0, 12), .03)
    M.lathe([(0, 0), (.23, 0), (.25, .10), (.25, .45), (.23, .55), (0, .55)], (-.42, -1.15, 1.03), col=TEAL, seg=9)
    M.collide((1.86, 4.6, .75), (0, 0, .75))
    M.collide((1.5, 1.3, .8), (0, .1, 1.55))
    M.collide((1.0, 1.4, .5), (0, -1.4, 1.30))
    return ship(M, "props", 1.0)


def ice_van():
    """Ice-cream van with a giant melted cone on the roof."""
    M = Model("ice_van")
    B(M, (2.0, 4.4, 1.75), (0, -.2, 1.42), CREAM, bevel=.16, seg=2)
    M.prism([(1.9, .55), (2.75, .55), (2.75, 1.05), (2.35, 1.35), (1.95, 2.05), (1.9, 2.05)], 1.9, col=PINK, bevel=.08, seg=2)
    B(M, (2.08, 4.7, .34), (0, -.05, .66), PINK, bevel=.08, seg=2)
    M.box((1.6, .08, .74), (0, 2.18, 1.72), (30, 0, 0), GLASS, .03, 1)
    B(M, (.10, 1.9, .95), (1.0, -.45, 1.62), GLASS, bevel=.03, glow=.15)
    k = len(M.pieces)
    for i in range(6):
        plk(M, (.78, .34, .06), (1.36, -1.30 + i * .34, 2.20), PINK if i % 2 else WHT, (0, 22, 0))
    B(M, (.40, 1.9, .06), (1.2, -.45, 1.12), MTL, bevel=.015)
    for s in (1, -1):
        for y in (1.55, -1.55):
            _wheel(M, .92 * s, y, .42, .26, PINK)
        M.ball((.14, .07, .14), (.70 * s, 2.76, .84), col=GLOWY, seg=9, rings=6, region="accent", glow=.8)
        for i, y in enumerate((-1.9, -1.1, -.3, .5, 1.3)):
            M.ball((.03, .13, .13), (-1.0 * 1.0, y, 1.55 + .2 * (i % 2)), col=[PINK, TEAL, YEL][i % 3], seg=8, rings=5)
    B(M, (1.96, .12, .18), (0, 2.80, .50), MTL, bevel=.05)
    M.lathe([(0, 0), (.10, .02), (.40, .95), (.42, 1.02), (0, 1.02)], (0, -.5, 2.28), col=hexc("#e0a050"), seg=10)
    M.ball((.50, .50, .42), (0, -.5, 3.44), col=PINK, seg=11, rings=7)
    M.ball((.40, .40, .36), (.04, -.5, 3.88), col=CREAM, seg=11, rings=7)
    M.ball(.12, (.06, -.5, 4.28), col=RED, seg=8, rings=5)
    for a in (30, 140, 250):
        r = math.radians(a)
        M.ball((.10, .10, .26), (math.cos(r) * .42, -.5 + math.sin(r) * .42, 3.22), col=PINK, seg=7, rings=5)
    M.collide((2.05, 5.2, 2.0), (0, .1, 1.3))
    M.collide((.9, .9, 2.0), (0, -.5, 3.3))
    return ship(M, "props", 1.1)


def bus():
    """School bus wreck: big cover piece on the main road."""
    M = Model("bus")
    Y = hexc("#ffb81f")
    B(M, (2.4, 7.2, 2.0), (0, -.5, 1.75), Y, bevel=.20, seg=2)
    M.prism([(3.0, .72), (4.5, .72), (4.55, 1.30), (4.35, 1.62), (3.0, 1.70)], 2.1, col=Y, bevel=.12, seg=2)
    B(M, (2.48, 7.3, .16), (0, -.5, 1.12), BLK, bevel=.03)
    B(M, (2.48, 7.3, .10), (0, -.5, 1.42), BLK, bevel=.02)
    M.box((2.0, .08, .80), (0, 3.10, 2.12), (8, 0, 0), GLASS, .03, 1)
    for s in (1, -1):
        for i in range(6):
            broken = (i * 7 + s) % 5 == 0
            B(M, (.08, .82, .62), (1.19 * s, -3.55 + i * 1.05, 2.14), BLK if broken else GLASS, bevel=.03)
        for y in (3.45, -2.35):
            _wheel(M, 1.05 * s, y, .52, .34, MTD)
        M.ball((.17, .08, .17), (.78 * s, 4.52, 1.12), col=GLOWY, seg=9, rings=6, region="accent", glow=.8)
        M.ball((.14, .08, .14), (.85 * s, 3.05, 2.78), col=RED, seg=8, rings=5, glow=.3)
    B(M, (1.5, .10, .26), (0, 3.10, 2.72), WHT, bevel=.02)
    B(M, (2.4, .18, .26), (0, 4.62, .70), BLK, bevel=.05)
    B(M, (.95, .06, .42), (0, 4.55, 1.10), BLK, bevel=.02)
    M.tube([(1.2, 2.6, 1.9), (1.62, 2.7, 1.9)], .03, MTD, 5)
    M.cyl(.27, .05, (1.80, 2.72, 1.9), (-90, 22.5, 0), RED, seg=8, bevel=.01)
    M.collide((2.4, 7.2, 2.2), (0, -.5, 1.65))
    M.collide((2.2, 1.6, 1.2), (0, 3.8, 1.05))
    return ship(M, "props", 1.4)


def billboard():
    M = Model("billboard")
    for x in (-2.0, 2.0):
        B(M, (.26, .26, 4.6), (x, -.12, 2.3), WD, bevel=.04)
        B(M, (.16, .16, 3.0), (x, -.95, 1.25), WDD, (-32, 0, 0), .03)
    B(M, (6.2, .20, 3.0), (0, .08, 4.1), hexc("#59c3ea"), bevel=.03)
    for z in (2.62, 5.58):
        B(M, (6.5, .30, .20), (0, .10, z), WHT, bevel=.04)
    for x in (-3.15, 3.15):
        B(M, (.20, .30, 3.1), (x, .10, 4.1), WHT, bevel=.04)
    # painted island scene
    plk(M, (6.1, .04, .85), (0, .20, 3.12), hexc("#2f9fd6"))
    M.ball((1.9, .05, .75), (1.35, .21, 3.25), col=hexc("#ffe09a"), seg=14, rings=8, top=.5)
    M.ball((.55, .05, .55), (-2.1, .19, 4.85), col=YEL, seg=12, rings=6)
    M.tube([(1.5, .24, 3.9), (1.62, .24, 4.4), (1.85, .24, 4.8)], .07, hexc("#a87848"), 5)
    for i in range(5):
        a = math.radians(20 + i * 70)
        M.ball((.40, .04, .11), (1.85 + math.cos(a) * .30, .25, 4.80 + math.sin(a) * .22), (0, -math.degrees(a), 0), GRN, 8, 5)
    for x in (-2.2, 0, 2.2):
        M.tube([(x, .1, 5.65), (x, .7, 5.95), (x, .95, 5.80)], .035, IRON, 5)
        M.lathe([(.05, .14), (.16, 0), (0, .02)], (x, .97, 5.70), (24, 0, 0), IRON, 8)
        M.ball(.08, (x, .98, 5.68), col=GLOWY, seg=6, rings=4, region="accent", glow=1)
    M.collide((6.3, .3, 3.1), (0, .1, 4.1))
    for x in (-2.0, 2.0):
        M.collide((.3, .3, 2.7), (x, -.12, 1.3))
    return ship(M, "props", 1.3, empties=dict(sign=(-.6, .24, 4.1)))


def power_pole():
    M = Model("power_pole")
    M.tube([(0, 0, -.3), (.04, 0, 3.5), (0, 0, 7.2)], [.17, .14, .11], WD, 7)
    for z, w in ((6.7, 2.2), (6.1, 1.6)):
        B(M, (w, .13, .14), (0, .12, z), WDD, (0, 1.5, 0), .02)
        for x in (-w / 2 + .12, w / 2 - .12, .32, -.32):
            M.cyl(.045, .16, (x, .12, z + .15), col=hexc("#8fe0d8"), seg=6, bevel=.015)
    M.cyl(.22, .62, (.02, -.28, 5.4), col=MT, seg=9, bevel=.05)
    for i in range(5):
        M.tube([(.12 * (1 if i % 2 else -1), 0, 1.6 + i * .5), (.30 * (1 if i % 2 else -1), 0, 1.62 + i * .5)], .02, MTD, 4)
    M.collide((.3, .3, 5), (0, 0, 2.5))
    return ship(M, "props", .8)


def dumpster():
    M = Model("dumpster")
    C = hexc("#3f9a6a")
    M.prism([(-.62, .16), (.56, .16), (.70, 1.02), (-.62, 1.22)], 1.9, col=C, bevel=.03, seg=1)
    for i in range(5):
        B(M, (.07, .10, .82), (-.80 + i * .40, .66, .60), C * .85, (-9, 0, 0), .01)
    M.box((.95, 1.36, .07), (-.48, .03, 1.18), (-8, 0, 0), BLK, .02, 1)
    M.box((.95, 1.36, .07), (.48, -.30, 1.62), (48, 0, 0), BLK, .02, 1)
    M.ball((.34, .30, .26), (.42, .10, 1.14), col=hexc("#454365"), seg=9, rings=6)
    for x in (-.75, .75):
        for y in (-.45, .45):
            M.cyl(.08, .07, (x, y, .08), (0, 90, 0), RUB, seg=7, bevel=.01)
    M.collide((1.9, 1.3, 1.2), (0, 0, .6))
    return ship(M, "props", .8)


def tires():
    M = Model("tires")
    for i, (x, y, z, rx) in enumerate(((0, 0, .11, 0), (.05, .03, .33, 4), (-.02, .04, .55, -3), (.62, .1, .12, 0), (.52, -.2, .46, 62))):
        M.lathe([(.18, -.09), (.30, -.10), (.35, -.05), (.35, .05), (.30, .10), (.18, .09)], (x, y, z), (rx, 0, i * 40), RUB, 11)
    M.collide((.7, .7, .7), (0, 0, .33))
    return ship(M, "props", .5)


def barrel():
    M = Model("barrel")
    M.lathe([(0, .02), (.24, .02), (.26, 0), (.34, .22), (.36, .45), (.34, .68), (.26, .90), (.24, .90), (.23, .87), (0, .87)], col=W2, seg=12, paint=lambda v, n, c: c * (1 - .12 * (np.sin(np.arctan2(v[:, 1:2], v[:, 0:1]) * 6) > .2)))
    for z, r in ((.12, .315), (.32, .358), (.58, .358), (.78, .315)):
        M.lathe([(r, z - .03), (r + .015, z - .03), (r + .015, z + .03), (r, z + .03)], col=MTD, seg=12)
    M.collide((.68, .68, .9), (0, 0, .45))
    return ship(M, "props", .5)


def _drum(name, col, band, red=False):
    M = Model(name)
    M.lathe([(0, .02), (.28, .02), (.30, 0), (.31, .03), (.30, .06), (.30, .30), (.315, .33), (.30, .36), (.30, .62), (.315, .65), (.30, .68), (.30, .93), (.31, .96), (.30, .98), (.28, .96), (0, .955)], col=col, seg=13)
    M.lathe([(.303, .40), (.306, .40), (.306, .58), (.303, .58)], col=band, seg=13)
    M.cyl(.05, .04, (.14, .08, .97), col=MTD, seg=7, bevel=.01)
    if red:
        M.lathe([(0, 0), (.11, .08), (.075, .20), (0, .34)], (0, .30, .36), col=YEL, seg=7, squash=(1, .16), glow=.3)
        M.lathe([(0, 0), (.055, .05), (.035, .12), (0, .20)], (0, .325, .38), col=RED, seg=6, squash=(1, .16), glow=.3)
    M.collide((.62, .62, .98), (0, 0, .49))
    return ship(M, "props", .5)


def drum():
    return _drum("drum", BLUE, WHT)


def drum_red():
    """Shoot it."""
    return _drum("drum_red", RED, YEL, True)


def crate():
    M = Model("crate")
    rs = np.random.RandomState(4)
    B(M, (.94, .94, .94), (0, 0, .50), WD, bevel=0, flat=True, aomin=.5)
    for a, ax in ((0, 'z'), (90, 'z'), (180, 'z'), (270, 'z'), (90, 'x')):
        k = len(M.pieces)
        for i in range(4):
            plk(M, (.21, .04, .86), (-.33 + i * .22, .47, 0), jitter(rs, [W1, W2, W3][rs.randint(3)], .08), aomin=.7)
        for z in (-.44, .44):
            B(M, (1.0, .07, .13), (0, .49, z), W2, bevel=.015)
        for x in (-.44, .44):
            B(M, (.13, .07, .78), (x, .49, 0), W2, bevel=.015)
        plk(M, (.12, .055, 1.08), (0, .485, 0), W3, (0, 45, 0), aomin=.75)
        spin(M, k, (90, 0, 0) if ax == 'x' else (0, 0, a))
        spin(M, k, loc=(0, 0, .50))
    M.collide((1.0, 1.0, 1.0), (0, 0, .5))
    return ship(M, "props", .5)


def crate_small():
    M = Model("crate_small")
    rs = np.random.RandomState(9)
    B(M, (.60, .44, .06), (0, 0, .03), W2, bevel=.01)
    for y in (-.20, .20):
        for i in range(2):
            B(M, (.62, .03, .12), (0, y, .12 + i * .15), jitter(rs, W1), bevel=.008)
    for x in (-.30, .30):
        for i in range(2):
            B(M, (.03, .42, .12), (x, 0, .12 + i * .15), jitter(rs, W1), bevel=.008)
    for i in range(7):
        M.ball(.085, (-.20 + (i % 4) * .13 + .03 * (i // 4), -.08 + (i // 4) * .16, .27), col=[RED, ORG, GRN][i % 3], seg=7, rings=5)
    return ship(M, "props", .4)


def pallet():
    M = Model("pallet")
    rs = np.random.RandomState(3)
    for y in (-.45, 0, .45):
        B(M, (1.2, .10, .09), (0, y, .05), WD, bevel=.01)
    for i in range(6):
        B(M, (.16, 1.05, .035), (-.50 + i * .20, 0, .115), jitter(rs, W1, .10), (0, 0, (rs.rand() - .5) * 3), .006)
    M.collide((1.2, 1.05, .14), (0, 0, .07))
    return ship(M, "props", .4)


# ------------------------------------------------------------------------------ garden
def picket_fence():
    M = Model("picket_fence")
    for z in (.28, .68):
        plk(M, (2.0, .04, .08), (0, -.03, z), WHT, aomin=.75)
    rs = np.random.RandomState(2)
    for i in range(8):
        x = -.875 + i * .25
        h = .90 + rs.rand() * .05
        M.slab([(-.065, 0), (.065, 0), (.065, h - .10), (0, h), (-.065, h - .10)], -.018, .018, (x, .0, .04), (90, (rs.rand() - .5) * 4, 0), WHT, 0, flat=True, aomin=.7)
    for x in (-1.0,):
        B(M, (.11, .11, 1.05), (x, 0, .50), WHT, bevel=.02)
        M.ball(.075, (x, 0, 1.06), col=WHT, seg=6, rings=4)
    M.collide((2.0, .12, 1.0), (0, 0, .5))
    return ship(M, "props", .4)


def gnome():
    M = Model("gnome")
    M.lathe([(0, 0), (.13, .0), (.15, .05), (.13, .26), (.09, .34), (0, .35)], col=BLUE, seg=9)
    for x in (-.06, .06):
        M.ball((.06, .09, .05), (x, .06, .03), col=WD, seg=7, rings=4)
    M.ball(.095, (0, .01, .40), col=hexc("#ffc9a0"), seg=9, rings=6)
    M.ball((.09, .06, .13), (0, .06, .32), col=WHT, seg=8, rings=6)
    M.ball(.028, (0, .105, .41), col=PINK, seg=6, rings=4)
    M.lathe([(.12, 0), (.11, .04), (.06, .20), (.015, .34), (0, .35)], (0, 0, .43), (6, 0, 0), RED, 9)
    B(M, (.17, .03, .03), (0, 0, .14), YEL, bevel=.005)
    return ship(M, "props", .3)


def flamingo():
    M = Model("flamingo")
    M.tube([(0, 0, 0), (0, 0, .62)], .014, IRON, 4)
    M.ball((.12, .22, .13), (0, -.02, .70), (14, 0, 0), PINK, 9, 6)
    M.tube([(0, .14, .74), (0, .26, .90), (0, .20, 1.06), (0, .22, 1.14)], [.05, .035, .032, .045], PINK, 6)
    M.ball((.055, .075, .055), (0, .25, 1.15), col=PINK, seg=7, rings=5)
    M.tube([(0, .30, 1.14), (0, .37, 1.09), (0, .37, 1.05)], [.028, .022, .008], BLK, 5)
    leaf(M, (0, -.18, .74), 180, .18, .12, 10, 20, 3, PINK * .85, PINK, .2)
    return ship(M, "props", .3)


def grill():
    M = Model("grill")
    for a in (0, 120, 240):
        r = math.radians(a)
        M.tube([(.14 * math.cos(r), .14 * math.sin(r), .60), (.32 * math.cos(r), .32 * math.sin(r), 0)], .02, MTD, 5)
    M.ball((.34, .34, .26), (0, 0, .78), (180, 0, 0), RED, 11, 6, top=.5)
    M.lathe([(.33, .775), (0, .775)], col=IRONL, seg=11)
    k = len(M.pieces)
    M.ball((.35, .35, .25), (0, 0, 0), col=RED, seg=11, rings=6, top=.5)
    M.tube([(-.07, 0, .24), (-.06, 0, .31), (.06, 0, .31), (.07, 0, .24)], .018, WD, 5)
    spin(M, k, (58, 0, 0), (0, -.36, .98))
    for x, y in ((-.12, .05), (.10, -.06), (.05, .14)):
        M.ball((.075, .075, .025), (x, y, .80), col=hexc("#8a4a2c"), seg=8, rings=4)
    M.collide((.6, .6, .85), (0, 0, .42))
    return ship(M, "props", .4)


def dog_house():
    M = Model("dog_house")
    _planks(M, np.random.RandomState(1), -.5, .5, 0, .72, 5, 1.1, (RED, RED * .92, RED * 1.05))
    M.prism([(-.55, 0), (.55, 0), (0, .46)], .99, (0, 0, .72), (0, 0, 90), RED, .01, 1)
    for s in (1, -1):
        B(M, (.76, 1.35, .06), (.33 * s, 0, .98), WHT if s > 0 else WHT, (0, 40 * s, 0), .015)
    M.slab([(-.22, 0), (.22, 0), (.22, .36), (.12, .50), (-.12, .50), (-.22, .36)], 0, .05, (0, .53, .03), (90, 0, 180), BLK, .005, 1)
    plk(M, (.5, .04, .14), (0, .60, .66), W3)
    M.lathe([(0, .02), (.13, .02), (.17, .09), (.15, .09), (.12, .04), (0, .04)], (.75, .6, 0), col=BLUE, seg=9)
    M.collide((1.1, 1.2, 1.1), (0, 0, .55))
    return ship(M, "props", .6)


def bird_bath():
    M = Model("bird_bath")
    M.lathe([(0, 0), (.28, 0), (.26, .08), (.13, .16), (.10, .62), (.16, .74), (.42, .82), (.46, .92), (.40, .92), (.34, .86), (0, .86)], col=ST[2], seg=12)
    M.lathe([(.385, .895), (0, .895)], col=hexc("#6fdcf5"), seg=12, aomin=.85)
    k = len(M.pieces)
    M.ball((.07, .11, .075), (0, 0, .07), (18, 0, 0), BLUE, 7, 5)
    M.ball(.055, (0, .09, .16), col=BLUE, seg=7, rings=5)
    M.cyl(.014, .06, (0, .16, .16), (-90, 0, 0), ORG, r2=.002, seg=5, bevel=0)
    spin(M, k, (0, 0, 50), (.30, .20, .92))
    M.collide((.6, .6, .9), (0, 0, .45))
    return ship(M, "props", .5)


def clothesline():
    M = Model("clothesline")
    for x in (-1.9, 1.9):
        B(M, (.10, .10, 2.0), (x, 0, 1.0), WD, bevel=.02)
        B(M, (.08, .80, .08), (x, 0, 1.92), WD, bevel=.015)
    M.tube([(-1.9, 0, 1.92), (-.6, 0, 1.80), (.6, 0, 1.80), (1.9, 0, 1.92)], .012, WHT, 4)

    def cloth(x, w, h, c, z=1.80, arms=False):
        for i in range(4):
            y0 = .05 * math.sin(i * 1.7)
            plk(M, (w / 4 + .005, .025, h), (x - w / 2 + (i + .5) * w / 4, y0, z - h / 2), np.asarray(c) * (1 if i % 2 else .94), (2 * (i % 2), 0, 0), aomin=.8)
        if arms:
            for s in (1, -1):
                plk(M, (.22, .03, .15), (x + s * (w / 2 + .08), 0, z - .10), c, (0, 24 * s, 0), aomin=.8)
    cloth(-1.15, .50, .62, RED, arms=True)
    cloth(-.10, .85, .95, WHT)
    cloth(1.05, .42, .72, BLUE)
    M.collide((.12, .12, 2), (-1.9, 0, 1))
    M.collide((.12, .12, 2), (1.9, 0, 1))
    return ship(M, "props", .5)


def garden_bed():
    M = Model("garden_bed")
    for y in (-.6, .6):
        B(M, (2.4, .10, .26), (0, y, .13), W2, bevel=.02)
    for x in (-1.2, 1.2):
        B(M, (.10, 1.3, .26), (x, 0, .13), W2, bevel=.02)
    B(M, (2.32, 1.14, .20), (0, 0, .11), DIRT, bevel=.05)
    for r in range(2):
        for i in range(5):
            x, y = -.9 + i * .45, -.28 + r * .56
            if r == 0:
                for q in range(5):
                    leaf(M, (x, y, .20), q * 72 + i * 20, .26, .10, 66, 50, 3, STEMD, STEM, .3)
                M.ball((.05, .05, .06), (x, y, .23), col=ORG, seg=6, rings=4)
            else:
                M.tube([(x, y, .2), (x, y, .72)], .012, W3, 4)
                for q in range(3):
                    leaf(M, (x, y, .32 + q * .13), q * 130 + i * 40, .20, .14, 20, 50, 3, STEMD, STEM, .3)
                for q in range(2):
                    M.ball(.055, (x + (.08 if q else -.08), y + .05, .42 + q * .15), col=RED, seg=6, rings=4)
    M.collide((2.5, 1.3, .28), (0, 0, .14))
    return ship(M, "props", .5)


def swing_set():
    M = Model("swing_set")
    for x in (-1.6, 1.6):
        for s in (1, -1):
            M.tube([(x, 0, 2.3), (x * 1.08, s * .85, 0)], .06, RED, 6)
    M.tube([(-1.8, 0, 2.3), (1.8, 0, 2.3)], .065, YEL, 7)
    for x, a in ((-.7, 10), (.7, -34)):
        k = len(M.pieces)
        for d in (-.24, .24):
            M.tube([(x + d, 0, 0), (x + d, 0, -1.72)], .012, MTD, 3)
        B(M, (.56, .22, .05), (x, 0, -1.74), BLUE, bevel=.015)
        spin(M, k, (a, 0, 0), (0, 0, 2.3))
    for x in (-1.65, 1.65):
        M.collide((.2, 1.7, 1.0), (x, 0, .5))
    return ship(M, "props", .7)


def slide():
    M = Model("slide")
    for s in (1, -1):
        M.tube([(.34 * s, -1.35, 0), (.32 * s, -.85, 1.6), (.32 * s, -.80, 2.15)], .045, BLUE, 6)
        M.tube([(.34 * s, -.40, 0), (.32 * s, -.45, 1.55)], .045, BLUE, 6)
        M.tube([(.36 * s, -.45, 1.78), (.36 * s, .2, 1.52), (.36 * s, 1.0, .74), (.36 * s, 1.55, .42), (.36 * s, 1.95, .38)], .05, RED, 6)
    for i in range(5):
        plk(M, (.62, .10, .05), (0, -1.27 + i * .095, .28 + i * .29), YEL)
    P = [(-.85, 1.58), (-.45, 1.60), (.2, 1.38), (1.0, .60), (1.55, .28), (1.95, .24)]
    for (y0, z0), (y1, z1) in zip(P[:-1], P[1:]):
        L = math.hypot(y1 - y0, z1 - z0)
        plk(M, (.68, L + .02, .05), (0, (y0 + y1) / 2, (z0 + z1) / 2), YEL, (math.degrees(math.atan2(z1 - z0, y1 - y0)), 0, 0))
    M.collide((.8, 1.2, 1.6), (0, -.8, .8))
    M.collide((.8, 2.2, .12), (0, .75, .85), (-34, 0, 0))
    return ship(M, "props", .8)


# -------------------------------------------------------------------------------- farm
def rail_fence():
    M = Model("rail_fence")
    rs = np.random.RandomState(4)
    B(M, (.17, .17, 1.25), (-1.5, 0, .60), WD, (0, 2, 0), .03)
    for z in (.42, .88):
        B(M, (3.05, .08, .16), (0, .09, z), jitter(rs, W2, .08), (0, (rs.rand() - .5) * 4, 0), .025)
    M.collide((3.0, .16, 1.1), (0, 0, .55))
    return ship(M, "props", .5)


def hay_bale():
    M = Model("hay_bale")
    H = hexc("#f0c650")
    B(M, (1.25, .70, .62), (0, 0, .31), H, bevel=.08, seg=2, paint=lambda v, n, c: c * (1 - .14 * (np.sin(v[:, 0:1] * 31 + v[:, 2:3] * 17) > .3)))
    for x in (-.32, .32):
        B(M, (.05, .73, .65), (x, 0, .31), RED, bevel=.02)
    rs = np.random.RandomState(6)
    for i in range(12):
        leaf(M, ((rs.rand() - .5) * 1.1, (rs.rand() - .5) * .6, .60), rs.rand() * 360, .20, .025, 30, 40, 2, H * .9, H, 0, "blade")
    M.collide((1.25, .7, .62), (0, 0, .31))
    return ship(M, "props", .5)


def hay_round():
    M = Model("hay_round")
    H = hexc("#f0c650")
    M.lathe([(0, -.60), (.20, -.61), (.22, -.58), (.44, -.60), (.46, -.57), (.72, -.58), (.80, -.50), (.80, .50), (.72, .58), (.46, .57), (.44, .60), (.22, .58), (.20, .61), (0, .60)], (0, 0, .78), (0, 90, 0), H, 14,
            paint=lambda v, n, c: c * (1 - .16 * (np.sin(np.hypot(v[:, 1:2], v[:, 2:3] - .78) * 26 + np.arctan2(v[:, 1:2], v[:, 2:3] - .78)) > .2)))
    for x in (-.3, .3):
        M.lathe([(.80, -.03), (.815, -.03), (.815, .03), (.80, .03)], (x, 0, .78), (0, 90, 0), WHT, 14)
    M.collide((1.2, 1.4, 1.5), (0, 0, .75))
    return ship(M, "props", .6)


def scarecrow():
    M = Model("scarecrow")
    B(M, (.10, .10, 2.3), (0, 0, 1.15), WD, bevel=.02)
    B(M, (1.7, .09, .09), (0, 0, 1.45), WD, (0, 3, 0), .02)
    M.lathe([(.30, 0), (.27, .10), (.22, .55), (.10, .66), (0, .68)], (0, 0, .95), col=RED, seg=9, squash=(1, .7), paint=lambda v, n, c: np.where((np.sin(v[:, 0:1] * 24) > .3) | (np.sin(v[:, 2:3] * 24) > .3), c, c * .62))
    for s in (1, -1):
        M.tube([(.14 * s, 0, 1.50), (.50 * s, 0, 1.47 + .02 * s), (.72 * s, 0, 1.43 + .02 * s)], [.10, .09, .11], RED, 7)
        for i in range(4):
            leaf(M, (.72 * s, 0, 1.44), 90 * s + (i - 1.5) * 30, .24, .035, 10, 40, 2, hexc("#d9a936"), hexc("#f6d565"), 0, "blade")
        leaf(M, (.10 * s, 0, .98), 90 * s, .3, .06, -40, 60, 2, hexc("#d9a936"), hexc("#f6d565"), 0, "blade")
    k = len(M.pieces)
    M.ball((.23, .21, .24), (0, 0, 0), col=hexc("#e3c48e"), seg=10, rings=7)
    for s in (1, -1):
        plk(M, (.10, .03, .025), (.09 * s, .20, .04), BLK, (0, 45, 0))
        plk(M, (.10, .03, .025), (.09 * s, .20, .04), BLK, (0, -45, 0))
    M.tube([(-.10, .19, -.08), (0, .215, -.12), (.10, .19, -.08)], .012, BLK, 4)
    M.lathe([(.40, 0), (.40, .03), (.22, .06), (.19, .28), (.12, .34), (0, .34)], (0, 0, .13), (0, 0, 0), W1, 10)
    M.lathe([(.215, .05), (.225, .05), (.215, .12), (.205, .12)], (0, 0, .13), col=RED, seg=10)
    spin(M, k, (0, 11, 0), (0, .02, 1.86))
    return ship(M, "props", .6)


def wheelbarrow():
    M = Model("wheelbarrow")
    M.box((.62, .85, .34), (0, .05, .48), (180, 0, 0), GRN, .03, 1, taper=(1.25, 1.2))
    M.ball((.32, .42, .20), (0, .05, .62), col=DIRT, seg=9, rings=5)
    for s in (1, -1):
        M.tube([(.10 * s, .78, .20), (.26 * s, -.1, .32), (.30 * s, -.95, .56)], .028, W2, 5)
        M.tube([(.26 * s, -.30, .32), (.28 * s, -.40, 0)], .022, MTD, 5)
    M.lathe([(0, -.05), (.13, -.05), (.19, -.03), (.19, .03), (.13, .05), (0, .05)], (0, .78, .19), (0, 90, 0), RUB, 10)
    M.collide((.75, 1.5, .7), (0, 0, .35))
    return ship(M, "props", .5)


def trough():
    M = Model("trough")
    B(M, (2.0, .10, .46), (0, .32, .42), W2, (-8, 0, 0), .02)
    B(M, (2.0, .10, .46), (0, -.32, .42), W2, (8, 0, 0), .02)
    for x in (-.98, .98):
        B(M, (.10, .72, .46), (x, 0, .42), WD, bevel=.02)
        for y in (-.24, .24):
            B(M, (.12, .12, .30), (x, y, .12), WDD, bevel=.02)
    B(M, (1.9, .60, .06), (0, 0, .54), hexc("#6fdcf5"), bevel=.01)
    M.collide((2.0, .75, .65), (0, 0, .33))
    return ship(M, "props", .5)


def well():
    M = Model("well")
    rs = np.random.RandomState(5)
    for r in range(3):
        for i in range(10):
            a = (i + .5 * (r % 2)) * 36
            k = len(M.pieces)
            B(M, (.52, .26, .27), (0, .82, .15 + r * .28), jitter(rs, ST[rs.randint(4)], .06), bevel=.05)
            spin(M, k, (0, 0, a))
    M.lathe([(.70, .55), (0, .55)], col=hexc("#2f6f9a"), seg=10)
    for x in (-.95, .95):
        B(M, (.14, .14, 2.3), (x, 0, 1.15), WD, bevel=.025)
    M.tube([(-1.0, 0, 1.75), (1.12, 0, 1.75)], .06, W2, 7)
    M.tube([(1.12, 0, 1.75), (1.16, 0, 1.45), (1.32, 0, 1.45)], .025, IRON, 5)
    M.tube([(0, 0, 1.75), (0, 0, 1.08)], .015, W3, 4)
    M.lathe([(0, 0), (.13, 0), (.17, .26), (.14, .26), (.12, .04), (0, .04)], (0, 0, .84), col=W1, seg=9)
    for s in (1, -1):
        for i in range(3):
            B(M, (2.3, .34, .06), (0, s * (.12 + i * .235), 2.62 - i * .20), jitter(rs, hexc("#4f8fdc"), .08), (-40 * s, 0, 0), .012)
    M.collide((1.9, 1.9, .85), (0, 0, .42))
    for x in (-.95, .95):
        M.collide((.16, .16, 2.3), (x, 0, 1.15))
    return ship(M, "props", .8)


def tractor():
    M = Model("tractor")
    G2 = hexc("#4fb648")
    B(M, (.80, 1.7, .62), (0, .85, .98), G2, bevel=.10, seg=2)
    B(M, (.60, .10, .42), (0, 1.70, .98), BLK, bevel=.02)
    B(M, (1.05, 1.1, .50), (0, -.55, .85), G2, bevel=.08, seg=2)
    B(M, (.60, .56, .12), (0, -.62, 1.20), YEL, bevel=.04)
    B(M, (.60, .12, .48), (0, -.90, 1.44), YEL, (10, 0, 0), .04)
    for s in (1, -1):
        k = len(M.pieces)
        M.lathe([(0, -.17), (.42, -.17), (.66, -.19), (.74, -.12), (.74, .12), (.66, .19), (.42, .17), (.38, .10), (.12, .12), (0, .14)], (.80 * s, -.62, .74), (0, 90 * s, 0), RUB, 16,
                paint=lambda v, n, c: np.where(np.hypot(v[:, 1:2] + .62, v[:, 2:3] - .74) < .43, YEL, c))
        for i in range(12):
            a = i * 30
            q = len(M.pieces)
            plk(M, (.32, .12, .07), (.80 * s, 0, .75), RUB * 1.15, (0, 0, 24 * s))
            spin(M, q, (a, 0, 0), (0, -.62, .74))
        _wheel(M, .58 * s, 1.42, .38, .22, YEL)
        M.box((.36, 1.15, .07), (.78 * s, -.62, 1.55), (0, 0, 0), G2, .03, 1)
        M.ball((.10, .06, .10), (.27 * s, 1.72, 1.16), col=GLOWY, seg=8, rings=5, region="accent", glow=.8)
    M.tube([(.24, 1.2, 1.25), (.24, 1.2, 1.95)], .045, MTD, 6)
    M.tube([(0, .08, 1.20), (0, -.16, 1.52)], .025, MTD, 5)
    M.lathe([(.18, -.02), (.21, 0), (.18, .02)], (0, -.18, 1.55), (34, 0, 0), BLK, 10)
    M.collide((1.0, 1.9, 1.3), (0, .8, .75))
    M.collide((1.9, 1.5, 1.6), (0, -.62, .8))
    return ship(M, "props", 1.0)


# --------------------------------------------------------------------------- interiors
def bed():
    M = Model("bed")
    B(M, (1.5, 2.1, .26), (0, 0, .28), W2, bevel=.03)
    B(M, (1.42, 2.0, .24), (0, 0, .50), WHT, bevel=.07, seg=2)
    B(M, (1.50, 1.35, .20), (0, .34, .58), BLUE, bevel=.07, seg=2, paint=lambda v, n, c: np.where((np.floor(v[:, 0:1] * 2.7) + np.floor(v[:, 1:2] * 2.7)) % 2 > .5, c, c * .86 + .10))
    for x in (-.36, .36):
        B(M, (.58, .36, .17), (x, -.72, .69), WHT, (10, 0, 3), .07, 2)
    M.slab([(-.80, 0), (.80, 0), (.80, .70), (.40, .95), (-.40, .95), (-.80, .70)], -.05, .05, (0, -1.07, .20), (90, 0, 0), WD, .03, 1)
    B(M, (1.6, .10, .46), (0, 1.07, .36), WD, bevel=.03)
    M.collide((1.5, 2.2, .68), (0, 0, .34))
    return ship(M, "props", .6)


def sofa():
    M = Model("sofa")
    W = np.array([1, 1, 1.0])
    B(M, (2.0, .82, .34), (0, 0, .28), W * .9, bevel=.06, seg=2, region="shirt")
    for x in (-.44, .44):
        B(M, (.84, .70, .20), (x, .05, .50), W, bevel=.07, seg=2, region="shirt")
        B(M, (.84, .22, .52), (x, -.32, .78), W, (10, 0, 0), .08, 2, region="shirt")
    for x in (-.98, .98):
        B(M, (.24, .86, .56), (x, 0, .42), W * .92, bevel=.09, seg=2, region="shirt")
    B(M, (.40, .14, .36), (-.60, -.08, .76), YEL, (16, 8, 6), .06, 2)
    for x in (-.85, .85):
        for y in (-.32, .32):
            B(M, (.09, .09, .12), (x, y, .06), WDD, bevel=.01)
    M.collide((2.1, .85, .6), (0, 0, .3))
    M.collide((2.1, .30, .5), (0, -.32, .85))
    return ship(M, "props", .6)


def rug():
    M = Model("rug")
    for r, c in ((1.35, RED), (1.10, CREAM), (.85, TEAL), (.55, CREAM), (.30, RED)):
        M.lathe([(r, .0), (r, .025 + (1.35 - r) * .004), (0, .026 + (1.35 - r) * .004)], col=c, seg=22, squash=(1, .72), aomin=.9)
    return ship(M, "props", .3, floor=None)


def table():
    M = Model("table")
    M.lathe([(0, .70), (.66, .70), (.70, .73), (.70, .76), (.66, .79), (0, .79)], col=W1, seg=14)
    M.lathe([(.34, 0), (.30, .05), (.08, .12), (.07, .60), (.16, .70)], col=WD, seg=9)
    M.lathe([(0, 0), (.09, 0), (.10, .06), (.08, .16), (.05, .18), (0, .17)], (.15, .1, .79), col=TEAL, seg=8)
    for i in range(5):
        leaf(M, (.15, .1, .95), i * 72, .24, .10, 70, 50, 3, STEMD, STEM, .3)
        M.ball(.04, (.15 + math.cos(i * 1.25) * .11, .1 + math.sin(i * 1.25) * .11, 1.10 + (i % 2) * .05), col=[PINK, YEL][i % 2], seg=6, rings=4)
    M.lathe([(0, 0), (.13, .01), (.15, .03), (0, .02)], (-.30, .15, .79), col=WHT, seg=10)
    M.lathe([(0, 0), (.05, 0), (.055, .10), (.045, .10), (.04, .02), (0, .02)], (-.1, -.35, .79), col=RED, seg=8)
    M.collide((1.2, 1.2, .8), (0, 0, .4))
    return ship(M, "props", .6)


def chair():
    M = Model("chair")
    B(M, (.46, .46, .06), (0, 0, .46), W1, bevel=.015)
    for x in (-.19, .19):
        B(M, (.055, .055, .46), (x, .19, .23), WD, bevel=.01)
        B(M, (.055, .055, 1.0), (x, -.20, .50), WD, (3, 0, 0), .01)
    for z in (.68, .88):
        B(M, (.42, .04, .11), (0, -.215, z), W1, (3, 0, 0), .012)
    M.collide((.46, .46, .5), (0, 0, .25))
    return ship(M, "props", .5)


def fireplace():
    M = Model("fireplace")
    rs = np.random.RandomState(8)
    for z in range(4):
        for i in range(2):
            for s in (1, -1):
                B(M, (.24, .50, .27), ((.62 + (i - .5) * .25) * s, 0, .15 + z * .28), jitter(rs, hexc("#c9705a"), .10), bevel=.03)
    for i in range(6):
        B(M, (.27, .50, .24), (-.68 + i * .272, 0, 1.26), jitter(rs, hexc("#c9705a"), .10), bevel=.03)
    B(M, (1.75, .66, .12), (0, .04, 1.45), WD, bevel=.03)
    B(M, (1.55, .06, 1.15), (0, -.22, .58), BLK, bevel=0)
    B(M, (.95, .50, .06), (0, 0, .03), ST[3], bevel=.02)
    for x, a in ((-.14, 14), (.14, -14), (0, 80)):
        M.cyl(.07, .62, (x, .02, .14 + (.1 if a == 80 else 0)), (90, 0, a), WD, seg=7, bevel=.015)
    M.lathe([(0, 0), (.20, .05), (.17, .20), (.07, .36), (0, .46)], (0, .0, .18), col=ORG, seg=8, glow=1)
    M.lathe([(0, 0), (.11, .04), (.09, .14), (.03, .25), (0, .30)], (.02, .08, .18), col=YEL, seg=7, glow=1)
    for i in range(3):
        B(M, (1.2 - i * .1, .44 - i * .04, .56), (0, -.02, 1.80 + i * .55), jitter(rs, hexc("#c9705a"), .06), bevel=.03)
    M.lathe([(0, 0), (.05, 0), (.03, .05), (.07, .16), (.08, .22), (0, .22)], (-.6, .1, 1.51), col=YEL, seg=8)
    B(M, (.34, .05, .28), (.52, .05, 1.66), W3, (-8, 0, 0), .015)
    plk(M, (.26, .06, .20), (.52, .055, 1.66), GLASS, (-8, 0, 0))
    M.collide((1.7, .6, 1.5), (0, 0, .75))
    return ship(M, "props", .7, empties=dict(fire=(0, .1, .35)))


def kitchen():
    M = Model("kitchen")
    B(M, (2.4, .64, .84), (0, 0, .44), TEAL, bevel=.02)
    B(M, (2.5, .72, .08), (0, .02, .90), CREAM, bevel=.02)
    for i in range(4):
        x = -.90 + i * .60
        if i == 2:
            B(M, (.54, .05, .74), (x, .33, .45), WHT, bevel=.02)
            B(M, (.40, .04, .32), (x, .36, .38), BLK, bevel=.02, glow=0)
            for q in range(3):
                M.cyl(.03, .03, (x - .15 + q * .15, .37, .72), (-90, 0, 0), BLK, seg=6, bevel=.005)
            for sx in (-.13, .13):
                for sy in (-.12, .14):
                    M.lathe([(.05, 0), (.10, 0), (.10, .015), (.05, .015)], (x + sx, sy, .94), col=BLK, seg=9)
            M.lathe([(0, 0), (.13, 0), (.14, .14), (.12, .14), (.11, .03), (0, .03)], (x - .13, -.12, .955), col=RED, seg=9)
        else:
            B(M, (.50, .04, .66), (x, .33, .44), TEAL * 1.12, bevel=.02)
            M.ball(.03, (x + .18, .37, .58), col=YEL, seg=6, rings=4)
    M.lathe([(.05, .0), (.20, 0), (.21, .015), (.17, .02)], (-.60, .02, .935), col=MTL, seg=10)
    M.tube([(-.60, -.24, .94), (-.60, -.24, 1.20), (-.60, -.08, 1.24), (-.60, -.04, 1.16)], .022, MTL, 5)
    for i in range(3):
        M.lathe([(0, 0), (.06, 0), (.065, .14), (.03, .17), (0, .18)], (-1.05 + i * .02, -.18 + i * .16, .94), col=[RED, YEL, GRN][i], seg=7)
    M.collide((2.5, .72, .95), (0, 0, .47))
    return ship(M, "props", .6)


def fridge():
    M = Model("fridge")
    B(M, (.80, .74, 1.80), (0, 0, .92), hexc("#ff9a8a"), bevel=.09, seg=3)
    B(M, (.74, .04, 1.02), (0, .375, .60), hexc("#ff9a8a") * .95, bevel=.05, seg=2)
    B(M, (.74, .04, .54), (0, .375, 1.44), hexc("#ff9a8a") * .95, bevel=.05, seg=2)
    for z, h in ((.90, .30), (1.34, .22)):
        B(M, (.05, .06, h), (-.28, .42, z), MTL, bevel=.02)
    for x, z, c in ((.12, 1.50, YEL), (.22, 1.38, BLUE), (.02, 1.36, GRN)):
        plk(M, (.09, .02, .09), (x, .405, z), c, (0, 14, 0))
    plk(M, (.22, .015, .26), (.14, .405, .80), WHT, (0, -5, 0))
    M.collide((.8, .75, 1.82), (0, 0, .91))
    return ship(M, "props", .6)


def bookshelf():
    M = Model("bookshelf")
    rs = np.random.RandomState(3)
    for x in (-.58, .58):
        B(M, (.06, .34, 1.9), (x, 0, .95), WD, bevel=.012)
    plk(M, (1.14, .03, 1.86), (0, -.15, .95), WDD)
    for i in range(5):
        B(M, (1.14, .33, .05), (0, 0, .06 + i * .455), WD, bevel=.01)
    for r in range(4):
        x = -.52
        while x < .38:
            w, h = .05 + rs.rand() * .05, .26 + rs.rand() * .11
            plk(M, (w - .006, .22, h), (x + w / 2, .01, .09 + r * .455 + h / 2), [RED, TEAL, BLUE, YEL, PURP, ORG, GRN, CREAM][rs.randint(8)], (0, (rs.rand() - .3) * 6, 0), aomin=.7)
            x += w + .004
    M.ball(.09, (.46, .02, .19), col=BLUE, seg=8, rings=6)
    M.collide((1.2, .36, 1.9), (0, 0, .95))
    return ship(M, "props", .5)


def workbench():
    M = Model("workbench")
    rs = np.random.RandomState(7)
    for i in range(4):
        B(M, (2.0, .20, .08), (0, -.30 + i * .20, .92), jitter(rs, W1), bevel=.012)
    for x in (-.88, .88):
        for y in (-.30, .30):
            B(M, (.13, .13, .88), (x, y, .44), WD, bevel=.02)
    B(M, (1.8, .66, .05), (0, 0, .26), W2, bevel=.012)
    B(M, (2.0, .05, .90), (0, -.40, 1.45), W2, bevel=.012)
    # tools on the pegboard
    M.tube([(-.7, -.35, 1.20), (-.7, -.35, 1.62)], .025, W3, 5)
    B(M, (.26, .09, .10), (-.7, -.34, 1.66), MTD, bevel=.02)
    M.slab([(0, 0), (.55, .02), (.58, .14), (0, .20)], -.012, .012, (-.35, -.35, 1.50), (90, 0, 0), MTL, 0, flat=True)
    B(M, (.16, .05, .18), (-.42, -.35, 1.60), RED, bevel=.02)
    M.lathe([(.07, -.015), (.10, -.015), (.10, .015), (.07, .015)], (.52, -.35, 1.66), (-90, 0, 0), MT, 9)
    M.tube([(.52, -.35, 1.56), (.52, -.35, 1.24)], .025, MT, 5)
    # bench clutter
    B(M, (.34, .22, .16), (.62, .05, 1.04), RED, bevel=.025)
    M.tube([(.50, .05, 1.12), (.52, .05, 1.20), (.72, .05, 1.20), (.74, .05, 1.12)], .014, MTD, 4)
    B(M, (.20, .30, .14), (-.72, .16, 1.03), MTD, bevel=.02)
    B(M, (.22, .06, .10), (-.72, .32, 1.10), MT, bevel=.015)
    M.lathe([(0, 0), (.07, 0), (.075, .18), (0, .18)], (.18, -.15, .96), col=YEL, seg=8)
    for i in range(3):
        M.tube([(.18, -.15, 1.1), (.15 + i * .04, -.18 + i * .03, 1.30)], .012, [RED, BLUE, W3][i], 4)
    B(M, (.36, .26, .20), (-.40, .0, .39), BLUE, bevel=.02)
    M.collide((2.0, .85, .98), (0, 0, .49))
    M.collide((2.0, .1, .95), (0, -.40, 1.45))
    return ship(M, "props", .6)


def tv():
    M = Model("tv")
    B(M, (1.05, .46, .42), (0, 0, .21), W2, bevel=.02)
    for x in (-.25, .25):
        B(M, (.46, .03, .32), (x, .235, .21), W1, bevel=.012)
        M.ball(.022, (x * .3, .26, .22), col=YEL, seg=5, rings=3)
    B(M, (.86, .46, .64), (0, -.02, .78), W3, bevel=.06, seg=2)
    B(M, (.56, .06, .46), (-.10, .20, .78), GLASS, bevel=.05, seg=2, glow=.45)
    for i in range(3):
        M.cyl(.035, .04, (.32, .22, .92 - i * .11), (-90, 0, 0), BLK, seg=7, bevel=.008)
    for s in (1, -1):
        M.tube([(0, -.05, 1.10), (.28 * s, -.05, 1.46)], .012, MTD, 4)
        M.ball(.025, (.28 * s, -.05, 1.46), col=RED, seg=5, rings=4)
    M.collide((1.05, .5, 1.1), (0, 0, .55))
    return ship(M, "props", .5)


def floor_lamp():
    M = Model("floor_lamp")
    M.lathe([(0, 0), (.17, 0), (.17, .03), (.03, .06), (.02, 1.35), (0, 1.36)], col=YEL, seg=9)
    M.lathe([(.27, 0), (.14, .30), (.12, .30), (.25, .0)], (0, 0, 1.28), col=PINK, seg=11, region="accent", glow=.7)
    return ship(M, "props", .4, empties=dict(light=(0, 0, 1.35)))


def plant_pot():
    M = Model("plant_pot")
    M.lathe([(0, 0), (.17, 0), (.23, .32), (.26, .33), (.26, .39), (.21, .39), (.19, .34), (0, .34)], col=hexc("#d9764a"), seg=10)
    for i in range(9):
        leaf(M, (0, 0, .34), i * 137.5, .55 + (i % 3) * .12, .20, 76 - (i % 3) * 16, 80, 5, STEMD, STEM, .3)
    return ship(M, "props", .4)


def picture():
    """Wall picture frame (back at y=0, faces +Y)."""
    M = Model("picture")
    B(M, (.72, .05, .54), (0, .02, 0), YEL, bevel=.02)
    plk(M, (.58, .06, .40), (0, .022, 0), hexc("#7fd0f0"), aomin=.9)
    M.ball((.20, .02, .10), (-.06, .05, -.15), col=GRN, seg=9, rings=5)
    M.ball((.16, .02, .09), (.14, .052, -.16), col=GRN * .85, seg=9, rings=5)
    M.ball((.05, .02, .05), (.18, .05, .10), col=YEL, seg=8, rings=5)
    return ship(M, "props", .3, floor=None)


STREET = [lamp_post, bench, mailbox, trash_can, trash_bags, hydrant, signpost, cone, barrier, stop_sign, phone_box, fountain, duck, bus_stop, car, pickup, ice_van, bus, billboard, power_pole, dumpster, tires, barrel, drum, drum_red, crate, crate_small, pallet]
GARDEN = [picket_fence, gnome, flamingo, grill, dog_house, bird_bath, clothesline, garden_bed, swing_set, slide]
FARM = [rail_fence, hay_bale, hay_round, scarecrow, wheelbarrow, trough, well, tractor]
INSIDE = [bed, sofa, rug, table, chair, fireplace, kitchen, fridge, bookshelf, workbench, tv, floor_lamp, plant_pot, picture]
ALL = STREET + GARDEN + FARM + INSIDE
