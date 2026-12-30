# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland arsenal. Origin = right-hand grip, barrel points +Y, Z up. Deliberately chunky and toy-like."""
import numpy as np, math
from zkit import *

STEEL, DARK, BLACK = hexc("#9aa3c2"), hexc("#565b7a"), hexc("#2b2740")
WOOD, WOOD_D = hexc("#c4783d"), hexc("#8a4d28")
GOLD, ORANGE, RED = hexc("#ffc53a"), hexc("#ff7a30"), hexc("#e8404f")
FWD = (-90, 0, 0)


def empty(name, loc, col, parent=None):
    o = bpy.data.objects.new(name, None)
    o.location = loc
    o.empty_display_size = .03
    col.objects.link(o)
    return o


def done(M, muzzle, left=None, eject=(0.03, 0.02, 0.09), extra=None, scale=1.0, path="weapons/"):
    c = collection(M.name)
    if scale != 1.0:
        M.xform(M.pieces, scale=scale)
    groups = sorted({p['tag'] for p in M.pieces})
    full = M.pieces
    for g in groups:
        ps = [p for p in full if p['tag'] == g]
        org = (0, 0, 0)
        if extra and g in extra:
            org = tuple(np.array(extra[g]) * scale)
        ob = M.build(ps, g or M.name, ao_dist=.10, ao_strength=.9, rays=24, col=c, origin=org)
        ob.location = org
        print(M.name, g, tris(ob))
    empty("muzzle", tuple(np.array(muzzle) * scale), c)
    empty("grip_l", tuple(np.array(left) * scale), c) if left else None
    empty("eject", tuple(np.array(eject) * scale), c)
    export(c, path + M.name)
    return c


def grip(M, col, y=-.008, z=-.035, h=.145, tilt=14, w=.046, d=.064):
    M.box((w, d, h), (0, y, z), (-tilt, 0, 0), col, .014)
    M.box((w + .006, d + .008, .020), (0, y - math.sin(math.radians(tilt)) * h * .5, z - h * .5), (-tilt, 0, 0), BLACK, .006, seg=1)
    for i in range(3):
        M.box((w + .005, .010, h * .52), (0, y - .017 + i * .017, z - .003), (-tilt, 0, 0), col * .72, .003, seg=1)


def guard(M, y0=.030, y1=.105, z=.035, dz=.052, r=.0075):
    M.tube([(0, y0, z), (0, y0 + .012, z - dz * .8), (0, (y0 + y1) / 2, z - dz), (0, y1 - .010, z - dz * .8), (0, y1, z)], r, DARK, seg=6)
    M.tube([(0, y0 + .036, z + .008), (0, y0 + .042, z - .016), (0, y0 + .034, z - .034)], [.007, .007, .005], GOLD, seg=5)


def hole(M, y, z, r, x=0):
    M.cyl(r, .006, (x, y, z), FWD, BLACK, seg=10, bevel=0)


def pistol():
    M = Model("pistol")
    grip(M, WOOD)
    M.box((.040, .215, .034), (0, .085, .046), (0, 0, 0), DARK, .009, seg=1)
    M.box((.052, .262, .062), (0, .092, .090), (0, 0, 0), STEEL, .014)
    M.box((.056, .055, .050), (0, .190, .088), (0, 0, 0), STEEL * 1.08, .012, seg=1)
    for i in range(4):
        M.box((.056, .007, .046), (0, -.022 + i * .015, .092), (12, 0, 0), DARK, .002, seg=1)
    M.cyl(.019, .030, (0, .232, .092), FWD, DARK, seg=12, bevel=.004)
    hole(M, .2475, .092, .012)
    M.box((.012, .018, .020), (0, .208, .128), col=ORANGE, bevel=.004, seg=1, glow=.25)
    for x in (-.014, .014):
        M.box((.010, .016, .018), (x, -.022, .127), col=BLACK, bevel=.003, seg=1)
    M.prism([(-.045, .075), (-.022, .070), (-.030, .110), (-.052, .112)], .016, col=BLACK, bevel=.004, seg=1)
    M.box((.058, .036, .018), (0, .060, .094), col=BLACK, bevel=.004, seg=1)
    guard(M)
    return done(M, (0, .262, .092), (0, .015, -.03), (.03, .06, .10), scale=1.22)


