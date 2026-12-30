# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Hand-placed landmarks and props plus procedural foliage. All angles in degrees about +Y;
models face -Z (north) at 0, west at 90, south at 180, east at -90."""
import json, math, os
from collections import defaultdict
import numpy as np
from scipy.spatial import cKDTree
import island_shape as S
from island_shape import ss, noise, X, Z, HALF, N

AABB = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "aabb.json")))
rng = np.random.default_rng(42)
R = lambda a, b: float(rng.uniform(a, b))
CARS = ["#e5483f", "#4f8fdc", "#ffc93a", "#58b04a", "#ff8a26", "#7a4fb5", "#f4efe2", "#38b6a6"]
WALLS = ["#ffe2a8", "#bfe3f2", "#ffd0c2", "#d6efc4", "#e9d6f5", "#fff1d6"]
ROOFS = ["#d9534a", "#4f7fc4", "#5a9a6a", "#8a5fb0", "#d98a3a", "#3f9aa0"]
CONT = ["#d9534a", "#3f8fc4", "#4fa86a", "#e0a030"]


class Layout:
    def __init__(s, h):
        s.h = h
        s.static, s.yard = [], []
        s.multi = defaultdict(list)
        s.mark = defaultdict(list)
        s.foot = []                  # (x, z, hx, hz, rot) of everything solid, keeps foliage out
        s.fr = (0.0, 0.0, 0.0)       # current local frame

    def y(s, x, z):
        i, j = np.clip(x + HALF, 0, N - 1.001), np.clip(z + HALF, 0, N - 1.001)
        a, b = int(i), int(j)
        u, v = i - a, j - b
        H = s.h
        return float((H[b, a] * (1 - u) + H[b, a + 1] * u) * (1 - v) + (H[b + 1, a] * (1 - u) + H[b + 1, a + 1] * u) * v)

    def at(s, x, z, rot=0):
        s.fr = (x, z, rot)
        return s

    def w(s, lx, lz, rot=0):
        x, z, r = s.fr
        a = math.radians(r)
        return x + lx * math.cos(a) + lz * math.sin(a), z - lx * math.sin(a) + lz * math.cos(a), rot + r

    def put(s, a, lx, lz, rot=0, sc=1.0, dy=0.0, y=None, shirt=None, hair=None, foot=True, pad=.25):
        a = a if "/" in a else "props/" + a
        x, z, r = s.w(lx, lz, rot)
        b = AABB[a]
        hx, hz = (b[3] - b[0]) / 2 * sc, (b[5] - b[2]) / 2 * sc
        cx, cz = (b[3] + b[0]) / 2 * sc, (b[5] + b[2]) / 2 * sc
        t = math.radians(r)
        wx, wz = x + cx * math.cos(t) + cz * math.sin(t), z - cx * math.sin(t) + cz * math.cos(t)
        if y is None:
            if max(hx, hz) > 1.2:       # sit on the lowest corner so nothing floats
                q = [(wx + i * hx * .8 * math.cos(t) + j * hz * .8 * math.sin(t), wz - i * hx * .8 * math.sin(t) + j * hz * .8 * math.cos(t)) for i in (-1, 1) for j in (-1, 1)]
                y = min(s.y(*p) for p in q + [(x, z)])
            else:
                y = s.y(x, z)
        s.static.append([a, round(x, 3), round(y + dy, 3), round(z, 3), round(r % 360, 2), round(sc, 3), shirt or "", hair or ""])
        if foot:
            s.foot.append((wx, wz, hx + pad, hz + pad, r))
        return x, y + dy, z

    def near(s, a, lx, lz, n, rad, sc=(.9, 1.1), **k):
        for _ in range(n):
            s.put(a, lx + R(-rad, rad), lz + R(-rad, rad), R(0, 360), R(*sc), **k)

    def light(s, x, y, z, col="#ffd68a", rng_=9.0, kind="lamp"):
        s.mark["lights"].append([round(x, 2), round(y, 2), round(z, 2), col, rng_, kind])

    def lamp(s, lx, lz, rot=0):
        x, y, z = s.put("lamp_post", lx, lz, rot, foot=False)
        r = math.radians(s.fr[2] + rot)
        s.light(x - math.sin(r) * .78, y + 3.3, z - math.cos(r) * .78, "#ffd890", 10.5)

    def loot(s, lx, lz, rot=0, kind="crate"):
        x, z, r = s.w(lx, lz, rot)
        s.mark["loot"].append([round(x, 2), round(s.y(x, z), 2), round(z, 2), round(r, 1), kind])
        s.foot.append((x, z, .8, .8, r))

    def vend(s, lx, lz, rot=0, sc=.85, y=None):
        x, z, r = s.w(lx, lz, rot)
        s.mark["vending"].append([round(x, 2), round(s.y(x, z) if y is None else y, 2), round(z, 2), round(r, 1), sc])
        s.foot.append((x, z, 1.1, .8, r))

    def text(s, t, lx, ly, lz, rot=0, size=64, col="#fff6d8", outline="#2d2840"):
        x, z, r = s.w(lx, lz, rot)
        s.mark["signs"].append([t, round(x, 2), round(ly, 2), round(z, 2), round(r, 1), size, col, outline])

    def fence(s, a, pts, L, gap_road=0.0, closed=False, dy=0.0):
        P = [s.w(*p)[:2] for p in pts]
        if closed:
            P.append(P[0])
        keep = s.fr
        s.fr = (0, 0, 0)
        for (x0, z0), (x1, z1) in zip(P[:-1], P[1:]):
            d = math.hypot(x1 - x0, z1 - z0)
            n = max(1, round(d / L))
            rot = -math.degrees(math.atan2(z1 - z0, x1 - x0))
            for i in range(n):
                t = (i + .5) / n
                x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
                if gap_road and road_dist(x, z) < gap_road:
                    continue
                s.put(a, x, z, rot, d / n / L, dy=dy, y=(s.y(x, z) + min(s.y(x - (x1 - x0) / d * L * .4, z - (z1 - z0) / d * L * .4), s.y(x + (x1 - x0) / d * L * .4, z + (z1 - z0) / d * L * .4))) / 2, pad=.1)
        s.fr = keep


_rt = cKDTree(np.concatenate([c for c, w, p in S.ROAD_CURVES]))
_rw = np.concatenate([np.full(len(c), w / 2) for c, w, p in S.ROAD_CURVES])


def road_dist(x, z):
    d, i = _rt.query([[x, z]], k=6)
    return float((d[0] - _rw[i[0]]).min())


def shore_z(L, x, h, z0=175, dz=-.25):
    """Walk inland from the sea and return the z where the ground reaches height h."""
    z = z0
    while L.y(x, z) < h:
        z += dz
    return z


# ============================================================================ places
def home(L):
    """An empty clearing. Building a house in the middle of it is the player's job."""
    L.at(*S.HOME)
    # yard things keep to the edges and get cleared away when something is built on top of them
    for a, x, z, r in (("mailbox", 1.7, -21.6, 0), ("gnome", -11.4, -13.5, 10), ("gnome", 10.6, -12.8, -20), ("gnome", 13.6, 4.6, 60), ("flamingo", -15.7, -14.9, 30), ("flamingo", -16.5, -14.0, -50), ("grill", 13.4, 9.0, -30), ("picnic_table", 16.0, 11.8, 20),
                       ("clothesline", -18.0, 7.5, 80), ("garden_bed", -17.0, -8.5, 0), ("garden_bed", -17.0, -11.2, 0), ("bird_bath", 13.6, -14.4, 0), ("dog_house", 17.0, 1.5, 70), ("swing_set", 18.0, -14.5, -25), ("slide", 20.6, -6.5, 60), ("bench", -13.0, 1.2, 90),
                       ("wheelbarrow", -14.3, -9.9, 40), ("crate", 12.6, -5.2, 12), ("barrel", 12.9, -6.6, 0), ("trash_can", 14.2, 2.9, 0), ("lounger", 16.4, 16.4, 200), ("parasol", 17.6, 17.0, 0), ("tires", -19.0, 13.0, 0)):
        wx, wz, wr = L.w(x, z, r)
        L.yard.append(["props/" + a, round(wx, 2), round(L.y(wx, wz), 2), round(wz, 2), wr])
    L.fence("picket_fence", [(-23.5, -24.6), (-5.6, -24.6)], 2)
    L.fence("picket_fence", [(2.8, -24.6), (23.5, -24.6)], 2)
    L.fence("nature/hedge", [(-26.2, -18), (-26.2, -2)], 2)
    L.fence("nature/hedge", [(26.2, -20), (26.2, -8)], 2)
    L.vend(-9.0, -22.7, 180, .72)
    L.lamp(-4.4, -25.6, 180)
    L.lamp(2.4, -25.6, 180)
    L.loot(-19, 17, 20)
    L.mark["zones"].append(["Home Sweet Home", 0, 88.5, 27])


