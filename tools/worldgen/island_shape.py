# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Terrain: coastline, hills, volcano, lake, roads and ground paint."""
import numpy as np
from scipy import ndimage as ndi
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree

HALF, N = 256, 513                       # 512 m world, 1 m working grid
ax = np.linspace(-HALF, HALF, N)
X, Z = np.meshgrid(ax, ax)               # arrays are [z][x]


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(sigma, seed, shape=(N, N)):
    n = ndi.gaussian_filter(np.random.default_rng(seed).normal(size=shape), sigma, mode="wrap")
    return np.clip(n / n.std() / 2.2, -1.3, 1.3)


def polar(points):
    a = sorted(points.items())
    d = [p[0] for p in a] + [a[0][0] + 360]
    v = [p[1] for p in a] + [a[0][1]]
    return CubicSpline(d, v, bc_type="periodic")


# angle = degrees(atan2(z, x)): 0 east, 90 south, 180 west, 270 north
COAST = polar({0: 155, 12: 158, 24: 172, 40: 178, 56: 168, 70: 150, 82: 152, 92: 158, 104: 150, 116: 154, 130: 176, 142: 178, 154: 160, 166: 148,
               180: 152, 192: 168, 205: 180, 218: 178, 232: 160, 246: 158, 258: 172, 272: 176, 286: 170, 298: 158, 310: 164, 322: 190, 330: 186, 340: 160, 350: 154})
CLIFF = polar({0: 0, 20: 0, 60: 0, 90: 0, 135: 0, 160: .15, 180: .55, 200: .7, 215: .35, 235: .8, 255: 1, 285: 1, 320: 1, 335: .9, 350: .15})

HOME = (0.0, 88.5)
VOLC = (-10.0, -112.0)
LAKE = (60.0, -50.0, 26.0, 19.0)

# name: (x, z, half_x, half_z, height, falloff)
PADS = dict(
    home=(0, 88.5, 28, 26.5, 4.0, 14), town=(8, 1, 46, 38, 6.0, 18), gas=(-50, 13, 15, 13, 6.0, 12), farm=(96, 37, 35, 28, 5.2, 14),
    grave=(-84, -50, 22, 20, 9.5, 14), camp=(-98, 66, 13, 12, 6.0, 12), army=(-128, -82, 21, 19, 6.2, 12), harbour=(140, 8, 13, 24, 2.0, 12),
    light=(142, -105, 11, 11, 13.5, 12), ruins=(98, 101, 15, 14, 5.0, 14), moai=(42, -98, 13, 10, 12.0, 16), ufo=(-118, 6, 11, 11, 7.6, 9))

ROADS = [   # (points, width, paved)
    ([(-1.5, 64), (-1.5, 58), (4, 50), (8, 40), (8, 20), (8, 0)], 5.0, 0),
    ([(8, 40), (8, 20), (8, 0), (8, -20), (8, -36)], 5.6, 1),
    ([(-36, 0), (-20, 0), (8, 0), (30, 0), (50, 0)], 5.6, 1),
    ([(-36, 0), (-42, 1), (-50, 3), (-62, 8), (-74, 24), (-84, 44), (-92, 58)], 4.4, 0),
    ([(50, 0), (62, 4), (74, 14), (84, 24), (96, 30)], 4.6, 0),
    ([(96, 30), (112, 26), (126, 14), (140, 8)], 4.6, 0),
    ([(8, -36), (14, -48), (24, -66), (34, -84), (42, -95)], 3.4, 0),
    ([(34, -84), (56, -82), (76, -80), (92, -78), (104, -84), (118, -92), (130, -99), (140, -104)], 3.6, 0),
    ([(-36, 0), (-46, -12), (-58, -28), (-70, -38), (-80, -44)], 3.8, 0),
    ([(-84, -50), (-98, -60), (-112, -70), (-124, -79)], 3.4, 0),
    ([(-92, 58), (-100, 74), (-108, 92), (-112, 108)], 3.0, 0),
    ([(-1.5, 112), (-2, 122), (0, 134)], 2.8, 0),
    ([(27, 90), (44, 94), (62, 98), (80, 100), (96, 101)], 3.2, 0),
    ([(96, 101), (106, 86), (104, 68), (98, 54)], 3.0, 0),
    ([(-74, 24), (-90, 16), (-106, 9), (-116, 6)], 2.6, 0),
]
STREAM = [(76, -62), (86, -74), (97, -92), (104, -112), (112, -134), (120, -152)]