def revolver():
    M = Model("revolver")
    M.prism([(-.030, .062), (.020, .060), (.018, .010), (-.020, -.060), (-.036, -.105), (-.076, -.110), (-.074, -.070), (-.052, .000)], .044, col=WOOD_D, bevel=.013)
    M.box((.050, .050, .014), (0, -.056, -.110), (-6, 0, 0), GOLD, .005, seg=1)
    M.box((.046, .150, .100), (0, .058, .078), col=STEEL, bevel=.014)
    M.cyl(.046, .086, (0, .062, .086), FWD, DARK, seg=12, bevel=.008)
    for i in range(6):
        a = math.radians(60 * i + 30)
        M.cyl(.0105, .089, (math.cos(a) * .042, .064, .086 + math.sin(a) * .042), FWD, STEEL * .9, seg=7, bevel=.002)
    M.cyl(.024, .235, (0, .245, .100), FWD, STEEL, seg=12, bevel=.006)
    M.cyl(.016, .190, (0, .222, .064), FWD, DARK, seg=9, bevel=.004)
    M.cyl(.031, .034, (0, .352, .100), FWD, GOLD, seg=12, bevel=.007)
    hole(M, .3705, .100, .017)
    M.box((.010, .034, .026), (0, .345, .138), col=ORANGE, bevel=.004, seg=1)
    M.box((.018, .200, .012), (0, .235, .126), col=DARK, bevel=.004, seg=1)
    M.prism([(-.022, .110), (-.006, .112), (-.016, .150), (-.050, .160), (-.048, .146)], .018, col=GOLD, bevel=.005, seg=1)
    guard(M, .030, .100, .030, .050)
    M.ball((.026, .014, .014), (0, -.046, -.040), col=GOLD, seg=8, rings=5)
    return done(M, (0, .385, .100), (0, .02, -.03), (.04, .06, .09), scale=1.18)


def smg():
    M = Model("smg")
    Y = hexc("#ffd02e")
    grip(M, BLACK, h=.135)
    M.box((.062, .300, .078), (0, .100, .078), col=Y, bevel=.016)
    M.box((.066, .080, .050), (0, .190, .076), col=BLACK, bevel=.012, seg=1)
    for i in range(4):
        M.box((.067, .016, .060), (0, .018 + i * .034, .080), (32, 0, 0), BLACK, .003, seg=1)
    M.cyl(.022, .110, (0, .295, .084), FWD, DARK, seg=11, bevel=.005)
    M.cyl(.031, .050, (0, .340, .084), FWD, STEEL, seg=11, bevel=.007)
    hole(M, .3665, .084, .016)
    # drum magazine
    M.cyl(.070, .056, (0, .145, -.030), (0, 90, 0), DARK, seg=16, bevel=.010)
    M.cyl(.046, .064, (0, .145, -.030), (0, 90, 0), RED, seg=12, bevel=.006)
    M.cyl(.014, .072, (0, .145, -.030), (0, 90, 0), GOLD, seg=8, bevel=.003)
    M.box((.040, .046, .060), (0, .145, .030), col=DARK, bevel=.008, seg=1)
    M.box((.020, .150, .014), (0, .085, .124), col=BLACK, bevel=.005, seg=1)
    M.box((.014, .020, .026), (0, .150, .136), col=ORANGE, bevel=.004, seg=1)
    # wire stock
    for x in (-.022, .022):
        M.tube([(x, -.045, .095), (x, -.170, .092), (x, -.185, .060), (x, -.180, .020)], .0085, STEEL, seg=6)
    M.box((.060, .018, .085), (0, -.182, .045), (4, 0, 0), BLACK, .008, seg=1)
    guard(M, .028, .092, .038, .048)
    return done(M, (0, .378, .084), (0, .215, .040), (.04, .09, .09), scale=1.12)