def beach(L):
    L.at(0, 0)
    for i in range(7):       # torch-lit path to the sea
        z = 113 + i * 3.4
        for sd in (-1, 1):
            x, y, zz = L.put("tiki_torch", -1.6 + sd * 1.9, z, 0, foot=False)
            if i % 2 == 0:
                L.light(x, y + 2.1, zz, "#ff9a4a", 6.5, "fire")
            L.mark["fires"].append([round(x, 2), round(y + 1.95, 2), round(zz, 2), .22])
    L.put("tiki", -6.5, 135.5, 170)
    L.put("tiki", 3.4, 135.5, 190)
    pal = ["#ff6f61", "#38b6a6", "#ffc93a", "#4f8fdc", "#ff8fc0", "#7a4fb5"]
    k = 0
    for x in (-62, -49, -37, -27, -14, 12, 24, 47, 60, 74, 86):
        z = shore_z(L, x, 1.05)
        c = pal[k % 6]
        k += 1
        L.put("parasol", x, z, R(0, 360), shirt=c)
        L.put("lounger", x - 1.0, z + .4, 180 + R(-14, 14), shirt=c)
        if k % 2:
            L.put("lounger", x + 1.1, z + .3, 180 + R(-14, 14), shirt=pal[(k + 2) % 6])
        L.put(["cooler", "beach_ball", "sandcastle", "crate_small"][k % 4], x + R(1.8, 2.8), z + R(-1.8, 1.2), R(0, 360))
    for i, x in enumerate((-20.6, -19.2, -17.8)):
        L.put("surfboard", x, shore_z(L, x, 1.35), R(-14, 14), shirt=pal[(i * 2 + 1) % 6])
    z = shore_z(L, 33, 1.1)
    L.put("lifeguard", 33, z, 180)
    L.put("lifeguard", -56, shore_z(L, -56, 1.2) - 1, 170)
    z = shore_z(L, 41, .6)
    for i in range(7):       # swimming jetty
        L.put("dock", 41, z + 1 + i * 4.0, 0, y=.95)
    L.put("rowboat", 43.6, z + 13, 12, y=-.12, shirt="#4f8fdc")
    L.put("bench", 41.9, z + 24.4, 90, y=.95)
    L.put("cooler", 40.0, z + 23, 30, y=.95)
    L.put("rowboat", -30, shore_z(L, -30, .5), 200, shirt="#ff8a26")
    L.put("rowboat", 66, shore_z(L, 66, .45), 150, shirt="#38b6a6")
    x, z = 14, shore_z(L, 14, 1.5) - 1
    L.put("campfire", x, z)
    L.mark["fires"].append([x, round(L.y(x, z) + .15, 2), z, .6])
    L.light(x, L.y(x, z) + 1, z, "#ff9a4a", 9, "fire")
    for a in (30, 150, 270):
        L.put("nature/log", x + math.sin(math.radians(a)) * 2.4, z + math.cos(math.radians(a)) * 2.4, a, .75)
    for x, z in ((-24, 176), (18, 180), (70, 168), (110, 158), (170, 40), (172, -30), (-140, 150), (-90, 160), (-170, 60)):
        L.put("buoy", x, z, R(0, 360), y=-.05, foot=False)
    L.put("ice_van", -20, 117.5, 200)
    L.put("picnic_table", -26, 119, 20)
    L.put("trash_can", -16.8, 119.4)
    L.put("signpost", 2.6, 116.5, 200)
    L.loot(50, shore_z(L, 50, 1.6), 200)
    L.loot(-44, shore_z(L, -44, 1.5), 160)
    L.mark["zones"].append(["Sunburn Beach", 0, 138, 60])