ISLETS = [(-52, 196, 13, 1.4, 1), (-74, 204, 6, .8, 1), (196, 92, 15, 2.2, 1), (206, 72, 6, 5, .6), (-206, 20, 9, 11, .55), (-198, 36, 5, 6, .5),
          (62, -205, 8, 12, .5), (78, -200, 5, 7, .5), (-90, -200, 7, 9, .5), (150, 176, 10, 1.5, 1)]


def curve(pts, step=.5):
    p = np.array(pts, float)
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
    t = np.arange(0, d[-1], step)
    if len(p) == 2:
        return np.c_[np.interp(t, d, p[:, 0]), np.interp(t, d, p[:, 1])]
    return np.c_[CubicSpline(d, p[:, 0], bc_type="natural")(t), CubicSpline(d, p[:, 1], bc_type="natural")(t)]


ROAD_CURVES = [(curve(p), w, pv) for p, w, pv in ROADS]
STREAM_C = curve(STREAM)


def rect_d(x, z, cx, cz, hx, hz):
    return np.hypot(np.maximum(np.abs(x - cx) - hx, 0), np.maximum(np.abs(z - cz) - hz, 0))


def build_height():
    r, a = np.hypot(X, Z), np.degrees(np.arctan2(Z, X)) % 360
    inside = r < COAST(a) + 7.0 * noise(12, 1) + 3.0 * noise(4.5, 2)
    lab, k = ndi.label(inside)
    inside = lab == lab[N // 2, N // 2]
    sd = ndi.distance_transform_edt(inside) - ndi.distance_transform_edt(~inside)
    sd = ndi.gaussian_filter(sd, 1.2)
    c = np.clip(CLIFF(a), 0, 1)
    beach = np.where(sd < 0, np.maximum(sd * .11, -7), 2.3 * (1 - np.exp(-np.maximum(sd, 0) / 12)))
    cliff = -2.6 + 10.0 * ss(-1.5, 5.5, sd + 1.5 * noise(3, 3)) + np.where(sd < -1.5, np.maximum((sd + 1.5) * .12, -5), 0)
    h = beach * (1 - c) + cliff * c
    inl = ss(16, 62, sd)
    h += inl * (2.4 + 3.4 * noise(26, 4) + 1.5 * noise(11, 5)) + ss(8, 30, sd) * .35 * noise(4, 6)
    # volcano
    dx, dz = X - VOLC[0], Z - VOLC[1]
    ang = np.arctan2(dz, dx)
    rr = np.hypot(dx, dz) * (1 + .075 * np.sin(5 * ang + .6) + .045 * np.sin(11 * ang + 2)) + 1.6 * noise(5, 8)
    hv = 62 * np.clip(1 - rr / 68, 0, 1) ** 1.95
    rim = 62 * (1 - 10.5 / 68) ** 1.95
    hv = np.where(rr < 10.5, rim - 7.5 * ss(9.5, 4.0, rr), hv)
    h += hv
    # little islands offshore, just for the view
    for cx, cz, rad, top, rough in ISLETS:
        q = np.hypot(X - cx, Z - cz) * (1 + .12 * noise(6, 31)) / rad
        h = np.maximum(h, np.where(q < 1.5, (top * np.clip(1 - q, 0, 1) ** rough + 2.0 * (1 - q)) , -99))
    # lake basin
    e = np.hypot((X - LAKE[0]) / LAKE[2], (Z - LAKE[1]) / LAKE[3]) + .07 * noise(7, 9)
    w = ss(1.8, 1.02, e)
    h = h * (1 - w) + .45 * w
    h -= 3.1 * ss(1.08, .62, e)
    for cx, cz, hx, hz, ph, fo in PADS.values():
        d = rect_d(X, Z, cx, cz, hx, hz)
        w = 1 - ss(0, fo, d)
        h = h * (1 - w) + ph * w
    # roads: level the ground across the track
    P = np.c_[X.ravel(), Z.ravel()]
    for c_, wd, _ in ROAD_CURVES:
        hh = ndi.map_coordinates(h, [(c_[:, 1] + HALF), (c_[:, 0] + HALF)], order=1)
        hh = np.maximum(ndi.gaussian_filter1d(hh, 14, mode="nearest"), .9)
        d, i = cKDTree(c_).query(P, distance_upper_bound=wd / 2 + 6)
        ok = np.isfinite(d)
        w = np.zeros(len(P))
        w[ok] = 1 - ss(wd / 2 + .4, wd / 2 + 5.5, d[ok])
        t = np.zeros(len(P))
        t[ok] = hh[i[ok]]
        w, t = w.reshape(N, N), t.reshape(N, N)
        h = h * (1 - w) + t * w
    d, _ = cKDTree(STREAM_C).query(P)
    d = d.reshape(N, N)
    w = ss(6.0, 1.7, d)
    h = np.where(d < 6.0, h * (1 - w) + np.minimum(h, -.9) * w, h)
    # keep pads perfectly level, soften everything else a touch
    s = ndi.gaussian_filter(h, .8)
    keep = np.zeros((N, N), bool)
    for n in ("home", "town", "gas", "harbour"):
        cx, cz, hx, hz = PADS[n][:4]
        keep |= rect_d(X, Z, cx, cz, hx, hz) <= 0
    h = np.where(keep, h, s)
    return h, sd, c, e, d


def paint(h2):
    """1024x1024 ground paint: R dirt, G paving, B crop soil, A dark ground."""
    M = 1024
    a2 = (np.arange(M) + .5) / 2 - HALF
    x, z = np.meshgrid(a2, a2)
    P = np.c_[x.ravel(), z.ravel()]
    wob = .55 * noise(5, 21, (M, M)) + .3 * noise(2, 22, (M, M))
    R, G, B, A = (np.zeros((M, M)) for _ in range(4))
    for c_, wd, pv in ROAD_CURVES:
        d, _ = cKDTree(c_).query(P, distance_upper_bound=wd)
        d = np.where(np.isfinite(d), d, 99).reshape(M, M)
        v = 1 - ss(wd / 2 - .5, wd / 2 + .3, d + (wob if not pv else 0))
        if pv:
            G = np.maximum(G, v)
        else:
            R = np.maximum(R, v)
    disc = lambda cx, cz, r, k=1.0: 1 - ss(r - 1.2, r + .6, np.hypot(x - cx, z - cz) + wob * k * 1.8)
    rect = lambda cx, cz, hx, hz, k=1.0: 1 - ss(-.3, .5, rect_d(x, z, cx, cz, hx, hz) + wob * k)
    G = np.maximum(G, disc(8, 0, 12.5, 0))
    G = np.maximum(G, rect(-50, 13, 11, 9, 0))
    G = np.maximum(G, rect(140, 8, 10, 22, 0))
    for d_ in (disc(-1.5, 66, 3.4), disc(96, 32, 9), disc(80, 31, 8), disc(-98, 66, 9), disc(-128, -82, 14), disc(98, 101, 9), disc(42, -98, 8), disc(142, -105, 8),
               disc(-22, 32, 6), disc(1.5, 97, 3), disc(-112, 112, 5), disc(-84, -40, 5), disc(-9, 24, 3), disc(108, 52, 5)):
        R = np.maximum(R, d_)
    B = np.maximum(B, rect(112, 47, 11, 7.5, .3))
    B = np.maximum(B, rect(83, 53, 9, 7, .3))
    B = np.maximum(B, rect(116, 28.5, 0, 0, 0) * 0)
    A = np.maximum(A, disc(-84, -50, 21, 2) * .9)
    A = np.maximum(A, disc(-118, 6, 9))
    A = np.maximum(A, disc(-146, -58, 6))
    vd = np.hypot(x - VOLC[0], z - VOLC[1])
    hh = ndi.zoom(h2, M / h2.shape[0], order=1)
    A = np.maximum(A, ss(17, 24, hh + 5 * wob) * (vd < 75))
    R *= 1 - G
    A *= 1 - np.maximum(R, G)
    return np.stack([R, G, B, A], -1)