def shotgun():
    M = Model("shotgun")
    # stock
    M.prism([(-.010, .085), (-.075, .070), (-.300, .058), (-.305, -.070), (-.250, -.078), (-.080, .000), (-.030, -.030), (-.008, -.075), (.030, -.070), (.036, .030)], .050, col=WOOD, bevel=.015)
    M.box((.054, .024, .140), (0, -.305, -.006), col=RED, bevel=.009, seg=1)
    M.box((.060, .150, .072), (0, .068, .066), col=STEEL, bevel=.014)
    M.box((.064, .040, .030), (0, .075, .070), col=GOLD, bevel=.006, seg=1)
    for x in (-.0265, .0265):
        M.lathe([(0, .0), (.0265, .0), (.0265, .36), (.028, .40), (.038, .455), (.040, .462), (.034, .466), (.024, .455), (0, .44)], (x, .125, .085), FWD, DARK, seg=12)
        M.cyl(.025, .004, (x, .575, .085), FWD, BLACK, seg=10, bevel=0)
        M.tube([(x, .42, .085), (x, .44, .085)], .0305, GOLD, seg=12, caps=False)
    M.box((.018, .33, .012), (0, .31, .110), col=STEEL, bevel=.004, seg=1)
    M.ball(.012, (0, .565, .124), col=ORANGE, seg=7, rings=4, glow=.2)
    # pump
    M.box((.074, .150, .056), (0, .290, .046), col=WOOD_D, bevel=.017, tag="pump")
    for i in range(4):
        M.box((.078, .012, .050), (0, .240 + i * .033, .045), col=WOOD * .62, bevel=.004, seg=1, tag="pump")
    for i in range(3):      # shells on the side
        M.cyl(.013, .050, (.036, .035 + i * .030, .072), (0, 0, 0), RED, seg=8, bevel=.003)
        M.cyl(.0135, .014, (.036, .035 + i * .030, .045), (0, 0, 0), GOLD, seg=8, bevel=.002)
    guard(M, .034, .105, .032, .048)
    return done(M, (0, .600, .085), (0, .290, .030), (.05, .06, .08), extra={"pump": (0, .290, .046)})


def rifle():
    M = Model("rifle")
    G = hexc("#5fae5a")
    grip(M, BLACK, h=.135)
    M.box((.058, .300, .084), (0, .085, .074), col=G, bevel=.015)
    M.box((.062, .100, .046), (0, .085, .066), col=DARK, bevel=.008, seg=1)
    M.box((.056, .195, .062), (0, .315, .078), col=ORANGE, bevel=.016)
    for i in range(4):
        M.box((.060, .020, .016), (0, .250 + i * .040, .092), col=BLACK, bevel=.004, seg=1)
    M.cyl(.017, .200, (0, .480, .084), FWD, DARK, seg=10, bevel=.004)
    M.cyl(.028, .070, (0, .565, .084), FWD, STEEL, seg=11, bevel=.007)
    for z in (-1, 1):
        M.box((.062, .012, .010), (0, .565, .084 + z * .010), col=BLACK, bevel=.002, seg=1)
    hole(M, .6015, .084, .014)
    # banana mag
    M.tube([(0, .135, .040), (0, .142, -.020), (0, .165, -.080), (0, .205, -.130)], [.034, .034, .033, .031], DARK, seg=8, flat=.72)
    M.tube([(0, .200, -.124), (0, .212, -.140)], [.036, .036], GOLD, seg=8, flat=.72)
    # stock
    M.prism([(-.060, .105), (-.250, .098), (-.262, .090), (-.262, -.045), (-.225, -.048), (-.190, .020), (-.060, .040)], .044, col=G, bevel=.013)
    M.box((.050, .020, .140), (0, -.264, .024), col=BLACK, bevel=.008, seg=1)
    # carry-handle sight
    M.prism([(-.030, .112), (-.010, .150), (.110, .150), (.130, .112), (.112, .112), (.098, .132), (.008, .132), (-.008, .112)], .022, col=BLACK, bevel=.005, seg=1)
    M.box((.012, .018, .048), (0, .430, .118), col=BLACK, bevel=.004, seg=1)
    M.ball(.009, (0, .430, .146), col=ORANGE, seg=6, rings=4, glow=.2)
    guard(M, .028, .092, .034, .046)
    return done(M, (0, .615, .084), (0, .325, .035), (.04, .06, .08))