def town(L):
    L.at(8, 0)
    L.put("fountain", 0, 0)
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        L.put("bench", math.sin(r) * 6.4, math.cos(r) * 6.4, a)
        L.lamp(math.sin(r) * 9.6, math.cos(r) * 9.6, a)
        L.put("nature/hedge", math.sin(r + .32) * 9.6, math.cos(r + .32) * 9.6, a + 18, .8)
        L.put("nature/hedge", math.sin(r - .32) * 9.6, math.cos(r - .32) * 9.6, a - 18, .8)
    L.at(0, 0)
    H = [   # model, x, z, facing
        ("buildings/clocktower", -8.5, -14.5, 180), ("buildings/burger", 25, -12.5, 180), ("buildings/gunshop", 26, 12.5, 0), ("buildings/house_a", -22, -13.5, 180), ("buildings/house_b", -10, 14.5, 0),
        ("buildings/house_a", -25.5, 14.0, 0), ("buildings/house_b", 42, -13.5, 180), ("buildings/house_a", 43, 14.0, 0), ("buildings/house_b", 21.5, -31, 90), ("buildings/house_a", -5.5, -33, -90), ("buildings/house_a", 21, 33, 90), ("buildings/house_b", -7.5, 35, -90)]
    for i, (a, x, z, r) in enumerate(H):
        L.put(a, x, z, r, shirt=WALLS[i % 6] if "house" in a or "clock" in a else None, hair=ROOFS[(i * 5 + 1) % 6] if "house" in a or "clock" in a else None, pad=1.0)
        L.at(x, z, r)
        if "house" in a:         # gardens
            w = 5.6 if a.endswith("b") else 4.8
            f = -7.6
            L.fence("picket_fence", [(-w - 1, f), (-1.6, f)], 2)
            L.fence("picket_fence", [(1.4, f), (w + 1, f)], 2)
            L.fence("picket_fence", [(-w - 1, f), (-w - 1, 3.5)], 2)
            L.fence("picket_fence", [(w + 1, 3.5), (w + 1, f)], 2)
            L.put("mailbox", 1.9, f - .6)
            L.put("nature/hedge", -w + .6, -4.6 if a.endswith("a") else -6.2, 0, .8)
            if i % 2:
                L.put(["swing_set", "clothesline", "grill", "garden_bed"][i % 4], R(-2, 2), 6.0, R(-15, 15))
                L.put("gnome", w - .5, f + 1.0, 20)
            else:
                L.put(["garden_bed", "dog_house", "bird_bath", "picnic_table"][(i // 2) % 4], R(-2, 2), 6.0, R(-15, 15))
                L.put("flamingo", w - .7, f + 1.1, 40)
            L.put("trash_can", w + .1, 2.2)
            L.put("trash_bags", w - .2, 3.4, R(0, 360))
            if i % 3 == 0:
                L.loot(-w + .4, 4.6, 10)
        L.at(0, 0)
    L.text("BURGER BRAINS", 25, 6.0 + 4.42, -12.5 + 4.05, 180, 74, "#fff1c4")
    L.text("GUNS & BUNS", 26, 6.0 + 4.35, 12.5 - 3.62, 0, 78, "#fff1c4")
    # burger terrace, gun shop side
    for x in (32.4, 35.6):
        L.put("picnic_table", x, -9.6, R(-20, 20))
        L.put("parasol", x, -11.2, 0, shirt="#e5483f" if x < 34 else "#ffc93a")
    L.put("dumpster", 18.4, -15.8, 90)
    L.put("trash_bags", 18.2, -13.2)
    L.vend(19.6, 9.6, 0)
    for x, z in ((33.2, 11.2), (34.3, 11.6), (33.6, 12.4)):
        L.put("crate", x, z, R(0, 90))
    L.put("crate", 33.7, 11.8, 30, dy=1.0)
    L.put("ammo_crate", 31.6, 9.4, 20)
    L.put("sandbags", 30.5, 7.8, 0)
    L.put("sandbags", 22.0, 7.8, 0)
    # street furniture
    for x in (-32, -18, 24, 38):
        L.lamp(x, -4.6, 180)
        L.lamp(x + 7, 4.6, 0)
    for z in (-26, 20, 32):
        L.lamp(3.4, z, -90)
        L.lamp(12.6, z - 8, 90)
    L.put("bus_stop", -15.5, 5.3, 0)
    L.put("phone_box", 16.6, -7.2, 200)
    L.put("hydrant", 15.0, 5.0)
    L.put("hydrant", -29, -4.6)
    L.put("hydrant", 3.6, -22)
    L.put("stop_sign", 4.2, -11.5, 180)
    L.put("stop_sign", 12.2, 11.8, 0)
    L.put("stop_sign", -36, 4.6, -90)
    L.put("stop_sign", 49, -4.4, 90)
    for x, z in ((-13, -5), (17, -5.4), (30, -5), (-5, 5.2), (12.9, 26), (3.2, -14)):
        L.put("trash_can", x, z)
    # what is left of the traffic
    L.put("bus", 9.0, 26.5, 24)
    L.put("car", -12, -1.4, 78, shirt=CARS[0])
    L.put("car", -26, 1.3, -96, shirt=CARS[1])
    L.put("car", 35, 1.2, -80, shirt=CARS[2])
    L.put("pickup", 45.5, -1.3, 100, shirt=CARS[7])
    L.put("car", 6.4, -25, 12, shirt=CARS[4])
    L.put("ice_van", 18.6, 2.0, -60)
    L.put("car", 16.0, 18.4, 150, shirt=CARS[5])
    for x, z, r in ((8, 37, 0), (5.2, 36.6, 10), (52, 1.8, 90), (-38, -1, 95), (8, -39.5, 0)):
        L.put("barrier", x, z, r)
    for _ in range(14):
        a, b = R(-34, 48), R(-2.2, 2.2)
        L.put("cone", a, b, R(0, 360), foot=False) if _ % 2 else L.put("cone", 8 + b, R(-34, 34), R(0, 360), foot=False)
    L.put("drum_red", 21.2, 5.6)
    L.put("drum_red", -16.8, -6.4)
    L.put("tires", 47, 5.0)
    # playground
    L.put("swing_set", -23, 32, 20)
    L.put("slide", -18.6, 35.5, -40)
    L.put("bench", -27, 29.5, -60)
    L.put("bench", -20.5, 28, 180)
    L.put("beach_ball", -22, 35.5)
    L.fence("picket_fence", [(-30, 26.5), (-30, 38.5), (-15, 38.5)], 2)
    # allotments behind the shops
    L.put("garden_bed", 36, 24, 0)
    L.put("garden_bed", 36, 27, 0)
    L.put("garden_bed", 40, 24, 0)
    L.put("scarecrow", 40, 27, 200)
    L.put("wheelbarrow", 43, 25.5, 40)
    L.put("billboard", 17.5, 50, 162)
    x, z, _ = 17.5, 50, 0
    L.text("WELCOME TO\nZ-ISLAND", 17.5 + .35, L.y(17.5, 50) + 4.35, 50 + .52, 162, 80, "#fff6d8", "#c8402f")
    L.text("population: 0", 17.5 + .35, L.y(17.5, 50) + 3.05, 50 + .52, 162, 44, "#2d2840", "#fff6d8")
    L.put("billboard", -47, -16, -150)
    L.text("BRAINS\nARE FREE!", -47 + .45, L.y(-47, -16) + 4.25, -16 + .35, -150, 78, "#fff6d8", "#7a4fb5")
    L.loot(-1.8, 12.4, 30)
    L.loot(33.5, -16.5, 200)
    L.loot(-15.5, -19, 160)
    L.loot(31, 31, 90)
    L.mark["zones"].append(["Brainsville", 8, 0, 48])


def gas(L):
    L.at(-50, 14)
    L.put("buildings/gas_station", 0, 0, 0)
    L.put("car", 3.6, -.6, 176, shirt=CARS[6])
    L.put("dumpster", 9.4, 4.4, 90)
    L.put("tires", -7.4, 5.2)
    L.put("tires", -8.4, 4.2, 70)
    L.put("drum", -6.4, 6.6)
    L.put("drum", -7.3, 6.9)
    L.put("drum_red", -5.6, 6.2)
    L.put("drum_red", 7.4, 5.8)
    L.put("crate", 5.6, 7.0, 20)
    L.put("pallet", 3.8, 7.2, 10)
    L.vend(0, 6.4, 0)
    L.lamp(-9.6, -7.4, 180)
    L.lamp(9.4, -7.4, 180)
    L.put("cone", 6.0, -5.6, foot=False)
    L.put("cone", -5.6, -6.0, foot=False)
    L.put("trash_can", 7.2, 2.2)
    L.put("pickup", -10.6, .8, 150, shirt=CARS[3])
    L.loot(9.4, 7.8, 140)
    L.mark["zones"].append(["Gas-n-Gulp", -50, 13, 17])


def farm(L):
    L.at(0, 0)
    L.put("buildings/barn", 77.5, 34, -90)
    L.put("buildings/silo", 71.5, 43.5, 0)
    L.put("buildings/silo", 76.6, 44.3, 40, .85)
    L.put("buildings/windmill", 108.5, 15.5, 200)
    L.put("buildings/house_b", 97, 17.5, 180, shirt="#fff1d6", hair="#5a9a6a", pad=1.0)
    L.fence("picket_fence", [(91, 24.6), (95.4, 24.6)], 2)
    L.fence("picket_fence", [(98.6, 24.6), (103, 24.6)], 2)
    L.put("mailbox", 98.4, 25.4, 180)
    L.put("tractor", 92.5, 38, 130)
    L.put("pickup", 104.5, 32.5, -70, shirt=CARS[0])
    L.put("well", 88.5, 24.5, 20)
    L.put("trough", 88, 42.5, 10)
    L.put("wheelbarrow", 95.8, 43.4, 60)
    for x, z, r, y in ((87.8, 28.6, 4, 0), (87.6, 29.5, -6, 0), (87.7, 29.0, 90, .62), (69.0, 28.2, 20, 0), (70.6, 27.6, -30, 0)):
        L.put("hay_bale", x, z, r, dy=y)
    for x, z in ((61, 24), (65.5, 31), (58, 34), (64, 46), (126, 38), (129, 47), (124, 60)):
        L.put("hay_round", x, z, R(0, 180))
    L.put("crate", 88.6, 38.6, 12)
    L.put("crate_small", 89.8, 38.9, 40)
    L.put("barrel", 88.3, 37.3)
    L.put("scarecrow", 112, 47, 160)
    L.put("scarecrow", 83, 53, -160)
    L.fence("rail_fence", [(99.5, 57), (125, 57), (125, 37.6), (106, 37.6)], 3)
    L.fence("rail_fence", [(72.5, 48.4), (72.5, 62), (94, 62), (94, 47)], 3)
    L.fence("rail_fence", [(54, 20), (54, 50), (68, 50)], 3)
    # crops
    for i in range(18):
        for j in range(11):
            x, z = 102.4 + i * 1.13, 40.6 + j * 1.27
            if math.hypot(x - 112, z - 47) > 1.6 and not (i in (8, 9) and j > 4):
                L.multi["nature/corn"].append([x + R(-.14, .14), z + R(-.14, .14), R(0, 360), R(.85, 1.12), 1, 1, 1, 0])
    for i in range(9):
        for j in range(7):
            x, z = 75.2 + i * 1.95, 47.4 + j * 1.9
            if math.hypot(x - 83, z - 53) > 1.4:
                a = "nature/pumpkin" if j < 4 else "nature/cabbage"
                L.multi[a].append([x + R(-.3, .3), z + R(-.25, .25), R(0, 360), R(.75, 1.35) if j < 4 else R(1.0, 1.4), 1, 1, 1, 0])
    for i in range(15):
        for j in range(26):
            x, z = 55.4 + i * .86, 25.4 + j * .88
            if min(math.hypot(x - a, z - b) for a, b in ((61, 24), (65.5, 31), (58, 34), (64, 46))) > 1.5:
                L.multi["nature/wheat"].append([x + R(-.2, .2), z + R(-.2, .2), R(0, 360), R(.9, 1.2), 1, 1, 1, 0])
    for i in range(7):
        L.multi["nature/sunflower"].append([90.6 + i * 2.05 + (3 if i > 2 else 0), 26.2 + R(-.2, .2), R(150, 210), R(.9, 1.2), 1, 1, 1, 0])
    L.vend(90.2, 34.5, -90)
    L.lamp(100, 28.4, 0)
    L.lamp(87.2, 26.4, -90)
    L.loot(80, 25.4, 0)
    L.loot(77.5, 34, 90)
    L.loot(120, 36, 40)
    L.mark["zones"].append(["Old MacDead's Farm", 95, 38, 36])


def harbour(L):
    L.at(0, 0)
    for zz in (-5, 17):
        x0 = 151
        for i in range(6 if zz > 0 else 5):
            L.put("dock", x0 + i * 4, zz, 90, y=1.72)
        L.put("rope_coil", x0 + 14, zz - .8, y=1.72)
        L.put("lobster_trap", x0 + 11, zz + .7, 20, y=1.72)
        L.put("barrel", x0 + 7, zz + .8, y=1.72)
        L.lamp(x0 - 1.4, zz + 2.2, -90)
    L.put("rowboat", 163, -2.4, 95, y=-.12, shirt="#e5483f")
    L.put("rowboat", 166, 19.8, 80, y=-.12, shirt="#ffc93a")
    L.put("rowboat", 171, 13.9, 100, y=-.12, shirt="#58b04a")
    L.put("crane", 146.5, 6.2, -90)
    for x, z, r, y, c in ((134.2, -10.2, 0, 0, 0), (137.4, -9.8, 3, 0, 1), (135.8, -9.9, 0, 2.62, 2), (134.4, 26.4, 90, 0, 3), (134.6, 23.4, 92, 0, 0), (143.5, -11.6, 60, 0, 2)):
        L.put("container", x, z, r, dy=y, shirt=CONT[c])
    for x, z in ((141, 21), (142.4, 21.6), (141.6, 22.8), (131, 14.4), (131.4, 15.7)):
        L.put("crate", x, z, R(0, 90))
    L.put("crate", 141.7, 21.8, 40, dy=1.0)
    for x, z in ((139, 24.8), (145, 14), (146.4, 14.6)):
        L.put("pallet", x, z, R(0, 90))
    L.near("crate_small", 144, 26.5, 3, 1.4)
    L.near("lobster_trap", 148.4, 11.5, 4, 1.3)
    for x, z in ((143.4, 25), (147, 27.5), (131.2, 2.0), (131.9, 1.2)):
        L.put("barrel", x, z)
    L.put("drum_red", 140, -13)
    L.put("drum_red", 137.8, 12.6)
    L.put("drum", 137, 13.2)
    L.put("anchor", 149, 23.6, -60)
    L.put("rope_coil", 148.4, -8.6)
    L.put("tires", 149.4, 2.6)
    L.vend(131.4, 8.6, -90)
    L.put("bench", 148.6, -1, -90)
    L.lamp(130.6, -3.6, -90)
    L.lamp(130.6, 19.6, -90)
    L.put("pickup", 137.5, 3.4, 35, shirt="#4f8fdc")
    L.loot(134.4, -2.8, 0)
    L.loot(147.6, -10.6, 60)
    L.loot(138.5, 27.8, 180)
    L.mark["zones"].append(["Dead Man's Dock", 144, 8, 26])


def graveyard(L):
    L.at(0, 0)
    L.fence("iron_fence", [(-104, -68), (-64, -68), (-64, -33), (-104, -33)], 2, gap_road=1.2, closed=True)
    L.put("iron_gate", -64 + .1, -34.6 - .4, 90) if road_dist(-64, -35) < 1.5 else None
    L.put("mausoleum", -94, -45.5, -120)
    L.light(-90.6, 11.6, -44.6, "#59f08a", 7, "spooky")
    kinds = ["grave_a", "grave_b", "grave_c", "grave_a", "grave_b", "grave_open"]
    for i in range(10):
        for j in range(7):
            x, z = -100.5 + i * 3.7 + R(-.35, .35), -65 + j * 4.3 + R(-.3, .3)
            if road_dist(x, z) < 1.7 or math.hypot(x + 94, z + 45.5) < 5.6 or R(0, 1) < .10:
                continue
            L.put(kinds[int(R(0, 5.99))], x, z, 180 + R(-9, 9), R(.92, 1.1))
    L.put("coffin", -75.5, -63.9, 30)
    L.put("swamp_sign", -62, -30.6, 230)
    for x, z in ((-99.5, -36.5), (-67, -65.2), (-68.5, -47), (-86.5, -36), (-101.6, -55), (-81, -66)):
        L.multi["nature/tree_dead_a" if R(0, 1) < .5 else "nature/tree_dead_b"].append([x, z, R(0, 360), R(.9, 1.25), 1, 1, 1, 0])
    for _ in range(26):
        L.multi["nature/mushroom_glow"].append([R(-103, -65), R(-67, -34), R(0, 360), R(.5, 1.0), 1, 1, 1, 0])
    L.lamp(-61.6, -31, 60)
    L.loot(-97.6, -41.6, 60, "chest")
    L.loot(-69.2, -40.6, 120)
    L.mark["zones"].append(["Rest-in-Pieces Cemetery", -84, -50, 24])


def army(L):
    L.at(-128, -82)
    L.put("buildings/tent", -11, -9, -150)
    L.put("buildings/tent", -2.5, -13, 180)
    L.put("buildings/tent", -14.5, .5, -100)
    L.put("buildings/watchtower", 13, -11.5, 150)
    L.put("tank", 7.5, 4.5, -60)
    L.put("radar", 5, -10, 40)
    L.fence("sandbags", [(14, -1), (18.5, -1)], 2.1)
    L.fence("sandbags", [(14, 8.5), (18.5, 8.5)], 2.1)
    L.fence("sandbags", [(-6, 13.5), (2, 13.5)], 2.1)
    L.fence("kit/wire", [(-19, 14), (-9, 15.5)], 2.8)
    L.fence("kit/wire", [(6, 15), (14, 13)], 2.8)
    L.put("barrier", 16.8, 2.6, 75)
    for x, z in ((-6.5, -6.6), (-5.3, -7.2), (-7.4, 2.6), (2.0, 9.6), (3.2, 9.9)):
        L.put("ammo_crate", x, z, R(-20, 20))
    L.put("ammo_crate", -5.9, -6.9, 14, dy=.53)
    L.put("container", -5.6, 8.4, 84, shirt="#7d8f4a")
    for x, z in ((10.4, -5.6), (11.2, -5.0), (10.8, -4.2)):
        L.put("drum", x, z)
    L.put("drum_red", 3.6, 3.4)
    L.put("drum_red", -9.4, 4.6)
    L.put("crate", -1.2, -7.6, 10)
    L.put("crate", 1.2, -6.8, 40)
    for x, z, r in ((-13.5, -4, -50), (12.5, 11, 130)):
        x_, y_, z_ = L.put("floodlight", x, z, r)
        L.light(x_, y_ + 3, z_, "#fff2c8", 13)
    L.put("campfire", -7.2, -2.4)
    x, z, _ = L.w(-7.2, -2.4)
    L.mark["fires"].append([round(x, 2), round(L.y(x, z) + .15, 2), round(z, 2), .5])
    L.light(x, L.y(x, z) + 1, z, "#ff9a4a", 8, "fire")
    L.vend(-2.2, 2.8, 150)
    L.loot(-10.8, -8.6, 30)
    L.loot(-2.5, -12.6, 0)
    L.loot(5.8, 12.4, 200)
    L.at(0, 0)
    L.put("buildings/plane", -146, -56, 35)
    L.mark["smoke"].append([-144.4, L.y(-146, -56) + 1.6, -58.2, 1.4])
    L.near("crate", -141, -50, 2, 2.2)
    L.near("tires", -151, -51, 1, 1)
    L.loot(-148.5, -50.6, 120)
    L.mark["zones"].append(["Camp Oopsie", -128, -80, 27])


def camp(L):
    L.at(-98, 66)
    L.put("campfire", 0, 0)
    y = L.y(-98, 66)
    L.mark["fires"].append([-98, y + .15, 66, .7])
    L.light(-98, y + 1, 66, "#ff9a4a", 10, "fire")
    for a in (20, 110, 250):
        r = math.radians(a)
        L.put("nature/log", math.sin(r) * 2.7, math.cos(r) * 2.7, a, .8)
    L.put("buildings/tent", -6.5, -4.5, -120)
    L.put("buildings/tent", -6.8, 5.0, -60, .92)
    L.put("sleeping_bag", 3.0, 3.6, 40, shirt="#e06a4a")
    L.put("sleeping_bag", 1.6, 4.6, 20, shirt="#38b6a6")
    L.put("picnic_table", 5.6, -4.6, 24)
    L.put("cooler", 6.8, -2.6, 60)
    L.put("lamp_post", 9.4, -7.2, 120, foot=False)
    L.put("crate", 7.8, 2.6, 10)
    L.put("crate_small", 7.7, 3.9, 50)
    L.put("barrel", 8.6, 1.4)
    L.put("signpost", 9.0, -9.6, 40)
    L.put("canoe", -1, 9.4, 80, shirt="#c94a3a")
    L.put("trash_can", 4.8, 7.4)
    L.put("nature/stump", 3.4, -7.2, 0)
    L.put("nature/stump", -2.6, -7.6, 60, .8)
    L.loot(-9.8, .4, 90)
    L.loot(7.4, 6.6, 200)
    L.mark["zones"].append(["Camp Crunchy", -98, 66, 20])


def wreck(L):
    L.at(0, 0)
    x, z = -112, shore_z(L, -112, .9) - 1.0
    L.put("buildings/shipwreck", x, z, 38, dy=.1)
    L.at(x, z)
    L.put("anchor", 8.6, -4.6, 40)
    for a, b in ((-7.4, -5.2), (-8.4, -4.4), (-7.8, -3.4), (6.6, 4.0)):
        L.put("barrel", a, b)
    L.put("crate", -6.4, -7.6, 30)
    L.put("rope_coil", 6.2, -6.6)
    L.put("swamp_sign", 5.0, -11.5, 200)
    L.put("campfire", 10.4, -8.4)
    wx, wz, _ = L.w(10.4, -8.4)
    L.mark["fires"].append([round(wx, 2), round(L.y(wx, wz) + .15, 2), round(wz, 2), .5])
    L.light(wx, L.y(wx, wz) + 1, wz, "#ff9a4a", 8, "fire")
    L.loot(8.2, -10.4, 200, "chest")
    L.loot(-9.6, -8.4, 140)
    L.mark["zones"].append(["Skeleton Cove", x, z, 26])


def ufo(L):
    L.at(-118, 6)
    L.put("ufo", 0, 0, 0, 1.15)
    y = L.y(-118, 6)
    L.light(-118, y + 3.4, 6, "#7dff9a", 14, "spooky")
    L.mark["smoke"].append([-116.2, y + 2.6, 4.4, 1.0])
    for a in range(0, 360, 45):
        r = math.radians(a + 12)
        L.multi["nature/tree_dead_b" if a % 90 else "nature/tree_dead_a"].append([-118 + math.sin(r) * 10.5, 6 + math.cos(r) * 10.5, R(0, 360), R(.7, 1.0), 1, 1, 1, 0])
        L.multi["nature/mushroom_glow"].append([-118 + math.sin(r + .4) * 7.6, 6 + math.cos(r + .4) * 7.6, R(0, 360), R(.5, 1.1), 1, 1, 1, 0])
    L.put("barrier", 10.6, 2.6, 70)
    L.put("barrier", 10.0, -4.4, 100)
    L.put("cone", 11.4, -1)
    L.put("swamp_sign", 12.6, 4.6, -100)
    L.put("floodlight", 8.8, 7.4, 50)
    L.loot(-7.6, 5.4, 120)
    L.mark["zones"].append(["Area Fifty-Won't", -118, 6, 16])


def lighthouse(L):
    L.at(142, -105)
    L.put("buildings/lighthouse", 3.4, -2.4, 40, pad=.8)
    y = L.y(145.4, -107.4)
    L.mark["beacon"].append([145.4, round(y + 18.7, 2), -107.4])
    L.put("buildings/house_a", -6.6, -4.6, -120, .86, shirt="#fff1d6", hair="#4f7fc4", pad=.8)
    L.put("picnic_table", -2.4, 6.6, 30)
    L.put("anchor", 5.0, 4.2, 160)
    L.put("bench", 9.4, 1.0, -90)
    L.put("rowboat", -8.4, 5.8, 50, shirt="#fdf8ec")
    L.put("barrel", -1.6, -6.2)
    L.put("crate", -.6, -7.2, 20)
    L.lamp(-3.0, 2.4, 110)
    L.loot(7.4, -8.6, 20, "chest")
    L.loot(-9.6, 1.8, 90)
    L.mark["zones"].append(["Gloomlight Point", 142, -105, 18])


def ruins(L):
    L.at(98, 101)
    for i, (a, x, z) in enumerate((("pillar", -6.5, -6), ("pillar_broken", -2, -6.4), ("pillar", 2.4, -6.2), ("pillar", 6.8, -6), ("pillar", -6.6, 5.6), ("pillar", -2.2, 6), ("pillar_broken", 2.4, 5.8), ("pillar", 7.0, 5.9), ("pillar_broken", 10.4, -1.6))):
        L.put(a, x, z, R(0, 360))
    L.put("moai", 9.4, 2.6, 90, .9)
    L.put("tiki", -9.4, -3.0, -90)
    L.put("tiki", -9.4, 3.2, -90)
    for x, z in ((-7.6, -1.9), (-7.6, 1.9), (5.6, -2.4), (5.6, 2.8)):
        a, y, b = L.put("tiki_torch", x, z, foot=False)
        L.mark["fires"].append([round(a, 2), round(y + 1.95, 2), round(b, 2), .22])
        L.light(a, y + 2.1, b, "#ff9a4a", 6.5, "fire")
    L.loot(6.4, .2, 90, "chest")
    L.loot(-3.4, -8.8, 0)
    L.mark["zones"].append(["Temple of Doo-Doom", 98, 101, 18])


def moai(L):
    L.at(42, -98)
    for i, a in enumerate((-62, -30, 2, 34)):
        r = math.radians(a + 180)
        L.put("moai", math.sin(r) * 8.6, math.cos(r) * 7.4, a + 180, (1.0, 1.18, .95, 1.1)[i])
    L.put("campfire", 0, 0)
    y = L.y(42, -98)
    L.mark["fires"].append([42, y + .15, -98, .6])
    L.light(42, y + 1, -98, "#ff9a4a", 9, "fire")
    for x, z in ((-5.4, 3.6), (5.6, 3.4)):
        a, yy, b = L.put("tiki_torch", x, z, foot=False)
        L.mark["fires"].append([round(a, 2), round(yy + 1.95, 2), round(b, 2), .22])
    L.put("swamp_sign", -10.4, 5.6, 210)
    L.loot(-7.4, -1.4, 60)
    L.mark["zones"].append(["Big Head Hill", 42, -98, 15])


def lake(L):
    L.at(0, 0)
    L.put("duck", 57, -49, -40, y=-.42, foot=False)
    # jetty from the west shore
    for i in range(4):
        L.put("dock", 37.5 + i * 4, -46, 90, y=.62)
    L.put("bench", 50.4, -46, -90, y=.62)
    L.put("canoe", 46.5, -43.6, 82, y=-.14, shirt="#38b6a6")
    L.put("picnic_table", 33, -39.5, 20)
    L.put("bench", 34.4, -52, -80)
    L.put("lamp_post", 34.6, -43.2, -60, foot=False)
    L.light(35.3, L.y(34.6, -43.2) + 3.3, -43.6, "#ffd890", 10)
    # bridge where the lighthouse road meets the stream
    best = min(((math.hypot(*(p - q)), i, j) for i, p in enumerate(S.ROAD_CURVES[7][0]) for j, q in enumerate(S.STREAM_C[::2])), key=lambda t: t[0])
    c = S.ROAD_CURVES[7][0]
    i = best[1]
    p, t = c[i], c[min(i + 6, len(c) - 1)] - c[max(i - 6, 0)]
    rot = math.degrees(math.atan2(t[0], t[1]))
    a = t / np.hypot(*t) * 5.6
    y = max(L.y(*(p + a)), L.y(*(p - a)))
    y = (L.y(*(p + a)) + L.y(*(p - a))) / 2 + .05
    L.put("bridge", p[0], p[1], rot, 1.12, y=y)
    L.mark["bridge"].append([float(p[0]), float(y), float(p[1]), float(rot), 1.12])
    L.lamp(p[0] - 5, p[1] + 3.6, 150)
    L.loot(68, -30.4, 0)
    L.mark["zones"].append(["Lake Quackmire", 60, -50, 30])


def volcano(L):
    x, z = S.VOLC
    L.at(0, 0)
    L.mark["lava"].append([x, round(L.y(x, z) + 1.6, 2), z, 9.4])
    L.mark["smoke"].append([x, round(L.y(x, z) + 6, 2), z, 4.0])
    for a in (20, 95, 160, 330):
        r = math.radians(a)
        px, pz = x + math.sin(r) * 50, z + math.cos(r) * 50
        if L.y(px, pz) > 2:
            L.put("swamp_sign", px, pz, a + 180)
    L.mark["zones"].append(["Mount Kaboom", x, z, 46])


def roadside(L):
    L.at(0, 0)
    # power line: home, town, gas station and farm, joined by sagging wires
    runs = [[(12.5, 62), (13.5, 44), (30.5, 40), (31.2, 21), (31.4, 5.6), (50, 6.6), (66, 13.5), (83, 18.6)], [(31.4, 5.6), (17, -20.5), (0.6, -41), (-15, -25), (-36, -8), (-41, 9.4)]]
    done = {}
    for run in runs:
        prev = None
        for i, (x, z) in enumerate(run):
            nx, nz = run[min(i + 1, len(run) - 1)]
            px, pz = run[max(i - 1, 0)]
            rot = math.degrees(math.atan2(nx - px, nz - pz))
            if (x, z) not in done:
                _, y, _ = L.put("power_pole", x, z, rot, foot=False)
                done[(x, z)] = (x, y, z, rot)
            cur = done[(x, z)]
            if prev:
                L.mark["wires"].append([*prev, *cur])
            prev = cur
    L.put("signpost", 6.0, 53.5, 30)
    L.put("signpost", -39, -3.4, 100)
    L.put("signpost", 30.5, -78.5, 200)
    L.put("signpost", 103, 70, 0)
    L.put("signpost", -80, 20, 120)
    L.put("car", -66, 12.4, 140, shirt=CARS[4])
    L.put("car", 57, 2.6, -110, shirt=CARS[5])
    L.put("car", 119, 21.6, 60, shirt=CARS[1])
    L.put("pickup", -85, 47.6, 20, shirt=CARS[2])
    L.put("car", 1.0, 57.6, 200, shirt=CARS[3])
    for x, z, r in ((116.5, 24.6, 70), (-71, 19, 40), (22, -60.5, 20)):
        L.put("barrier", x, z, r)
    for x, z in ((-60, 9.6), (3, 47), (63, 7), (-88, 51), (28, -74), (126, 12)):
        L.near("cone", x, z, 2, 1.6, foot=False)
    for x, z in ((60, 1.2), (-77, 30), (30.6, -73), (112, 22.6), (-107, 84)):
        L.put("drum_red", x, z)
    L.put("tires", -76.6, 24.6)
    L.put("trash_bags", 60.6, 8.4)
    L.loot(24.2, -61.6, 90)
    L.loot(66, 104.6, 180)
    L.loot(103.5, -88.6, 20)
    L.loot(-60, -44, 0)
    for i in range(5):      # hidden goodies in the woods
        L.loot(*[(-70, 62), (-128, 36), (-40, -52), (-60, 88), (40, 76)][i], R(0, 360))


def moving_out(L):
    """The furniture of the house that used to stand in the clearing: a yard sale by the road and a living room
    with a view of the sea. Comes after the foliage and draws no random numbers, so the woods stay as they are;
    only what grows right underneath goes away."""
    before = len(L.foot)
    L.at(-9.4, 57.6, -78)                    # front towards the road
    L.put("rug", 0, .1, 4, foot=True, pad=.6)
    L.put("sofa", 0, 1.35, 3, shirt="#38b6a6")
    L.put("tv", .1, -1.25, 184)
    L.put("floor_lamp", -1.55, 1.35, 0)
    L.put("plant_pot", 1.75, 1.45, 30)
    L.put("bed", -3.5, .6, 14, shirt="#ff6f61")
    L.put("bookshelf", 3.1, 1.5, -4)
    L.put("fridge", 4.4, 1.2, -12)
    L.put("kitchen", 6.4, 1.1, -7)
    L.put("chair", 2.5, -.7, 200)
    L.put("chair", 3.6, -.9, 160)
    L.put("crate_small", 5.0, -.9, 24)
    L.put("workbench", -5.9, 1.2, 9)
    L.put("sale_sign", -2.0, -2.3, 6)
    x, z, r = L.w(-2.0, -2.3, 6)
    a = math.radians(r)
    L.text("YARD SALE", -2.0 - .02, L.y(x, z) + 1.24, -2.3 - .15, 6, 40, "#ff5a4f", "#fff6d8")
    L.text("everything must go", -2.0, L.y(x, z) + .98, -2.3 - .15, 6, 17, "#2d2840", "#fff6d8")
    # best seat on the beach
    z = shore_z(L, -9.5, 1.15)
    L.at(-9.5, z, 180)                       # front towards the sea
    L.put("rug", 0, -.2, 0, foot=True, pad=.4)
    L.put("sofa", 0, 1.1, -4, shirt="#ff8a26")
    L.put("floor_lamp", 1.5, 1.2, 0)
    L.put("tv", -.2, -1.5, 176)
    L.put("fridge", -1.9, 1.0, 14)
    x, y, zz = L.w(1.5, 1.2)[0], 0, L.w(1.5, 1.2)[1]
    L.light(x, L.y(x, zz) + 1.5, zz, "#ffd890", 6.5)
    return weed_out(L, L.foot[before:])


def weed_out(L, feet):
    """Removes the plants and the grass under footprints that were added after foliage()."""
    def under(x, z, more):
        for fx, fz, hx, hz, r in feet:
            t = math.radians(r)
            dx, dz = x - fx, z - fz
            lx, lz = dx * math.cos(t) - dz * math.sin(t), dx * math.sin(t) + dz * math.cos(t)
            if abs(lx) < hx + more and abs(lz) < hz + more:
                return True
        return False
    gone = 0
    for a, v in L.multi.items():
        more = .9 if any(k in a for k in ("tree_", "palm_", "banana", "rock_", "ore_")) else .35 if "bush" in a or "log" in a or "stump" in a else .05
        keep = [p for p in v if not under(p[0], p[1], more)]
        gone += len(v) - len(keep)
        L.multi[a] = keep
    for fx, fz, hx, hz, r in feet:
        m = int(math.hypot(hx, hz) + 2)
        for j in range(int(fz + HALF) - m, int(fz + HALF) + m + 1):
            for i in range(int(fx + HALF) - m, int(fx + HALF) + m + 1):
                if under(i - HALF, j - HALF, .35):
                    L.mask[j, i] = 0
    return gone


# ========================================================================== foliage
def hexrgb(h):
    return [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]


GREEN = [hexrgb(c) for c in ("#86cf4a", "#74c44b", "#98d650", "#62b64f", "#a9d84e")]
AUTUMN = [hexrgb(c) for c in ("#ffb53c", "#ff913f", "#f0714c", "#ffd04a")]
PINKS = [hexrgb(c) for c in ("#ff9fc6", "#ffb9d6", "#ff86b4")]
PINE = [hexrgb(c) for c in ("#46a35c", "#57b365", "#38925c", "#6cba5a")]
PALM = [hexrgb(c) for c in ("#7fd04a", "#6cc450", "#97d84e")]
JUNG = [hexrgb(c) for c in ("#58bd58", "#6fcf55", "#46ad5e")]
GRASSY = [hexrgb(c) for c in ("#8bd44f", "#79c94c", "#a4dc55")]


def foliage(L, sd, cl, lake_e, stream_d, splat):
    h = L.h
    gz, gx = np.gradient(h)
    slope = np.hypot(gx, gz)
    P = np.c_[X.ravel(), Z.ravel()]
    # distance to the nearest road edge
    d, i = _rt.query(P, k=1)
    rd = (d - _rw[i]).reshape(N, N)
    # footprints of everything placed so far
    solid = np.zeros((N, N), bool)
    for x, z, hx, hz, r in L.foot:
        m = int(math.hypot(hx, hz) + 2)
        a, b = int(round(x + HALF)), int(round(z + HALF))
        sx, sz = slice(max(a - m, 0), a + m + 1), slice(max(b - m, 0), b + m + 1)
        t = math.radians(r)
        dx, dz = X[sz, sx] - x, Z[sz, sx] - z
        lx, lz = dx * math.cos(t) - dz * math.sin(t), dx * math.sin(t) + dz * math.cos(t)
        solid[sz, sx] |= (np.abs(lx) < hx + .35) & (np.abs(lz) < hz + .35)
    plot = S.rect_d(X, Z, 0, 88.5, 24.5, 23.5) <= 0
    pads = np.zeros((N, N), bool)
    for n, (cx, cz, hx, hz, _, _) in S.PADS.items():
        if n not in ("town", "farm", "ruins", "grave"):
            pads |= S.rect_d(X, Z, cx, cz, hx * .82, hz * .82) <= 0
    sp = splat[::2, ::2][:512, :512]
    sp = np.pad(sp, ((0, 1), (0, 1), (0, 0)), mode="edge")
    hard = np.maximum(sp[..., 1], sp[..., 2]) > .2
    dirt = sp[..., 0] > .25
    dark = sp[..., 3] > .3
    g = lambda x, z, r: np.exp(-((X - x) ** 2 + (Z - z) ** 2) / (2 * r * r))
    n1, n2, n3 = noise(13, 51), noise(6, 52), noise(20, 53)
    vd = np.hypot(X - S.VOLC[0], Z - S.VOLC[1])
    land = (h > 1.9) & (slope < .75)
    town_ = S.rect_d(X, Z, 8, 1, 46, 42) <= 0
    farm_ = S.rect_d(X, Z, 96, 37, 36, 28) <= 0
    fields = ((X > 53) & (X < 69) & (Z > 23) & (Z < 49.5)) | (sp[..., 2] > .1)
    forest = np.clip(1.15 * g(-104, 36, 34) + .9 * g(-66, 60, 26) + .8 * g(-120, -20, 26) + .8 * g(-46, -46, 24) + .55 * g(30, 66, 16) + .5 * g(62, 74, 20) + .55 * g(92, -30, 24) + .7 * g(120, -60, 22) + .45 * g(-30, 60, 16) + .35 * n1 - .12, 0, 1)
    pines = np.clip(ss(62, 44, np.abs(vd - 30) + 14) * .0 + ss(78, 56, vd) * ss(26, 14, h) + .8 * g(-60, -90, 26) + .6 * g(60, -120, 24) + .5 * g(-110, -40, 20) + .3 * n1 - .15, 0, 1)
    jungle = np.clip(1.25 * g(100, 104, 26) + .8 * g(64, 116, 20) + .7 * g(-70, 108, 20) + .5 * g(40, 112, 14) + .25 * n1 - .1, 0, 1)
    beach = ss(3.6, 2.6, h) * ss(.7, 1.15, h) * (1 - np.clip(cl, 0, 1)) * (sd > 3)
    spooky = np.clip(1.2 * g(-84, -50, 26) + .3 * n2 - .2, 0, 1) * 1.0
    meadow = np.clip(.62 + .5 * n3, 0, 1) * (1 - np.clip(forest + jungle + pines, 0, 1))
    free = land & ~solid & ~plot & ~hard & (rd > 1.0) & ~pads & ~fields
    taken = defaultdict(list)

    def near_ok(x, z, r):
        c, q = 5.0, int(math.ceil((r + 3.2) / 5.0))
        a, b = int(x // c), int(z // c)
        for i in range(a - q, a + q + 1):
            for j in range(b - q, b + q + 1):
                for (ox, oz, or_) in taken.get((i, j), ()):
                    if (ox - x) ** 2 + (oz - z) ** 2 < (r + or_) ** 2:
                        return False
        return True

    def scatter(dens, mask, n, r, pick, block=True, want=10 ** 9):
        """Dart throwing: n tries, r = personal space. Stops early once there are enough."""
        w = (np.clip(dens, 0, 1) * mask).ravel()
        if w.sum() <= 0:
            return 0
        idx = rng.choice(len(w), size=n, p=w / w.sum())
        k = 0
        for q in idx:
            x, z = P[q][0] + R(-.5, .5), P[q][1] + R(-.5, .5)
            if not near_ok(x, z, r):
                continue
            a, sc, tint, hue = pick(x, z)
            L.multi["nature/" + a].append([x, z, R(0, 360), sc, *tint, hue])
            if block:
                taken[(int(x // 5), int(z // 5))].append((x, z, r))
            k += 1
            if k >= want:
                break
        return k

    c = lambda pal: [min(1, v * R(.93, 1.07)) for v in pal[int(R(0, len(pal) - .001))]]
    wh = [1, 1, 1]

    def pick_forest(x, z):
        u, aut = R(0, 1), n3[int(z + HALF), int(x + HALF)] > .55
        pal = AUTUMN if aut and u < .8 else GREEN
        if x > 26 and x < 96 and z < -24:
            pal = PINKS if R(0, 1) < .55 else GREEN
        k = R(0, 1)
        a = "tree_round_b" if k < .36 else "tree_round_a" if k < .72 else "tree_birch" if k < .86 else "tree_pine_a"
        return a, R(.82, 1.25), c(PINE if a == "tree_pine_a" else pal), 0

    def pick_pine(x, z):
        k = R(0, 1)
        return ("tree_pine_b" if k < .42 else "tree_pine_a" if k < .8 else "tree_pine_c"), R(.8, 1.3), c(PINE), 0

    def pick_jungle(x, z):
        k = R(0, 1)
        return ("palm_b" if k < .28 else "palm_a" if k < .5 else "palm_c" if k < .64 else "banana" if k < .86 else "tree_round_b"), R(.85, 1.2), c(JUNG), 0

    def pick_palm(x, z):
        k = R(0, 1)
        return ("palm_a" if k < .45 else "palm_b" if k < .85 else "palm_c"), R(.85, 1.2), c(PALM), 0

    def pick_meadow(x, z):
        k = R(0, 1)
        pal = PINKS if (x > 20 and z < -30 and k < .5) else AUTUMN if n3[int(z + HALF), int(x + HALF)] > .6 else GREEN
        return ("tree_round_a" if k < .5 else "tree_round_b" if k < .75 else "tree_small"), R(.85, 1.2), c(pal), 0

    st = {}
    st["forest"] = scatter(forest, free & (h < 25) & (rd > 1.6), 2600, 1.75, pick_forest)
    st["pines"] = scatter(pines, free & (h > 3) & (rd > 1.4) | (free & (vd < 70) & (h < 26)), 1700, 1.45, pick_pine)
    st["jungle"] = scatter(jungle, free & (h < 25) & (rd > 1.4), 900, 1.55, pick_jungle)
    st["palms"] = scatter(beach, ~solid & ~plot & (rd > .8) & (h > .8) & (slope < .5), 340, 2.6, pick_palm)
    st["dead"] = scatter(spooky, free & (rd > 1.2), 120, 3.2, lambda x, z: ("tree_dead_a" if R(0, 1) < .5 else "tree_dead_b", R(.8, 1.2), wh, 0))
    st["meadow"] = scatter(meadow, free & (h < 25) & (rd > 1.6) & ~town_ & ~farm_, 520, 3.4, pick_meadow)
    st["street"] = scatter(np.ones((N, N)), (town_ | farm_) & land & ~solid & ~hard & (rd > 1.4) & ~fields, 420, 2.7, lambda x, z: ("tree_small" if R(0, 1) < .7 else "tree_round_a", R(.9, 1.2), c(GREEN if R(0, 1) < .7 else PINKS), 0))
    # metal ore: a good bit of it, and spare boulders, within a short walk of the clearing
    hd = np.hypot(X - S.HOME[0], Z - S.HOME[1])
    dig = land & ~solid & ~plot & ~hard & (rd > 1.6) & ~fields & ~pads & (vd > 16) & (slope < .6)
    ring = np.exp(-((hd - 38) / 9) ** 2)
    ore = lambda x, z: ("ore_a" if R(0, 1) < .55 else "ore_b", R(.85, 1.2), wh, 0)
    st["ore at home"] = scatter(ring, dig, 900, 1.9, ore, want=14)
    st["boulders at home"] = scatter(ring, dig, 900, 1.6, lambda x, z: (("rock_a", "rock_b", "rock_c", "rock_b")[int(R(0, 3.99))], R(.7, 1.15), wh, 0), want=16)
    st["ore"] = scatter(.12 + .6 * ss(7, 16, h) + .5 * ss(.3, .6, slope), dig & (hd > 60), 1500, 1.9, ore, want=80)
    ed = (free | (land & ~solid & ~hard & (rd > .7) & ~pads & ~fields & ~plot))
    # shrubs hug the woods, paths and house walls
    wood = np.clip(forest + jungle + pines * .6, 0, 1)
    edge = np.exp(-((rd - 2.2) / 1.6) ** 2)
    st["bush"] = scatter(.25 + .75 * wood + .5 * edge, ed, 1500, .95, lambda x, z: (("bush_a", "bush_b", "bush_c", "bush_a")[int(R(0, 3.99))], R(.75, 1.35), c(GREEN), R(0, 1)))
    st["fern"] = scatter(wood ** 1.2 + .05, ed, 1500, .62, lambda x, z: ("fern", R(.8, 1.5), c(JUNG), 0))
    st["banana2"] = scatter(jungle, ed, 200, 1.0, lambda x, z: ("banana", R(.6, .9), c(JUNG), 0))
    st["rocks"] = scatter(.12 + .5 * ss(8, 20, h) + .5 * ss(.35, .7, slope) + .3 * np.clip(n2, 0, 1), ~solid & ~plot & ~hard & (rd > 1.3) & (h > .4) & (slope < 1.1) & ~fields & ~pads & (vd > 14), 560, 1.5, lambda x, z: (("rock_a", "rock_b", "rock_c", "rock_d", "rock_b")[int(R(0, 4.99))], R(.6, 1.35), wh, 0))
    st["cliff rocks"] = scatter(np.ones((N, N)), (np.abs(sd + 1) < 4) & (cl > .35) & (h < 3.5) & (h > -2.4), 260, 1.7, lambda x, z: (("rock_a", "rock_c", "rock_c", "rock_d")[int(R(0, 3.99))], R(1.0, 2.1), wh, 0))
    st["logs"] = scatter(wood, free & (slope < .35), 110, 1.7, lambda x, z: (("log", "stump", "stump")[int(R(0, 2.99))], R(.8, 1.15), wh, 0))
    st["pebbles"] = scatter(.3 + edge + beach, ~solid & (h > .5) & (slope < .8) & ~hard & ~fields & ~plot, 460, .7, lambda x, z: ("pebbles", R(.7, 1.4), wh, 0), False)
    st["mush"] = scatter(wood + .5 * spooky, ed, 520, .5, lambda x, z: (("mushroom_red", "mushroom_brown", "mushroom_brown")[int(R(0, 2.99))], R(.8, 1.7), wh, 0), False)
    st["glow"] = scatter(np.clip(spooky + .8 * g(-104, 36, 14) + .5 * g(-120, -20, 14), 0, 1), ed, 90, 1.2, lambda x, z: ("mushroom_glow", R(.5, 1.2), wh, 0))
    fl = np.clip(meadow * 1.1 + .35 * edge + .5 * town_, 0, 1) * np.clip(.45 + .9 * n2, 0, 1)
    hue = lambda x, z: float(np.clip((n1[int(z + HALF), int(x + HALF)] * .5 + .5) * 1.1 + R(-.08, .08), 0, 1))
    yard_ok = land & ~solid & ~hard & (rd > .3) & ~fields & ~dark
    st["flowers"] = scatter(fl, yard_ok, 3600, .36, lambda x, z: (("flower_daisy", "flower_tulip", "flower_bell")[int((n2[int(z + HALF), int(x + HALF)] * 7 + R(0, 1.2)) % 3)], R(.9, 1.45), c(GRASSY), 1.0 if R(0, 1) < .25 else hue(x, z)), False)
    st["sunfl"] = scatter(g(66, 58, 12) + g(120, 66, 10) + .3 * g(-30, 30, 12), ed & ~town_, 260, .55, lambda x, z: ("sunflower", R(.8, 1.25), wh, 0), False)
    st["tuft"] = scatter(.35 + .6 * meadow + .5 * edge, yard_ok, 3600, .42, lambda x, z: ("grass_tall" if R(0, 1) < .6 else "grass_clump", R(.8, 1.5), c(GRASSY), 0), False)
    st["beach grass"] = scatter(ss(1.2, 1.9, h) * ss(3.4, 2.4, h) * (1 - np.clip(cl, 0, 1)), ~solid & (rd > .4) & (slope < .7) & ~hard, 620, .6, lambda x, z: ("grass_tall", R(.9, 1.5), [.86, .86, .50], 0), False)
    st["shells"] = scatter(ss(.15, .5, h) * ss(1.5, .9, h), ~solid & (cl < .4), 240, .9, lambda x, z: ("shells", R(.9, 1.5), wh, 0), False)
    st["weed"] = scatter(ss(.0, .15, h) * ss(.6, .35, h), (cl < .4), 160, 1.0, lambda x, z: ("seaweed", R(.9, 1.6), wh, 0), False)
    st["drift"] = scatter(ss(.3, .7, h) * ss(1.7, 1.2, h), ~solid & (cl < .4) & (sd > 0), 46, 2.0, lambda x, z: ("driftwood", R(.8, 1.4), wh, 0))
    wet = ((lake_e < 1.35) | (stream_d < 5)) & (h > -.45) & (h < .55)
    st["reeds"] = scatter(np.ones((N, N)), wet & ~solid & (rd > 1), 260, .8, lambda x, z: ("reeds", R(.8, 1.3), c(GRASSY), 0), False)
    st["lily"] = scatter(np.ones((N, N)), (lake_e < 1.05) & (h < -.35) & (h > -2.2), 70, 1.5, lambda x, z: ("lily", R(.9, 1.5), wh, R(.85, 1)), False)
    from scipy import ndimage as ndi
    m = ss(1.95, 2.35, h + .35 * n2) * ss(.62, .45, slope) * (1 - np.clip(sp.max(-1) * 1.6, 0, 1)) * ~solid * ss(26, 17, h)
    L.mask = np.clip(ndi.gaussian_filter(m.astype(float), .6), 0, 1)
    # islets
    for cx, cz, rad, top, rough in S.ISLETS:
        for _ in range(int(rad * .5) + 1):
            a, q = R(0, 6.28), R(0, rad * .45)
            x, z = cx + math.cos(a) * q, cz + math.sin(a) * q
            if L.y(x, z) > .8:
                L.multi["nature/" + ("palm_a" if R(0, 1) < .5 else "palm_b") if top < 4 else "nature/tree_pine_c"].append([x, z, R(0, 360), R(.8, 1.2), *c(PALM), 0])
    return st


def finish(L):
    """Give every scattered instance its ground height."""
    out = {}
    for a, v in L.multi.items():
        flo = a.endswith("lily")
        o = []
        for x, z, r, sc, cr, cg, cb, hue in v:
            y = 0.02 if flo else L.y(x, z)
            if any(k in a for k in ("tree_", "palm_", "rock_", "ore_", "bush")):      # sink a little on slopes
                y -= .12 * sc * abs(L.y(x + 1, z) - L.y(x - 1, z)) + .12 * sc * abs(L.y(x, z + 1) - L.y(x, z - 1))
            o.append([round(x, 2), round(y, 2), round(z, 2), round(r, 1), round(sc, 2), round(cr, 3), round(cg, 3), round(cb, 3), round(hue, 3)])
        out[a] = o
    return out
