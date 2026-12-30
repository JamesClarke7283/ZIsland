# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland plants, rocks and clouds.  Z up, metres, origin on the ground.

Foliage uses the "hair" tint region with a near-white gradient, so one mesh gives green, autumn or
pink trees depending on the per-instance tint picked by the island baker.
"""
import numpy as np, math
from zkit import *
from buildings import ship, jitter, WD, WDD, W1, W2, W3, ST, WHT, YEL, BLK, MT, MTD, MTL

BARK, BARKD, BIRCH = hexc("#9a6238"), hexc("#6e4229"), hexc("#f3ecdc")
STEM, STEMD = hexc("#69b843"), hexc("#3f8f3e")
RK, RKD, RKL, MOSS = hexc("#a7a0b8"), hexc("#7d7596"), hexc("#cdc7d8"), hexc("#7fbf4a")
SANDY = hexc("#e9cf9a")


def leafpaint(z0, z1, lo=(.50, .68, .74), hi=(1.0, 1.0, .90)):
    lo, hi = np.array(lo), np.array(hi)

    def f(v, n, c):
        t = np.clip((v[:, 2] - z0) / max(z1 - z0, 1e-3), 0, 1) * .55 + (n[:, 2] * .5 + .5) * .45
        t = t * t * (3 - 2 * t)
        w = np.sin(v[:, 0] * 3.1 + v[:, 1] * 2.3) * np.sin(v[:, 2] * 2.7 + v[:, 0] * 1.3)
        return (lo + (hi - lo) * t[:, None]) * (1 - .06 * (w[:, None] + 1))
    return f


def crown(M, balls, k=.16, res=.17, ratio=.2, lump=.07, freq=4.2, seed=1, leaves=16, ls=.30, region="hair", flat_bottom=None):
    """Puffy cartoon foliage from a few overlapping balls, plus little leaf marks stuck on the surface."""
    s = None
    for x, y, z, r in balls:
        b = sph((x, y, z), r)
        s = b if s is None else s.u(b, k)
    ph = np.random.RandomState(seed).rand(3) * 6
    s = s.disp(lambda p: lump * np.sin(freq * p[..., 0] + ph[0]) * np.sin(freq * p[..., 1] + ph[1]) * np.sin(freq * p[..., 2] + ph[2]))
    if flat_bottom is not None:
        s = s.cut(half(2, flat_bottom, -1), .2)
    B = np.array(balls)
    lo = (B[:, :3] - B[:, 3:]).min(0) - .25
    hi = (B[:, :3] + B[:, 3:]).max(0) + .25
    p = M.clay(s, lo, hi, res, (1, 1, 1), ratio, region=region, paint=leafpaint(lo[2] + .2, hi[2] - .2))
    rs = np.random.RandomState(seed + 7)
    V, N = p['v'], p['n']
    ok = np.nonzero((N[:, 2] > -.35))[0]
    vs, fs, cs = [], [], []
    for i in rs.choice(ok, min(leaves, len(ok)), replace=False):
        n = N[i]
        t = np.cross(n, [0, 0, 1.0])
        t = t / max(np.linalg.norm(t), 1e-6)
        b = np.cross(n, t)
        a = rs.rand() * 6.28
        for da in (-.5, .5):
            d = math.cos(a + da) * t + math.sin(a + da) * b
            e = np.cross(n, d)
            o = V[i] + n * .015
            q = len(vs)
            vs += [o, o + d * ls * .5 + e * ls * .24 + n * .02, o + d * ls + n * .015, o + d * ls * .5 - e * ls * .24 + n * .02]
            fs.append((q, q + 3, q + 2, q + 1))
            cs.append(1.0 if rs.rand() > .4 else .0)
    if vs:
        cs = np.repeat(np.array(cs), 4)[:, None]
        cc = np.array([1.0, 1.0, .82]) * cs + np.array([.62, .82, .66]) * (1 - cs)
        vs = np.array(vs)
        pc = M.add(vs, fs, (1, 1, 1), region=region, paint=lambda v, n, c: cc)
        g = vs - np.array([V[:, 0].mean(), V[:, 1].mean(), V[:, 2].mean()])
        g = g / np.maximum(np.linalg.norm(g, axis=1), 1e-6)[:, None]
        for fa in pc['f']:            # face outward whatever way the quad was wound
            p0, p1, p2 = vs[fa[0]], vs[fa[1]], vs[fa[2]]
            if np.cross(p1 - p0, p2 - p0) @ g[fa[0]] < 0:
                pc['f'][pc['f'].index(fa)] = fa[::-1]
        pc['n'] = g
        pc['aomin'] = .9
    return p


def bark(z0, z1, a=BARKD, b=BARK):
    def f(v, n, c):
        t = np.clip((v[:, 2] - z0) / (z1 - z0), 0, 1)[:, None]
        s = .06 * np.sin(np.arctan2(n[:, 1], n[:, 0]) * 5 + v[:, 2] * 1.5)[:, None]
        return a * (1 - t) + b * t + s
    return f


def leaf(M, p0, yaw, L, W, up=60, droop=90, seg=5, c0=STEMD, c1=STEM, fold=.22, shape="leaf", region="none", start=.0, twist=0, two=True, aomin=.55):
    """An arching leaf strip with a folded mid-rib, visible from both sides."""
    a = math.radians(yaw)
    d = np.array([math.sin(a), math.cos(a), 0])
    side = np.array([d[1], -d[0], 0])
    p = np.array(p0, float)
    V, C = [], []
    c0, c1 = np.asarray(c0), np.asarray(c1)
    for i in range(seg + 1):
        t = i / seg
        e = math.radians(up - droop * t)
        fw = d * math.cos(e) + np.array([0, 0, 1.0]) * math.sin(e)
        nn = -d * math.sin(e) + np.array([0, 0, 1.0]) * math.cos(e)
        if i:
            p = p + fw * (L / seg)
        if shape == "leaf":
            w = math.sin(math.pi * min(1, (start + (1 - start) * t) ** .75)) if t < 1 else 0
        elif shape == "blade":
            w = (1 - t) ** .6
        elif shape == "palm":
            w = (math.sin(math.pi * (.10 + .90 * t) ** .7)) * (1.0 if i % 2 else .50) if t < 1 else 0
        else:                       # petal
            w = math.sin(math.pi * min(1, .15 + .80 * t) ** 1.2) if t < 1 else .35
        w = max(w, .02) * W / 2
        tw = math.radians(twist * t)
        s2 = side * math.cos(tw) + nn * math.sin(tw)
        back = fw * (-w * .7 if shape == "palm" and i % 2 == 0 else 0)
        V += [p - s2 * w + nn * fold * w + back, p.copy(), p + s2 * w + nn * fold * w + back]
        cc = c0 * (1 - t) + c1 * t
        C += [cc, cc * .86, cc]
    F = []
    for i in range(seg):
        k = i * 3
        F += [(k, k + 1, k + 4, k + 3), (k + 1, k + 2, k + 5, k + 4)]
    V, C = np.array(V), np.array(C)
    n = face_weighted_normals(V, F)
    if n[:, 2].sum() < 0:
        F = [f[::-1] for f in F]
        n = -n
    # blend normals upward: soft, readable cel bands instead of noisy stripes
    n = n + np.array([0, 0, 1.1])
    n = n / np.linalg.norm(n, axis=1)[:, None]
    M.add(V, F, (1, 1, 1), region=region, n=n, paint=lambda v, m, c: C, aomin=aomin)
    if two:
        M.add(V, [f[::-1] for f in F], (1, 1, 1), region=region, n=n * np.array([.6, .6, 1.0]) / np.linalg.norm(n * np.array([.6, .6, 1.0]), axis=1)[:, None], paint=lambda v, m, c: C * .84, aomin=aomin)


# ------------------------------------------------------------------------------ trees
def tree_round_a():
    M = Model("tree_round_a")
    M.tube([(0, 0, -.4), (.02, 0, .15), (.10, .02, 1.2), (.02, 0, 2.3), (0, 0, 3.4)], [.46, .30, .21, .19, .12], (1, 1, 1), 8, paint=bark(-.2, 2.6))
    M.tube([(.06, 0, 1.75), (.55, .15, 2.35), (.95, .25, 3.0)], [.13, .11, .07], BARK, 6)
    M.tube([(.04, 0, 2.0), (-.5, -.12, 2.55), (-.85, -.2, 3.1)], [.12, .10, .06], BARK, 6)
    for a in (20, 140, 260):
        r = math.radians(a)
        M.tube([(.16 * math.cos(r), .16 * math.sin(r), .28), (.40 * math.cos(r), .40 * math.sin(r), .03), (.66 * math.cos(r), .66 * math.sin(r), -.10)], [.13, .11, .04], BARKD, 6)
    crown(M, [(0, 0, 4.1, 1.55), (1.2, .35, 3.45, 1.05), (-1.15, -.25, 3.55, 1.1), (.2, -1.1, 3.4, 1.0), (-.15, 1.05, 3.55, 1.02), (.1, .1, 5.15, 1.05)], ratio=.125, seed=1, leaves=18, ls=.34)
    M.collide((.5, .5, 3.4), (.05, 0, 1.6))
    return ship(M, "nature", 1.6, strength=.85)


def tree_round_b():
    M = Model("tree_round_b")
    M.tube([(0, 0, -.4), (0, 0, .2), (-.12, .03, 1.6), (.06, 0, 3.2), (0, 0, 4.6)], [.56, .36, .26, .22, .13], (1, 1, 1), 8, paint=bark(-.2, 3.4))
    M.tube([(-.02, 0, 2.6), (.65, .2, 3.4), (1.1, .4, 4.1)], [.15, .12, .07], BARK, 6)
    M.tube([(.0, 0, 2.9), (-.7, 0, 3.6), (-1.1, .1, 4.3)], [.14, .11, .07], BARK, 6)
    for a in (60, 175, 300):
        r = math.radians(a)
        M.tube([(.2 * math.cos(r), .2 * math.sin(r), .36), (.50 * math.cos(r), .50 * math.sin(r), .04), (.82 * math.cos(r), .82 * math.sin(r), -.12)], [.16, .13, .05], BARKD, 6)
    crown(M, [(0, 0, 5.3, 1.75), (1.45, .5, 4.6, 1.12), (-1.4, .1, 4.8, 1.22), (.35, -1.35, 4.5, 1.12), (0, 1.3, 4.7, 1.08), (-.25, .1, 6.75, 1.25), (.95, -.4, 6.1, .98)], res=.2, ratio=.14, seed=5, leaves=20, ls=.38)
    M.collide((.6, .6, 4.4), (0, 0, 2.1))
    return ship(M, "nature", 1.8, strength=.85)


def tree_small():
    """Lollipop street tree."""
    M = Model("tree_small")
    M.tube([(0, 0, -.3), (0, 0, .1), (.04, 0, 1.0), (0, 0, 2.1)], [.26, .17, .12, .10], (1, 1, 1), 7, paint=bark(-.1, 1.6))
    crown(M, [(0, 0, 2.75, 1.08), (.55, .25, 2.35, .62), (-.5, -.3, 2.4, .66), (0, 0, 3.5, .66)], res=.14, ratio=.20, lump=.05, freq=5.5, seed=9, leaves=12, ls=.26)
    M.collide((.3, .3, 2.2), (0, 0, 1.0))
    return ship(M, "nature", 1.2, strength=.85)


def tree_birch():
    M = Model("tree_birch")
    rs = np.random.RandomState(4)

    def bp(v, n, c):
        a = np.arctan2(n[:, 1], n[:, 0])
        m = (np.sin(v[:, 2] * 7.3 + np.sin(a * 2) * 1.8) > .80)
        c = np.tile(BIRCH, (len(v), 1))
        c[m] = hexc("#4b4458")
        return c
    for ox, oy, lean, h in ((0, 0, .15, 5.4), (.42, .22, .5, 4.2)):
        pts = [(ox + lean * (t ** 1.6), oy + .1 * math.sin(t * 5), -.3 + (h + .3) * t) for t in np.linspace(0, 1, 15)]
        M.tube(pts, list(np.linspace(.17, .07, 15)), (1, 1, 1), 7, paint=bp, aomin=.6)
    crown(M, [(.15, .0, 5.0, .95), (.75, .25, 4.2, .78), (-.45, -.2, 4.3, .72), (.1, .1, 5.9, .72), (.2, -.55, 3.6, .55), (.7, .4, 5.0, .7)], res=.14, ratio=.13, lump=.09, freq=5.8, seed=3, leaves=22, ls=.24)
    M.collide((.45, .4, 3.4), (.15, .1, 1.6))
    return ship(M, "nature", 1.4, strength=.8)


def _pine(name, h, tiers, r0, seed):
    M = Model(name)
    rs = np.random.RandomState(seed)
    M.tube([(0, 0, -.3), (0, 0, .15), (0, 0, h * .3), (0, 0, h * .8)], [.36, .25, .20, .08], (1, 1, 1), 7, paint=bark(-.2, 1.4))
    zb = h * .17
    span = h - zb
    for i in range(tiers):
        t = i / tiers
        r = r0 * (1 - t) ** .85 + .22
        z0 = zb + span * t
        hh = span / tiers * 1.75
        seg = 14 if i < tiers - 1 else 12
        ph = rs.rand() * 6
        V, F, C = [], [], []
        rings = ((.0, 1.0, 0), (.42, .60, 0), (.86, .16, 1), (1.0, .0, 1))     # (radius, height, zigzag)
        V.append((0, 0, z0 + hh))
        C.append((1, 1, .86))
        for q, (rr, zz, zg) in enumerate(rings[1:]):
            for s in range(seg):
                a = 2 * math.pi * s / seg + ph
                k = (s % 2)
                rad = r * rr * (1 - (.16 * k if zg else .04 * k)) * (1 + .06 * math.sin(a * 3 + ph))
                z = z0 + hh * zz + (.10 * hh * k if q == 2 else 0) - .05 * math.sin(a * 2 + i)
                V.append((math.cos(a) * rad, math.sin(a) * rad, z))
                b = [.92, .80, .66][q]
                C.append((b * .95, b, b * .92))
        for s in range(seg):
            s2 = (s + 1) % seg
            F.append((0, 1 + s, 1 + s2))
            for q in range(2):
                a0 = 1 + q * seg
                F.append((a0 + s, a0 + seg + s, a0 + seg + s2, a0 + s2))
        # underside skirt
        c = len(V)
        V.append((0, 0, z0 + hh * .30))
        C.append((.42, .54, .62))
        base = len(V)
        for s in range(seg):
            V.append(V[1 + 2 * seg + s])
            C.append((.46, .60, .66))
        for s in range(seg):
            F.append((c, base + (s + 1) % seg, base + s))
        C = np.array(C)
        n = face_weighted_normals(np.array(V, float), F)
        M.add(V, F, (1, 1, 1), region="hair", n=n, paint=lambda v, m, cc, C=C: C)
    M.collide((.5, .5, h * .6), (0, 0, h * .3))
    return ship(M, "nature", 1.3, strength=.75)


def tree_pine_a():
    return _pine("tree_pine_a", 6.6, 4, 1.75, 2)


def tree_pine_b():
    return _pine("tree_pine_b", 9.8, 6, 2.15, 8)


def tree_pine_c():
    return _pine("tree_pine_c", 3.6, 3, 1.15, 5)


def _palm(name, h, lean, nf, L, seed):
    M = Model(name)
    rs = np.random.RandomState(seed)
    N = 11
    pts = [np.array([lean * (t ** 1.8), 0, -.3 + (h + .3) * t]) for t in np.linspace(0, 1, N)]
    for i in range(N - 1):
        t = i / (N - 1)
        r = .27 * (1 - t) + .15 * t
        a, b = pts[i], pts[i + 1]
        M.tube([a - (b - a) * .08, a + (b - a) * .25, b], [r * .80, r * .92, r * 1.18], jitter(rs, mix(hexc("#a87848"), hexc("#d2a56a"), t), .06), 8, caps=False, aomin=.6)
    top = pts[-1]
    M.ball((.26, .26, .30), top + np.array([0, 0, .05]), col=hexc("#8f9a3e"), seg=8, rings=5)
    for i in range(3):
        a = i * 2.1 + .5
        M.ball(.17, top + np.array([math.cos(a) * .27, math.sin(a) * .27, -.10]), col=hexc("#7a4a2c"), seg=8, rings=6)
    for i in range(nf):
        y = 360 * i / nf + rs.rand() * 14
        lift = 48 if i % 2 else 22
        leaf(M, top + np.array([0, 0, .12]), y, L * (.9 + rs.rand() * .2), 1.25, lift, 108 if i % 2 else 92, 8, (.62, .78, .62), (1, 1, .84), .42, "palm", "hair", aomin=.6)
    leaf(M, top + np.array([0, 0, .15]), 30, L * .6, .55, 84, 40, 6, (.8, .9, .7), (1, 1, .84), .4, "palm", "hair")
    M.collide((.42, .42, h), (lean * .35, 0, h / 2), (0, math.degrees(math.atan2(lean, h)) * .8, 0))
    return ship(M, "nature", 1.0, strength=.7)


def palm_a():
    return _palm("palm_a", 5.6, 1.3, 11, 2.8, 1)


def palm_b():
    return _palm("palm_b", 7.8, 2.4, 12, 3.1, 3)


def palm_c():
    return _palm("palm_c", 3.0, -.5, 10, 2.2, 6)


def banana():
    """Big jungle leaves straight out of the ground."""
    M = Model("banana")
    rs = np.random.RandomState(2)
    M.tube([(0, 0, -.2), (0, 0, .5), (.03, 0, 1.2)], [.20, .15, .10], hexc("#8ea04a"), 7)
    for i in range(8):
        leaf(M, (0, 0, .5 + .09 * i), i * 137.5, 1.7 + rs.rand() * .6, .72, 74 - i * 2, 96, 6, (.60, .80, .62), (1, 1, .82), .3, "leaf", "hair", .12)
    return ship(M, "nature", 1.0, strength=.7)


def _dead(name, seed, h):
    M = Model(name)
    rs = np.random.RandomState(seed)
    C1, C2 = hexc("#5b4a63"), hexc("#7d6a80")

    def limb(p, d, L, r, depth):
        pts, rad = [np.array(p, float)], [r]
        q = np.array(p, float)
        n = 4
        for i in range(n):
            d = d + (rs.rand(3) - .5) * .55 + np.array([0, 0, .10])
            d = d / np.linalg.norm(d)
            q = q + d * L / n
            pts.append(q.copy())
            rad.append(r * (1 - (i + 1) / n * .62))
        M.tube(pts, rad, mix(C1, C2, min(1, q[2] / h)), 6 if depth else 8, aomin=.65)
        if depth < 2:
            for k in range(3 if depth == 0 else 2):
                j = rs.randint(2, n + 1)
                a = rs.rand() * 6.28 if depth else k * 2.1 + rs.rand()
                nd = np.array([math.cos(a), math.sin(a), .45 + rs.rand() * .5])
                limb(pts[j], nd / np.linalg.norm(nd), L * (.55 + rs.rand() * .2), rad[j] * .72, depth + 1)
    limb((0, 0, -.3), np.array([.05, 0, 1.0]), h * .62, .36, 0)
    for a in (0, 120, 235):
        r = math.radians(a)
        M.tube([(.18 * math.cos(r), .18 * math.sin(r), .34), (.48 * math.cos(r), .48 * math.sin(r), .03), (.85 * math.cos(r), .85 * math.sin(r), -.12)], [.17, .13, .04], C1, 6)
    if seed % 2:        # it is looking at you
        for x, zz, s in ((-.13, 1.42, 1), (.13, 1.47, -1)):
            M.ball((.085, .05, .115), (x, .24, zz), (0, 22 * s, 0), hexc("#241c30"), 7, 5)
        M.ball((.15, .06, .20), (.02, .27, 1.06), col=hexc("#241c30"), seg=8, rings=5)
    M.collide((.6, .6, h * .5), (0, 0, h * .25))
    return ship(M, "nature", 1.0, strength=.7)


def tree_dead_a():
    return _dead("tree_dead_a", 11, 5.4)


def tree_dead_b():
    return _dead("tree_dead_b", 24, 4.4)


# ----------------------------------------------------------------------------- bushes
def bush_a():
    M = Model("bush_a")
    crown(M, [(0, 0, .55, .78), (.62, .15, .42, .52), (-.6, -.1, .45, .56), (.1, -.5, .38, .50), (-.1, .5, .40, .5)], res=.11, ratio=.22, lump=.045, freq=7, seed=2, leaves=16, ls=.22, flat_bottom=-.08)
    return ship(M, "nature", .8, strength=.8)


def bush_b():
    """Berry bush."""
    M = Model("bush_b")
    p = crown(M, [(0, 0, .42, .55), (.42, .1, .34, .38), (-.38, .12, .33, .40), (.02, -.35, .32, .36)], res=.085, ratio=.20, lump=.035, freq=9, seed=4, leaves=12, ls=.17, flat_bottom=-.06)
    rs = np.random.RandomState(1)
    ok = np.nonzero(p['n'][:, 2] > .05)[0]
    for i in rs.choice(ok, 12, replace=False):
        M.ball(.056, p['v'][i] + p['n'][i] * .02, col=hexc("#ff4f5e"), seg=5, rings=3, aomin=.8)
    return ship(M, "nature", .7, strength=.8)


def bush_c():
    """Hibiscus / flowering bush; blossoms take the shirt tint."""
    M = Model("bush_c")
    p = crown(M, [(0, 0, .55, .66), (.5, .2, .45, .48), (-.48, .05, .44, .50), (.05, -.45, .40, .46), (0, .1, .95, .42)], res=.10, ratio=.20, lump=.04, freq=8, seed=6, leaves=10, ls=.2, flat_bottom=-.06)
    rs = np.random.RandomState(3)
    ok = np.nonzero(p['n'][:, 2] > -.05)[0]
    for i in rs.choice(ok, 12, replace=False):
        n = p['n'][i]
        o = p['v'][i] + n * .03
        t = np.cross(n, [.3, .2, 1.0]); t /= np.linalg.norm(t)
        b = np.cross(n, t)
        s = .09 + rs.rand() * .04
        V = [o + n * .02]
        for q in range(10):
            a = q * math.pi / 5
            rr = s if q % 2 == 0 else s * .55
            V.append(o + (math.cos(a) * t + math.sin(a) * b) * rr + n * (.05 if q % 2 == 0 else .02))
        F = [(0, 1 + q, 1 + (q + 1) % 10) for q in range(10)]
        M.add(V, F, (1, 1, 1), region="shirt", n=np.tile(n, (11, 1)), aomin=.92)
        M.ball(.030, o + n * .040, col=YEL, seg=4, rings=2, aomin=.9)
    return ship(M, "nature", .7, strength=.8)


def hedge():
    """2 m clipped hedge section."""
    M = Model("hedge")
    s = rbx((0, 0, .48), (1.02, .34, .54), .16).disp(lambda p: .035 * np.sin(8 * p[..., 0] + 1) * np.sin(9 * p[..., 1]) * np.sin(8 * p[..., 2]))
    p = M.clay(s, (-1.2, -.5, -.15), (1.2, .5, 1.2), .095, (1, 1, 1), .20, region="hair", paint=leafpaint(-.1, 1.05))
    M.collide((2.0, .6, 1.0), (0, 0, .5))
    return ship(M, "nature", .7, strength=.7)


# ----------------------------------------------------------------------- little plants
def fern():
    M = Model("fern")
    rs = np.random.RandomState(5)
    for i in range(8):
        leaf(M, (0, 0, .02), i * 137.5 + rs.rand() * 10, .80 + rs.rand() * .25, .34, 66 - (i % 3) * 12, 92, 5, (.52, .74, .62), (1, 1, .80), .35, "palm", "hair", aomin=.65)
    return ship(M, "nature", .5, strength=.6)


def grass_tall():
    M = Model("grass_tall")
    rs = np.random.RandomState(8)
    for i in range(11):
        a, r = rs.rand() * 6.28, rs.rand() * .16
        leaf(M, (math.cos(a) * r, math.sin(a) * r, -.02), math.degrees(a) * -1 + 90 + rs.rand() * 40, .62 + rs.rand() * .5, .085, 86 - rs.rand() * 14, 42 + rs.rand() * 30, 4, (.55, .74, .58), (1, 1, .76), .2, "blade", "hair", aomin=.75)
    return ship(M, "nature", .5, strength=.5)


def grass_clump():
    """Short wide tuft."""
    M = Model("grass_clump")
    rs = np.random.RandomState(18)
    for i in range(9):
        a = i * 2.4
        leaf(M, (math.cos(a) * .07, math.sin(a) * .07, -.02), math.degrees(-a) + 90, .34 + rs.rand() * .20, .10, 78 - rs.rand() * 26, 46, 3, (.55, .74, .58), (1, 1, .76), .2, "blade", "hair", aomin=.8)
    return ship(M, "nature", .4, strength=.4)


def reeds():
    M = Model("reeds")
    rs = np.random.RandomState(9)
    for i in range(5):
        a, r = rs.rand() * 6.28, rs.rand() * .26
        h = 1.2 + rs.rand() * .7
        x, y = math.cos(a) * r, math.sin(a) * r
        lx, ly = (rs.rand() - .5) * .25, (rs.rand() - .5) * .25
        M.tube([(x, y, -.3), (x + lx * .4, y + ly * .4, h * .5), (x + lx, y + ly, h)], .016, hexc("#8fae4c"), 4)
        if i % 2 == 0:
            M.cyl(.048, .26, (x + lx * 1.04, y + ly * 1.04, h + .02), (ly * -12, lx * 12, 0), hexc("#7c4a2a"), seg=6, bevel=.02)
    for i in range(8):
        leaf(M, ((rs.rand() - .5) * .4, (rs.rand() - .5) * .4, -.2), rs.rand() * 360, 1.1 + rs.rand() * .5, .08, 84, 40, 4, (.55, .72, .56), (1, 1, .78), .2, "blade", "hair", aomin=.75)
    return ship(M, "nature", .5, strength=.4)


def wheat():
    M = Model("wheat")
    rs = np.random.RandomState(10)
    for i in range(7):
        a, r = rs.rand() * 6.28, rs.rand() * .24
        x, y, h = math.cos(a) * r, math.sin(a) * r, .85 + rs.rand() * .25
        lx, ly = (rs.rand() - .5) * .2, (rs.rand() - .5) * .2
        M.tube([(x, y, -.05), (x + lx * .4, y + ly * .4, h * .5), (x + lx, y + ly, h)], .012, hexc("#d8b04c"), 3)
        M.ball((.038, .038, .12), (x + lx * 1.05, y + ly * 1.05, h + .06), (ly * -20, lx * 20, 0), hexc("#f4cf5c"), 5, 3)
        leaf(M, (x, y, .1), rs.rand() * 360, .5, .06, 78, 60, 2, hexc("#c9a544"), hexc("#efd270"), .2, "blade")
    return ship(M, "nature", .5, strength=.4)


def _flower(M, x, y, h, petals, pl, pw, col, centre, yaw=0, tilt=18, region="shirt", up=12, droop=22, cr=.05):
    rs = np.random.RandomState(int(x * 97 + y * 31 + h * 100) % 9999)
    lx, ly = (rs.rand() - .5) * .10, (rs.rand() - .5) * .10
    M.tube([(x, y, -.03), (x + lx * .3, y + ly * .3, h * .5), (x + lx, y + ly, h)], .014, STEMD, 4, aomin=.8)
    k = len(M.pieces)
    for i in range(petals):
        leaf(M, (0, 0, 0), i * 360 / petals + yaw, pl, pw, up, droop, 2, np.asarray(col) * .86, col, .15, "petal", region, aomin=.92, two=False)
    M.ball((cr, cr, cr * .8), (0, 0, .008), col=centre, seg=6, rings=2, aomin=.9, top=.5)
    M.xform(M.since(k), rot=(-tilt, 0, yaw * 1.7))
    M.xform(M.since(k), loc=(x + lx, y + ly, h))


def flower_daisy():
    M = Model("flower_daisy")
    for x, y, h in ((0, 0, .40), (.16, .08, .30), (-.13, .10, .26), (.03, -.15, .33)):
        _flower(M, x, y, h, 7, .155, .10, np.array([1, 1, 1.0]), YEL, x * 300, up=16, droop=8, cr=.045)
    for i in range(5):
        leaf(M, (0, 0, 0), i * 72, .24, .07, 50, 60, 2, STEMD, STEM, .2)
    return ship(M, "nature", .4, strength=.4)


def flower_tulip():
    M = Model("flower_tulip")
    for x, y, h in ((0, 0, .42), (.15, .05, .34), (-.10, .13, .36), (-.05, -.14, .30)):
        M.tube([(x, y, -.03), (x, y, h)], .015, STEM, 4)
        p = M.lathe([(0, 0), (.052, .02), (.068, .07), (.058, .13), (.040, .155)], (x, y, h - .01), col=(1, 1, 1), seg=8, region="shirt", aomin=.85)
        i = np.arange(len(p['v']))
        tip = p['v'][:, 2] > h + .13
        p['v'][tip & (i % 2 == 0), 2] += .045
        leaf(M, (x, y, 0), x * 900, .30, .07, 76, 40, 3, STEMD, STEM, .3)
    return ship(M, "nature", .4, strength=.4)


def flower_bell():
    """Lavender / bluebell spikes."""
    M = Model("flower_bell")
    rs = np.random.RandomState(3)
    for i in range(5):
        a, r = i * 1.26, .06 + rs.rand() * .13
        x, y, h = math.cos(a) * r, math.sin(a) * r, .34 + rs.rand() * .20
        M.tube([(x, y, -.03), (x * 1.3, y * 1.3, h)], .012, STEMD, 3)
        for q in range(3):
            zz = h - .17 + q * .075
            M.ball((.050 - q * .008, .050 - q * .008, .042), (x * (1 + .3 * zz / h), y * (1 + .3 * zz / h), zz), (0, 0, q * 40), (1, 1, 1), 5, 3, region="shirt", aomin=.85)
    for i in range(5):
        leaf(M, (0, 0, 0), i * 72 + 20, .28, .045, 70, 50, 3, STEMD, STEM, .2, "blade")
    return ship(M, "nature", .4, strength=.4)


def sunflower():
    M = Model("sunflower")
    M.tube([(0, 0, -.05), (.03, 0, .8), (0, .03, 1.62), (0, .10, 1.72)], [.034, .030, .026, .022], STEM, 5)
    for i, z in enumerate((.35, .62, .9, 1.15)):
        leaf(M, (0, 0, z), i * 137, .40, .26, 30, 70, 4, STEMD, STEM, .25)
    k = len(M.pieces)
    for ring, (n, L, off) in enumerate(((13, .26, 0), (13, .22, 14))):
        for i in range(n):
            leaf(M, (0, 0, .012 * ring), i * 360 / n + off, L + .06, .11, 8 + ring * 8, 14, 2, hexc("#f7a71b"), hexc("#ffd52e"), .15, "petal", aomin=.92, two=ring == 0)
    M.ball((.15, .15, .055), (0, 0, .02), col=hexc("#6b3f22"), seg=12, rings=5, aomin=.9)
    M.xform(M.since(k), rot=(-72, 0, 0))
    M.xform(M.since(k), loc=(0, .10, 1.72))
    return ship(M, "nature", .5, strength=.4)


def _mush(M, x, y, h, r, cap, dots=5, stem=hexc("#fbf0dc"), glow=0.0, tilt=0, seg=9):
    k = len(M.pieces)
    M.lathe([(r * .34, -.03), (r * .30, h * .3), (r * .22, h * .85), (r * .30, h)], (0, 0, 0), col=stem, seg=6, glow=glow * .4)
    M.lathe([(0, h * .92), (r * .82, h * .90), (r, h * .97), (r * .94, h + r * .26), (r * .58, h + r * .64), (0, h + r * .80)], (0, 0, 0), col=cap, seg=seg, glow=glow)
    rs = np.random.RandomState(int(abs(x) * 100 + r * 1000))
    for i in range(dots):
        a = i * 2.4 + rs.rand()
        q = .30 + .42 * ((i * .37) % 1)
        zz = h + r * (.80 - .62 * q * q - .05)
        s = r * (.17 - .05 * q)
        M.ball((s, s, s * .5), (math.cos(a) * r * q, math.sin(a) * r * q, zz), (math.sin(a) * -40 * q, math.cos(a) * 40 * q, 0), WHT, 6, 2, glow=glow, top=.5)
    M.xform(M.since(k), rot=(tilt, tilt * .6, 0))
    M.xform(M.since(k), loc=(x, y, 0))


def mushroom_red():
    M = Model("mushroom_red")
    _mush(M, 0, 0, .30, .23, hexc("#f0433f"), 7)
    _mush(M, .25, .10, .18, .14, hexc("#f0433f"), 5, tilt=-9)
    _mush(M, -.18, .17, .13, .11, hexc("#f0433f"), 4, tilt=8)
    return ship(M, "nature", .4, strength=.7)


def mushroom_brown():
    M = Model("mushroom_brown")
    for x, y, h, r in ((0, 0, .16, .13), (.15, .05, .11, .10), (-.12, .09, .12, .09), (.03, -.14, .09, .085), (-.10, -.10, .07, .07)):
        _mush(M, x, y, h, r, hexc("#d08a4a"), 0, tilt=x * 40, seg=7)
    return ship(M, "nature", .4, strength=.7)


def mushroom_glow():
    """Night-glowing giants for the spooky woods."""
    M = Model("mushroom_glow")
    T = hexc("#45e0d0")
    _mush(M, 0, 0, .85, .46, T, 8, hexc("#c8fff4"), .75)
    _mush(M, .48, .18, .48, .28, T, 5, hexc("#c8fff4"), .75, -8)
    _mush(M, -.38, .28, .32, .20, T, 4, hexc("#c8fff4"), .75, 7)
    return ship(M, "nature", .6, strength=.6)


def lily():
    M = Model("lily")
    for x, y, r, a0 in ((0, 0, .42, 0), (.62, .28, .30, 2), (-.38, .52, .26, 4)):
        V, F = [(x, y, .035)], []
        n = 13
        for i in range(n + 1):
            a = a0 + .30 + i * (2 * math.pi - .60) / n
            V.append((x + math.cos(a) * r, y + math.sin(a) * r, .05))
        F = [(0, 1 + i, 2 + i) for i in range(n)]
        M.add(V, F, hexc("#5fb84c"), n=np.tile([0, 0, 1.0], (len(V), 1)), aomin=1)
    k = len(M.pieces)
    for ring in range(2):
        for i in range(7):
            leaf(M, (0, 0, 0), i * 51.4 + ring * 25, .19 - ring * .03, .09, 34 + ring * 26, 6, 3, (1, .80, .90), (1, 1, 1), .3, "petal", "shirt", aomin=.95)
    M.ball(.035, (0, 0, .03), col=YEL, seg=6, rings=4)
    M.xform(M.since(k), loc=(.05, -.05, .05))
    return ship(M, "nature", .4, strength=.3, floor=None)


def seaweed():
    M = Model("seaweed")
    rs = np.random.RandomState(6)
    for i in range(6):
        leaf(M, ((rs.rand() - .5) * .3, (rs.rand() - .5) * .3, .01), rs.rand() * 360, .5 + rs.rand() * .4, .09, 24, 30, 5, hexc("#3f7a4f"), hexc("#77a84f"), .1, "blade", twist=60)
    return ship(M, "nature", .3, strength=.4)


# --------------------------------------------------------------------- rocks and wood
def _rock(name, half_size, seed, cuts, res, ratio, moss=.0, col=RK, sink=.2, collide=True, tilt=0):
    M = Model(name)
    rs = np.random.RandomState(seed)
    hx, hy, hz = half_size
    s = ell((0, 0, hz * (1 - sink)), (hx * 1.12, hy * 1.12, hz * 1.12))
    for i in range(cuts):
        n = rs.normal(size=3)
        n[2] = n[2] * .7 + .15
        n /= np.linalg.norm(n)
        ext = math.sqrt((hx * n[0]) ** 2 + (hy * n[1]) ** 2 + (hz * n[2]) ** 2)
        d = ext * (.70 + rs.rand() * .24)
        c = np.array([0, 0, hz * (1 - sink)])
        s = s.cut(S(lambda p, n=n, d=d, c=c: (p - c) @ n - d), .05 * max(hx, hz))

    def pt(v, n, c):
        t = np.clip(n[:, 2] * .5 + .5, 0, 1)[:, None]
        o = RKD * (1 - t) + RKL * t
        o = o * .55 + np.asarray(col) * .45
        w = np.sin(v[:, 0] * 2.1 / hx + seed) * np.sin(v[:, 1] * 2.6 / hy)
        if moss:
            m = np.clip((n[:, 2] - (1 - moss) + w * .18) * 9, 0, 1)[:, None]
            o = o * (1 - m) + MOSS * m
        return o
    M.clay(s, (-hx * 1.25, -hy * 1.25, -hz * .5), (hx * 1.25, hy * 1.25, hz * 2.2), res, (1, 1, 1), ratio, paint=pt)
    if collide:
        k = 12
        V = [(math.cos(a) * hx * .92 * q, math.sin(a) * hy * .92 * q, z) for q, z in ((.9, -.1), (1.0, hz * .7), (.62, hz * (1.75 - sink))) for a in np.linspace(0, 2 * math.pi, k, endpoint=False)]
        F = [tuple(range(k))[::-1], tuple(range(2 * k, 3 * k))] + [(r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i) for r in range(2) for i in range(k)]
        M.collide_mesh(V, F)
    return M


def rock_a():
    return ship(_rock("rock_a", (1.5, 1.25, 1.05), 3, 13, .17, .20, .28), "nature", 1.0, strength=.8)


def rock_b():
    return ship(_rock("rock_b", (.85, .70, .52), 8, 11, .10, .20, .0), "nature", .7, strength=.8)


def rock_c():
    """Tall mossy boulder pair."""
    M = _rock("rock_c", (1.1, 1.0, 1.75), 15, 14, .19, .22, .30)
    M2 = _rock("_t", (.75, .65, .60), 31, 11, .12, .22, .22)
    M.pieces += M.xform(M2.pieces, loc=(1.25, .5, 0))
    return ship(M, "nature", 1.0, strength=.8)


def rock_d():
    """Flat slab."""
    return ship(_rock("rock_d", (1.7, 1.2, .42), 41, 12, .14, .20, .22), "nature", .8, strength=.8)


def pebbles():
    M = Model("pebbles")
    rs = np.random.RandomState(12)
    for i in range(9):
        a, r, s = rs.rand() * 6.28, .1 + rs.rand() * .5, .05 + rs.rand() * .10
        M.ball((s * 1.2, s, s * .7), (math.cos(a) * r, math.sin(a) * r, s * .25), (0, 0, rs.rand() * 180), jitter(rs, [RK, RKL, RKD][i % 3], .08), 6, 4)
    return ship(M, "nature", .4, strength=.6)


def stump():
    M = Model("stump")
    M.lathe([(.62, -.2), (.50, .02), (.40, .20), (.37, .48), (.36, .50), (.30, .50), (.29, .485), (0, .485)], col=BARK, seg=12, paint=lambda v, n, c: np.where((v[:, 2:3] > .47) & (n[:, 2:3] > .4), hexc("#eec48a"), bark(-.1, .5)(v, n, c)))
    for r in (.10, .19):
        M.lathe([(r, .487), (r + .022, .494), (r + .044, .487)], col=hexc("#c98f52"), seg=12)
    for a in (10, 100, 200, 285):
        r = math.radians(a)
        M.tube([(.34 * math.cos(r), .34 * math.sin(r), .20), (.60 * math.cos(r), .60 * math.sin(r), .03), (.88 * math.cos(r), .88 * math.sin(r), -.10)], [.13, .11, .04], BARKD, 6)
    _mush(M, .42, .22, .10, .08, hexc("#d08a4a"), 0)
    _mush(M, .50, .12, .07, .06, hexc("#d08a4a"), 0)
    M.collide((.85, .85, .5), (0, 0, .25))
    return ship(M, "nature", .6, strength=.8)


def log():
    M = Model("log")
    rs = np.random.RandomState(2)
    L = 2.7
    M.lathe([(0, -L / 2 + .02), (.17, -L / 2 + .02), (.19, -L / 2), (.27, -L / 2), (.30, -L / 2 + .05), (.29, 0), (.31, L / 2 - .05), (.28, L / 2), (.20, L / 2), (.18, L / 2 - .02), (0, L / 2 - .02)], (0, 0, .25), (0, 90, 0), seg=11,
            paint=lambda v, n, c: np.where(np.abs(n[:, 0:1]) > .6, hexc("#eec48a"), np.where(n[:, 2:3] > .55 + .25 * np.sin(v[:, 0:1] * 3), MOSS, bark(0, .5)(v, n, c))))
    M.tube([(.5, .1, .45), (.62, .22, .72)], [.09, .05], BARK, 6)
    M.tube([(-.55, -.1, .42), (-.80, -.25, .66), (-.86, -.28, .82)], [.08, .06, .03], BARK, 6)
    _mush(M, -.15, .20, .10, .08, hexc("#f0433f"), 4)
    M.xform(M.pieces[-6:], loc=(0, 0, .42))
    M.collide((2.7, .56, .52), (0, 0, .26))
    return ship(M, "nature", .6, strength=.8)


def driftwood():
    M = Model("driftwood")
    C = hexc("#d8cbb8")
    M.tube([(-1.2, 0, .06), (-.5, .12, .14), (.2, .02, .16), (.9, -.12, .24), (1.3, -.08, .42)], [.05, .12, .14, .10, .04], C, 7)
    M.tube([(.1, .02, .18), (.35, .34, .30), (.42, .58, .48)], [.09, .06, .02], C * .94, 6)
    M.tube([(-.4, .1, .14), (-.62, -.22, .20), (-.95, -.40, .22)], [.08, .05, .02], C * .94, 6)
    return ship(M, "nature", .5, strength=.7)


def shells():
    M = Model("shells")
    rs = np.random.RandomState(7)
    for x, y, c, a in ((0, 0, "#ffb8a0", 20), (.42, .22, "#fff0d8", 130), (-.30, .34, "#ffd0dc", 240)):
        k = len(M.pieces)
        V, F = [(0, -.02, .01)], []
        n = 9
        for i in range(n):
            t = math.radians(20 + 140 * i / (n - 1))
            V.append((math.cos(t) * .15, math.sin(t) * .15, .02 + (.022 if i % 2 else 0)))
            V.append((math.cos(t) * .09, math.sin(t) * .09, .06 + (.015 if i % 2 else 0)))
        for i in range(n - 1):
            o = 1 + i * 2
            F += [(0, o + 3, o + 1), (o + 1, o + 3, o + 2, o)]
        F = [f if np.cross(np.subtract(V[f[1]], V[f[0]]), np.subtract(V[f[2]], V[f[0]]))[2] > 0 else f[::-1] for f in F]
        M.add(V, F, hexc(c), aomin=.9)
        M.xform(M.since(k), rot=(0, 0, a))
        M.xform(M.since(k), loc=(x, y, 0))
    k = len(M.pieces)       # starfish
    V, F = [(0, 0, .06)], []
    for i in range(10):
        a, r = i * math.pi / 5, .20 if i % 2 == 0 else .075
        V.append((math.cos(a) * r, math.sin(a) * r, .015 if i % 2 == 0 else .025))
    F = [(0, 1 + i, 1 + (i + 1) % 10) for i in range(10)]
    M.add(V, F, hexc("#ff8a4a"), aomin=.9)
    M.xform(M.since(k), loc=(.18, .58, 0))
    return ship(M, "nature", .3, strength=.4)


def _cloud(name, balls, seed):
    M = Model(name)
    s = None
    for x, y, z, r in balls:
        b = ell((x, y, z), (r, r * .8, r * .82))
        s = b if s is None else s.u(b, .7)
    s = s.cut(half(2, -.1, -1), .9)
    B = np.array(balls)
    lo, hi = (B[:, :3] - B[:, 3:]).min(0) - .5, (B[:, :3] + B[:, 3:]).max(0) + .5
    lo[2] = -1.0
    M.clay(s, lo, hi, .42, (1, 1, 1), .22, paint=lambda v, n, c: mix(hexc("#b9c8ee"), (1, 1, 1), np.clip(n[:, 2:3] * .6 + .55, 0, 1)))
    c = collection(M.name)
    M.build(ao=False, col=c)
    export(c, "nature/" + name)


def cloud_a():
    _cloud("cloud_a", [(0, 0, 1.6, 3.0), (3.0, .4, 1.0, 2.2), (-3.1, -.2, 1.0, 2.3), (1.4, -.8, 2.6, 2.0), (-5.0, .2, .6, 1.4), (5.0, 0, .6, 1.4)], 1)


def cloud_b():
    _cloud("cloud_b", [(-1.6, 0, 1.4, 2.4), (1.5, .4, 1.8, 2.8), (4.0, -.2, .9, 1.9), (-4.0, .2, .7, 1.7)], 2)


def cloud_c():
    _cloud("cloud_c", [(0, 0, 1.0, 2.0), (2.2, .3, .8, 1.5), (-2.0, 0, .6, 1.4)], 3)


# ------------------------------------------------------------------------------- crops
def corn():
    M = Model("corn")
    M.tube([(0, 0, -.05), (.03, 0, 1.0), (0, 0, 2.05)], [.045, .038, .022], hexc("#7fae45"), 5)
    for i in range(8):
        leaf(M, (0, 0, .25 + i * .20), i * 137.5, .85, .14, 58, 112, 4, hexc("#4f9440"), hexc("#94c94e"), .3, "leaf")
    for z, a in ((1.05, 40), (1.32, 200)):
        r = math.radians(a)
        M.ball((.055, .055, .15), (math.sin(r) * .09, math.cos(r) * .09, z), (-22 * math.cos(r), 22 * math.sin(r), 0), hexc("#ffd23f"), 6, 4)
        leaf(M, (math.sin(r) * .05, math.cos(r) * .05, z - .14), a, .24, .12, 78, 10, 3, STEMD, STEM, .4)
    for i in range(4):
        leaf(M, (0, 0, 2.0), i * 90 + 20, .30, .04, 72, 40, 2, hexc("#d9b45a"), hexc("#efd58a"), .1, "blade")
    return ship(M, "nature", .5, strength=.4)


def pumpkin():
    M = Model("pumpkin")
    O = hexc("#ff8a26")
    V, F = [], []
    seg, rings = 20, 6
    prof = [(math.sin(math.pi * (.06 + .88 * i / rings)), math.cos(math.pi * (.06 + .88 * i / rings))) for i in range(rings + 1)]
    for r, z in prof:
        for s in range(seg):
            a = 2 * math.pi * s / seg
            g = 1 - .13 * (1 if s % 4 == 0 else 0)
            V.append((math.cos(a) * r * .36 * g, math.sin(a) * r * .36 * g, .25 + z * .26 * (1 - .12 * r)))
    for i in range(rings):
        for s in range(seg):
            s2 = (s + 1) % seg
            F.append((i * seg + s, (i + 1) * seg + s, (i + 1) * seg + s2, i * seg + s2))
    b = len(V)
    V += [(0, 0, .25 + .25), (0, 0, 0)]
    for s in range(seg):
        F.append((b, s, (s + 1) % seg))
    M.add(V, F, O, paint=lambda v, n, c: c * (1 - .20 * (np.hypot(v[:, 0:1], v[:, 1:2]) < .30) * (np.abs(n[:, 2:3]) < .7)))
    M.tube([(0, 0, .46), (.02, 0, .56), (.09, .02, .63)], [.05, .035, .04], hexc("#6f8f3a"), 6)
    leaf(M, (.02, 0, .48), 200, .30, .24, 20, 50, 4, STEMD, STEM, .2)
    leaf(M, (.02, 0, .10), 90, .55, .30, 10, 20, 4, STEMD, STEM, .2)
    return ship(M, "nature", .5, strength=.6)


def cabbage():
    M = Model("cabbage")
    M.ball((.15, .15, .14), (0, 0, .13), col=hexc("#b9e07a"), seg=9, rings=6)
    for i in range(8):
        leaf(M, (0, 0, .02), i * 45 + (i % 2) * 8, .30, .27, 62 if i % 2 else 38, 40, 4, hexc("#5fa64a"), hexc("#a8d86a"), .35, "leaf", start=.1)
    return ship(M, "nature", .4, strength=.6)


TREES = [tree_round_a, tree_round_b, tree_small, tree_birch, tree_pine_a, tree_pine_b, tree_pine_c, palm_a, palm_b, palm_c, banana, tree_dead_a, tree_dead_b]
BUSHES = [bush_a, bush_b, bush_c, hedge]
PLANTS = [fern, grass_tall, grass_clump, reeds, wheat, flower_daisy, flower_tulip, flower_bell, sunflower, mushroom_red, mushroom_brown, mushroom_glow, lily, seaweed, corn, pumpkin, cabbage]
ROCKS = [rock_a, rock_b, rock_c, rock_d, pebbles, stump, log, driftwood, shells, cloud_a, cloud_b, cloud_c]
ALL = TREES + BUSHES + PLANTS + ROCKS