def sniper():
    M = Model("sniper")
    P = hexc("#4d86c6")
    M.prism([(.010, .078), (-.060, .072), (-.120, .085), (-.330, .080), (-.338, -.060), (-.290, -.066), (-.150, -.005), (-.060, -.020), (-.048, -.090), (.004, -.090), (.022, .020), (.330, .030), (.345, .055), (.330, .078)], .050, col=P, bevel=.014)
    M.box((.056, .022, .152), (0, -.340, .010), col=BLACK, bevel=.008, seg=1)
    M.box((.052, .120, .036), (0, -.215, .096), col=WOOD, bevel=.013, seg=1)
    M.box((.050, .250, .050), (0, .100, .092), col=STEEL, bevel=.012, seg=1)
    M.cyl(.020, .560, (0, .480, .095), FWD, DARK, seg=11, bevel=.004)
    M.box((.056, .090, .044), (0, .790, .095), col=STEEL, bevel=.012, seg=1)
    for i in range(3):
        M.box((.060, .012, .026), (0, .765 + i * .025, .095), col=BLACK, bevel=.003, seg=1)
    hole(M, .8365, .095, .014)
    # scope, huge
    M.lathe([(0, -.150), (.034, -.150), (.040, -.140), (.040, -.095), (.024, -.060), (.024, .060), (.044, .115), (.050, .125), (.050, .185), (.044, .190), (.040, .176), (0, .176)], (0, .095, .180), FWD, BLACK, seg=14)
    M.cyl(.041, .006, (0, .274, .180), FWD, hexc("#7fe3ff"), seg=14, bevel=0, glow=.35)
    M.cyl(.030, .006, (0, -.056, .180), FWD, hexc("#7fe3ff"), seg=12, bevel=0, glow=.35)
    M.cyl(.015, .040, (0, .095, .212), col=GOLD, seg=8, bevel=.003)
    M.cyl(.014, .034, (.030, .095, .180), (0, 90, 0), GOLD, seg=8, bevel=.003)
    for y in (.045, .150):
        M.box((.024, .024, .050), (0, y, .138), col=DARK, bevel=.005, seg=1)
    M.box((.044, .085, .070), (0, .150, .015), col=DARK, bevel=.010, seg=1)
    M.tube([(.025, .030, .100), (.070, .020, .092)], [.009, .009], STEEL, seg=6, tag="bolt")
    M.ball(.017, (.078, .018, .090), col=RED, seg=8, rings=5, tag="bolt")
    for sd in (1, -1):
        M.tube([(.012 * sd, .390, .072), (.030 * sd, .290, .050), (.032 * sd, .250, .046)], [.010, .008, .010], STEEL, seg=6)
    guard(M, .020, .092, .026, .044)
    return done(M, (0, .850, .095), (0, .255, .030), (.04, .06, .10), extra={"bolt": (.02, .03, .10)})


def minigun():
    M = Model("minigun")
    M.box((.150, .260, .150), (0, .120, .060), col=hexc("#e8553f"), bevel=.030)
    M.cyl(.092, .060, (0, .265, .060), FWD, DARK, seg=16, bevel=.012)
    M.box((.156, .070, .060), (0, .110, .062), col=GOLD, bevel=.012, seg=1)
    # rear spade grip with trigger, carry handle
    M.box((.050, .060, .130), (0, -.015, -.030), (-10, 0, 0), BLACK, .014)
    M.tube([(0, .020, .130), (0, .045, .205), (0, .165, .205), (0, .190, .130)], .017, BLACK, seg=8)
    M.box((.110, .050, .090), (0, -.025, .070), col=DARK, bevel=.014, seg=1)
    # ammo drum
    M.cyl(.105, .130, (-.125, .110, -.020), (0, 90, 0), hexc("#6f8f4a"), seg=18, bevel=.016)
    M.cyl(.075, .140, (-.125, .110, -.020), (0, 90, 0), hexc("#55703a"), seg=14, bevel=.010)
    M.ball((.012, .036, .032), (-.197, .110, -.010), col=hexc("#fdfbf2"), seg=9, rings=5)
    M.box((.010, .034, .018), (-.197, .110, -.040), col=hexc("#fdfbf2"), bevel=.004, seg=1)
    for y in (.097, .123):
        M.ball((.006, .009, .011), (-.208, y, -.010), col=BLACK, seg=6, rings=4)
    for i in range(5):      # belt
        M.box((.030, .018, .040), (-.075 + i * .004, .205, .000 + i * .018), (0, 24, 0), GOLD, .005, seg=1)
    # spinning barrels
    c = np.array([0, 0, .060])
    for i in range(6):
        a = math.radians(60 * i)
        x, z = math.cos(a) * .052, math.sin(a) * .052 + .060
        M.cyl(.0175, .400, (x, .480, z), FWD, STEEL, seg=8, bevel=.004, tag="spin")
        hole(M, .6825, z, .0115, x)
        M.pieces[-1]['tag'] = "spin"
    for y in (.330, .500, .640):
        M.cyl(.082, .026, (0, y, .060), FWD, DARK, seg=16, bevel=.007, tag="spin")
    M.cyl(.020, .350, (0, .460, .060), FWD, BLACK, seg=8, bevel=.004, tag="spin")
    return done(M, (0, .700, .060), (0, .105, .200), (.09, .12, .05), extra={"spin": (0, .300, .060)})


def launcher():
    M = Model("launcher")
    G = hexc("#4aa3a0")
    M.lathe([(0, -.330), (.060, -.330), (.105, -.345), (.110, -.335), (.074, -.250), (.070, -.20), (.070, .390), (.078, .400), (.086, .440), (.086, .470), (.074, .474), (.068, .440), (0, .40)], (0, .080, .115), FWD, G, seg=16)
    M.cyl(.066, .006, (0, .500, .115), FWD, BLACK, seg=14, bevel=0)
    for y in (-.080, .200):
        M.tube([(0, y, .115), (0, y + .030, .115)], .0745, GOLD, seg=16, caps=False)
    # shark mouth
    for sd in (1, -1):
        M.ball((.010, .024, .024), (.072 * sd, .400, .152), col=hexc("#fdfbf2"), seg=9, rings=5)
        M.ball((.008, .011, .012), (.080 * sd, .404, .150), col=BLACK, seg=7, rings=4)
        M.tube([(.062 * sd, .475, .092), (.071 * sd, .420, .092), (.072 * sd, .350, .108)], [.020, .017, .004], hexc("#7a1530"), seg=6)
        for i in range(5):
            M.box((.014, .017, .020), ((.074 - i * .0002) * sd, .462 - i * .024, .108 + max(0, i - 3) * .006), (180 + 0, 0, 0), hexc("#fdfbf2"), .004, seg=1, taper=(.6, .15))
            if i < 4:
                M.box((.014, .017, .018), (.074 * sd, .452 - i * .024, .078 + i * .004), (0, 0, 0), hexc("#fdfbf2"), .004, seg=1, taper=(.6, .15))
    M.box((.048, .060, .125), (0, -.006, -.020), (-12, 0, 0), BLACK, .014)
    M.box((.044, .046, .100), (0, .205, .005), (-6, 0, 0), WOOD, .013)
    M.box((.050, .130, .040), (0, .040, .046), col=DARK, bevel=.010, seg=1)
    M.box((.030, .070, .060), (.075, .060, .195), col=DARK, bevel=.009, seg=1)
    M.cyl(.020, .012, (.075, .100, .198), FWD, hexc("#7fe3ff"), seg=10, bevel=0, glow=.4)
    M.box((.060, .110, .030), (0, -.120, .040), (0, 0, 0), WOOD_D, .012, seg=1)
    guard(M, .028, .092, .034, .044)
    return done(M, (0, .580, .115), (0, .205, .000), (.04, .06, .10))


def flamer():
    M = Model("flamer")
    grip(M, BLACK, h=.130)
    M.box((.058, .230, .070), (0, .070, .066), col=hexc("#c8ccdc"), bevel=.018)      # it is a toaster
    for x in (-.013, .013):
        M.box((.009, .150, .012), (x, .075, .100), col=BLACK, bevel=.002, seg=1)
    M.box((.044, .100, .058), (-.0, .075, .128), (0, 0, 0), hexc("#d9924a"), .010, seg=1)
    M.box((.046, .080, .040), (-.0, .075, .128), (0, 0, 0), hexc("#f3c98a"), .006, seg=1)
    M.box((.020, .016, .028), (.034, .150, .070), col=RED, bevel=.005, seg=1)
    for sd in (1, -1):     # twin tanks underneath
        M.lathe([(0, -.105), (.024, -.100), (.034, -.080), (.034, .075), (.024, .096), (.012, .102), (.012, .118), (0, .118)], (.034 * sd, .185, .006), FWD, RED if sd > 0 else ORANGE, seg=11)
        M.tube([(.034 * sd, .165, .006), (.034 * sd, .185, .006)], .0365, GOLD, seg=11, caps=False)
    M.cyl(.019, .240, (0, .300, .072), FWD, DARK, seg=10, bevel=.004)
    M.lathe([(.022, .0), (.030, .010), (.030, .060), (.048, .100), (.050, .108), (.040, .108), (.026, .070), (0, .07)], (0, .400, .072), FWD, STEEL, seg=12)
    for i in range(6):
        a = math.radians(60 * i)
        M.box((.010, .030, .010), (math.cos(a) * .030, .435, .072 + math.sin(a) * .030), col=BLACK, bevel=.002, seg=1)
    M.tube([(0, .300, .035), (0, .440, .022), (0, .495, .032)], [.008, .008, .007], GOLD, seg=6)
    M.lathe([(0, 0), (.013, .008), (.016, .022), (.008, .046), (0, .064)], (0, .505, .032), (-70, 0, 0), hexc("#56c8ff"), seg=8, glow=.9)
    M.tube([(0, -.04, .075), (0, -.10, .060), (0, -.13, .000), (0, -.09, -.06)], .013, hexc("#3c3658"), seg=7)
    guard(M, .028, .090, .034, .044)
    return done(M, (0, .520, .072), (0, .200, -.010), (.04, .06, .08), scale=1.12)


def zapper():
    M = Model("zapper")
    T, PK, GL = hexc("#38c2b0"), hexc("#ff5ba0"), hexc("#8dfcff")
    M.prism([(-.022, .055), (.034, .055), (.022, -.050), (.006, -.108), (-.050, -.112), (-.052, -.090), (-.036, -.030)], .046, col=PK, bevel=.014)
    M.ball((.062, .120, .062), (0, .060, .090), col=T, seg=16, rings=10)
    M.lathe([(.040, 0), (.046, .006), (.046, .020), (.030, .028)], (0, .150, .090), FWD, GOLD, seg=14)
    M.cyl(.018, .190, (0, .245, .090), FWD, STEEL, seg=10, bevel=.004)
    for i, r in enumerate((.050, .042, .034)):
        M.tube([(0, .190 + i * .046, .090), (0, .204 + i * .046, .090)], r, PK if i % 2 == 0 else GOLD, seg=14)
    M.ball(.028, (0, .350, .090), col=GL, seg=10, rings=7, glow=.8)
    M.tube([(0, .372, .090), (0, .405, .090)], [.010, .005], GOLD, seg=7)
    M.ball((.030, .044, .034), (0, .040, .158), col=GL, seg=11, rings=7, glow=.6)
    M.lathe([(.030, 0), (.036, .004), (.036, .014), (.028, .018)], (0, .040, .134), (0, 0, 0), GOLD, seg=12)
    for a in (-1, 0, 1):          # rear fins
        M.prism([(-.030, .010), (-.100, .055), (-.105, .030), (-.050, -.010)], .012, (0, 0, .090), (0, a * 58, 0), PK, .004, seg=1)
    for i in range(3):
        M.ball(.010, (.056, .020 + i * .032, .098 - i * .003), col=[RED, GOLD, hexc("#7dff7a")][i], seg=7, rings=4, glow=.6)
    guard(M, .030, .095, .040, .050)
    return done(M, (0, .410, .090), (0, .015, -.03), (.04, .05, .10), scale=1.18)


def bat():
    M = Model("bat")
    M.lathe([(0, -.105), (.030, -.105), (.034, -.095), (.030, -.082), (.0185, -.070), (.0185, .100), (.024, .220), (.046, .420), (.052, .560), (.048, .620), (.030, .648), (0, .655)], col=WOOD, seg=12, paint=lambda v, n, c: c * (.78 + .22 * np.clip((v[:, 2:3]) / .5, 0, 1)))
    for i in range(6):
        M.tube([(0, 0, -.060 + i * .026), (0, 0, -.044 + i * .026)], .0215, RED if i % 2 == 0 else hexc("#fdfbf2"), seg=10, caps=False)
    rs = np.random.RandomState(2)
    for i in range(9):
        a, z = i * 2.4, .400 + i * .026
        d = np.array([math.cos(a), math.sin(a), .15])
        M.tube([d * .040 + [0, 0, z], d * .088 + [0, 0, z]], [.0065, .0045], STEEL, seg=5)
        M.tube([d * .086 + [0, 0, z], d * .092 + [0, 0, z]], .0115, STEEL * .8, seg=6)
    return done(M, (0, 0, .55))


def hammer():
    M = Model("hammer")
    M.lathe([(0, -.075), (.022, -.072), (.024, -.05), (.019, .0), (.018, .220), (0, .225)], col=WOOD, seg=10)
    M.lathe([(.0245, -.06), (.0255, -.055), (.0245, .06), (.020, .065)], col=RED, seg=10)
    M.box((.058, .120, .062), (0, .000, .245), col=DARK, bevel=.012)
    M.cyl(.042, .046, (0, .080, .245), FWD, STEEL, seg=12, bevel=.009)
    M.prism([(-.058, .270), (-.055, .222), (-.120, .205), (-.150, .175), (-.140, .225), (-.105, .262)], .044, col=STEEL, bevel=.008, seg=1)
    M.box((.062, .030, .066), (0, .010, .245), col=GOLD, bevel=.008, seg=1)
    return done(M, (0, .1, .245), scale=1.15)


def grenade():
    M = Model("grenade")
    M.clay(ell((0, 0, 0), (.058, .058, .070)).disp(lambda p: .006 * (np.cos(np.arctan2(p[..., 0], p[..., 1]) * 6) > .82) + .006 * (np.cos(p[..., 2] * 130) > .80)), (-.09, -.09, -.1), (.09, .09, .1), .0085, hexc("#5fae4a"), .35)
    M.cyl(.026, .030, (0, 0, .078), col=STEEL, seg=10, bevel=.005)
    M.tube([(0, .020, .092), (0, .062, .082), (0, .080, .040), (0, .078, -.015)], [.010, .011, .011, .009], STEEL * .9, seg=6, flat=.55)
    M.tube([(math.cos(a) * .026 - .030, 0, .094 + math.sin(a) * .026) for a in np.linspace(0, 6.283, 11)], .0055, GOLD, seg=5, caps=False)
    return done(M, (0, 0, .1), scale=1.15)


def rocket():
    M = Model("rocket")
    M.lathe([(0, -.140), (.032, -.140), (.038, -.120), (.038, .060), (.034, .100), (.018, .148), (0, .165)], (0, 0, 0), FWD, hexc("#fdfbf2"), seg=12)
    M.lathe([(.0385, .050), (.0350, .100), (.0185, .149), (0, .168)], (0, 0, 0), FWD, RED, seg=12)
    M.tube([(0, -.060, 0), (0, -.030, 0)], .040, RED, seg=12, caps=False)
    for i in range(4):
        M.prism([(-.060, .034), (-.145, .082), (-.165, .082), (-.140, .034)], .010, (0, 0, 0), (0, 90 * i + 45, 0), RED, .003, seg=1)
    M.cyl(.024, .016, (0, -.146, 0), FWD, BLACK, seg=10, bevel=.003)
    for sd in (1, -1):
        M.ball((.006, .013, .012), (.034 * sd, .085, .008), col=hexc("#fdfbf2"), seg=8, rings=4)
        M.ball((.005, .006, .007), (.039 * sd, .089, .008), col=BLACK, seg=6, rings=4)
    return done(M, (0, .16, 0), scale=1.25)


ALL = [pistol, revolver, smg, shotgun, rifle, sniper, minigun, launcher, flamer, zapper, bat, hammer, grenade, rocket]
