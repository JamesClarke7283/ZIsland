# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""ZIsland cast: survivors and zombies.  Facing +Y, character's right hand is +X, Z up.

Limbs are separate closed shapes that overlap at the joints. Shrinking a limb bone to zero in-game
makes the limb vanish and reveals the stump that is hidden inside it, which is how dismemberment works.
"""
import numpy as np, math
from zkit import *

BLOOD = hexc("#d81e3e")
BLOOD_D = hexc("#8f1230")
BONE = hexc("#fff3d6")
WHITE = hexc("#fdfbf2")
INK = hexc("#1d1428")


def blotch(amount=0.10, hue=(0.75, 0.62, 0.95), f=9.0, seed=0.0):
    """Skin mottling so zombies do not look like plain plastic."""
    hue = np.array(hue)

    def p(v, n, c):
        q = v * f + seed
        s = np.sin(q[:, 0] * 1.3 + 2 * np.sin(q[:, 2] * 0.9)) * np.sin(q[:, 1] * 1.7 + 1.3) * np.sin(q[:, 2] * 1.1 + np.sin(q[:, 0]))
        t = np.clip(s * 2.2 - 0.35, 0, 1)[:, None] * amount * 4
        return c * (1 - t) + c * hue * t
    return p


def fade(axis, lo, hi, dark=0.72, tint=(1, 1, 1)):
    """Vertical paint gradient: hand-painted look, darker toward `lo`."""
    tint = np.array(tint)

    def p(v, n, c):
        t = np.clip((v[:, axis] - lo) / (hi - lo), 0, 1)[:, None]
        return c * tint * (dark + (1 - dark) * t)
    return p


def both(*fs):
    def p(v, n, c):
        for f in fs:
            c = f(v, n, c)
        return c
    return p


class Rig:
    def __init__(s, **k):
        s.hip, s.knee, s.ankle, s.hipx = 0.80, 0.44, 0.10, 0.105
        s.spine, s.chest = 0.92, 1.10
        s.sh = (0.235, 0.0, 1.27)
        s.elbow, s.wrist = 0.98, 0.70
        s.neck = (0, 0.04, 1.36)
        s.jaw = (0, 0.06, 1.46)
        s.armx = 0.02
        for a, b in k.items():
            setattr(s, a, b)

    def bones(s):
        b = {"root": (None, (0, 0, 0)), "hips": ("root", (0, 0, s.hip)), "spine": ("hips", (0, 0, s.spine)),
             "chest": ("spine", (0, 0, s.chest)), "head": ("chest", s.neck), "jaw": ("head", s.jaw)}
        for sd, q in ((1, ".R"), (-1, ".L")):
            b["arm_u" + q] = ("chest", (s.sh[0] * sd, s.sh[1], s.sh[2]))
            b["arm_l" + q] = ("arm_u" + q, ((s.sh[0] + s.armx * .5) * sd, s.sh[1], s.elbow))
            b["hand" + q] = ("arm_l" + q, ((s.sh[0] + s.armx) * sd, s.sh[1], s.wrist))
            b["leg_u" + q] = ("hips", (s.hipx * sd, 0, s.hip))
            b["leg_l" + q] = ("leg_u" + q, (s.hipx * sd, 0, s.knee))
            b["foot" + q] = ("leg_l" + q, (s.hipx * sd, 0, s.ankle))
        return b


def q_(sd):
    return ".R" if sd > 0 else ".L"


def stump(M, at, r, bone, down=False, sideways=0):
    """Cartoon ham-bone stump: red meat disc with a clean white bone poking out."""
    rot = (180, 0, 0) if down else ((0, 138 * sideways, 0) if sideways else (0, 0, 0))
    k = len(M.pieces)
    M.ball((r, r, r * 0.55), col=BLOOD, seg=9, rings=4, bind=bone, tag="stump", occl=False)
    M.lathe([(0, r * .5), (r * .62, r * .5), (r * .8, r * .3)], col=hexc("#ff6b7d"), seg=9, bind=bone, tag="stump", occl=False)
    M.tube([(0, 0, r * .3), (0, 0, r * 0.95)], r * 0.25, BONE, seg=6, bind=bone, tag="stump", occl=False)
    for x in (-0.17, 0.17):
        M.ball(r * 0.25, (r * x, 0, r * 1.0), col=BONE, seg=6, rings=4, bind=bone, tag="stump", occl=False)
    M.xform(M.since(k), loc=at, rot=rot)


def arm(M, R, sd, rad=(0.05, 0.036, 0.040), col="#a6d374", hand=1.0, fingers=3, claw=0.9, res=0.017, ratio=0.26,
        region="skin", paint=None, curl=0.35, handcol=None):
    q = q_(sd)
    sx, sy, sz = R.sh[0] * sd, R.sh[1], R.sh[2]
    ex, wx = (R.sh[0] + R.armx * .5) * sd, (R.sh[0] + R.armx) * sd
    a = cap((sx, sy, sz), (ex, sy, R.elbow), rad[0], rad[1]).u(cap((ex, sy, R.elbow), (wx, sy, R.wrist), rad[1] * 1.12, rad[2]), 0.03)
    a = a.u(sph((ex, sy - 0.012, R.elbow), rad[1] * 1.2), 0.02)
    h = max(hand, 0.3)
    pz = R.wrist - 0.055 * h
    palm = ell((wx, sy + 0.005, pz), (0.036 * h, 0.046 * h, 0.058 * h))
    hs = a.u(palm, 0.035) if hand > 0 else a
    tips = []
    for i in range(fingers if hand > 0 else 0):
        t = (i / max(fingers - 1, 1) - 0.5)
        y0 = sy + t * 0.066 * h
        b0 = (wx, y0, pz - 0.035 * h)
        b1 = (wx - sd * curl * 0.035 * h, y0 + t * 0.022 * h, pz - 0.085 * h)
        b2 = (wx - sd * curl * 0.085 * h, y0 + t * 0.03 * h, pz - 0.125 * h * claw)
        hs = hs.u(cap(b0, b1, 0.0195 * h, 0.018 * h), 0.012).u(cap(b1, b2, 0.018 * h, 0.0155 * h), 0.006)
        tips.append((b2, b1))
    th0, th1 = (wx - sd * 0.012 * h, sy + 0.036 * h, pz + 0.005), (wx - sd * 0.040 * h, sy + 0.074 * h, pz - 0.05 * h)
    if hand > 0:
        hs = hs.u(cap(th0, th1, 0.021 * h, 0.018 * h), 0.014)
    mrg = 0.10 * h
    lo = (min(sx, wx) - rad[0] - mrg, sy - 0.10 * h - 0.03, pz - 0.19 * h)
    hi = (max(sx, wx) + rad[0] + mrg, sy + 0.13 * h + 0.03, sz + rad[0] + 0.03)
    bind = chain(2, [("arm_u" + q, 9), ("arm_l" + q, R.elbow), ("hand" + q, R.wrist)], 0.035)
    M.clay(hs, lo, hi, res, hexc(col), ratio, region=region, bind=bind, tag="arm" + q,
           paint=paint or both(blotch(), fade(2, pz - 0.1, R.elbow + 0.1, 0.80)))
    return tips


def nails(M, tips, sd, col="#5b4a3a", r=0.011):
    for b2, b1 in tips:
        d = np.array(b2) - np.array(b1)
        d /= np.linalg.norm(d)
        M.tube([np.array(b2) + d * 0.004, np.array(b2) + d * 0.018, np.array(b2) + d * 0.032], [r, r * .8, r * .15],
               hexc(col), seg=6, bind="hand" + q_(sd), tag="arm" + q_(sd))


def leg(M, R, sd, rad=(0.075, 0.058, 0.045), col="#a6d374", cloth=None, hem=0.24, cloth_grow=0.016, ragg=0.035, res=0.024, ratio=0.24,
        paint=None, region="skin", clothregion="pants", clothpaint=None, bare=True):
    q = q_(sd)
    x = R.hipx * sd
    s = cap((x, 0, R.hip), (x, 0.004, R.knee), rad[0], rad[1]).u(cap((x, 0.004, R.knee), (x, -0.004, R.ankle), rad[1], rad[2]), 0.02)
    bind = chain(2, [("leg_u" + q, 9), ("leg_l" + q, R.knee), ("foot" + q, R.ankle - 0.03)], 0.04)
    m = max(rad) + 0.05
    if bare and (cloth is None or hem > R.ankle + 0.05):
        s2 = s if cloth is None else s.cut(half(2, hem + 0.10))
        M.clay(s2, (x - m, -m, R.ankle - 0.06), (x + m, m, R.hip + m), res, hexc(col), ratio, region=region, bind=bind,
               tag="leg" + q, paint=paint or both(blotch(seed=2.0), fade(2, 0.05, R.knee, 0.82)))
    if cloth is not None:
        c = s.grow(cloth_grow)
        c = c.disp(lambda p: 0.006 * np.sin(p[..., 2] * 52 + np.sin(p[..., 0] * 40) * 1.5) * np.clip((R.knee + 0.16 - np.abs(p[..., 2] - R.knee) - R.knee) / 0.16, 0, 1))
        wob = ragged(ragg, 7, 0.3 * sd)
        c = c.cut(half(2, hem, -1, lambda p: wob(p - np.array([x, 0, 0]))))
        M.clay(c, (x - m, -m, hem - 0.09), (x + m, m, R.hip + m), res * 0.85, hexc(cloth), ratio * 0.95, region=clothregion, bind=bind,
               tag="leg" + q, paint=clothpaint or fade(2, 0.1, R.hip, 0.74))


def foot_bare(M, R, sd, s=1.0, col="#a6d374", res=0.018, ratio=0.30, region="skin"):
    q = q_(sd)
    x = R.hipx * sd
    f = ell((x, 0.045 * s, 0.045 * s), (0.05 * s, 0.105 * s, 0.045 * s)).u(ell((x, -0.045 * s, 0.045 * s), (0.043 * s, 0.05 * s, 0.045 * s)), 0.03)
    f = f.u(cap((x, -0.02, R.ankle + 0.03), (x, 0.0, 0.05), 0.043 * s), 0.03)
    for i in range(4):
        t = i / 3 - 0.5
        big = i == (0 if sd > 0 else 3)
        r = (0.026 if big else 0.018) * s
        f = f.u(sph((x + t * 0.082 * s, (0.152 - abs(t) * 0.03) * s, r), r), 0.010)
    f = f.cut(half(2, 0.004, -1), 0.01)
    M.clay(f, (x - 0.09 * s, -0.12 * s, -0.01), (x + 0.09 * s, 0.21 * s, R.ankle + 0.10), res, hexc(col), ratio, region=region,
           bind="foot" + q, tag="leg" + q, paint=fade(2, 0, 0.12, 0.72))


def shoe(M, R, sd, s=1.0, col="#6b4630", sole="#e8dcc0", res=0.020, ratio=0.28, high=0.0, lace=True):
    q = q_(sd)
    x = R.hipx * sd
    b = ell((x, 0.065 * s, 0.062 * s), (0.064 * s, 0.115 * s, 0.056 * s)).u(ell((x, -0.040 * s, 0.075 * s), (0.055 * s, 0.062 * s, 0.07 * s)), 0.05)
    b = b.u(cap((x, -0.028, 0.07), (x, -0.012, R.ankle + 0.045 + high), 0.054 * s, 0.056 * s), 0.03)
    b = b.cut(half(2, 0.026 * s, -1), 0.012).cut(half(2, R.ankle + 0.06 + high, 1), 0.012)
    M.clay(b, (x - 0.1 * s, -0.14 * s, 0.0), (x + 0.1 * s, 0.22 * s, R.ankle + 0.14 + high), res, hexc(col), ratio, bind="foot" + q,
           tag="leg" + q, paint=fade(2, 0, 0.13, 0.72))
    sl = ell((x, 0.040 * s, 0.018 * s), (0.071 * s, 0.150 * s, 0.05 * s)).cut(half(2, 0.036 * s, 1), 0.008).cut(half(2, 0.002, -1), 0.008)
    M.clay(sl, (x - 0.1 * s, -0.2 * s, -0.01), (x + 0.1 * s, 0.22 * s, 0.05 * s), res, hexc(sole), ratio, bind="foot" + q, tag="leg" + q)
    if lace:
        for i in range(2):
            M.tube([(x - 0.03 * s, (0.045 + i * 0.036) * s, (0.113 - i * 0.012) * s), (x, (0.050 + i * 0.036) * s, (0.121 - i * 0.012) * s),
                    (x + 0.03 * s, (0.045 + i * 0.036) * s, (0.113 - i * 0.012) * s)], 0.0085 * s, hexc(sole), seg=5, bind="foot" + q, tag="leg" + q)


def eye(M, c, r, look=(0, 1, 0), pupil=0.30, white="#fffdf0", iris=None, bone="head", lid=None, lidrot=0, lidcol="#7faa55", lidregion="skin", squint=0.0, glow=0.0):
    """Bulging cartoon eyeball with a floating pupil, highlight and optional heavy eyelid."""
    c = np.array(c, float)
    look = np.array(look, float)
    look /= np.linalg.norm(look)
    M.ball(r, c, col=hexc(white), seg=14, rings=8, bind=bone, tag="head", glow=glow)
    rx = -math.degrees(math.asin(np.clip(look[2], -1, 1)))
    # orient +Z of the disc to the look direction
    yaw = math.degrees(math.atan2(-look[0], look[1]))
    pit = -90 + math.degrees(math.asin(np.clip(look[2], -1, 1)))
    if iris:
        M.ball((r * pupil * 1.7, r * pupil * 1.7, r * 0.12), c + look * r * 0.94, (pit, 0, yaw), hexc(iris), seg=12, rings=4, bind=bone, tag="head", glow=glow)
    M.ball((r * pupil, r * pupil, r * 0.12), c + look * r * (0.985 if iris else 0.95), (pit, 0, yaw), INK, seg=10, rings=4, bind=bone, tag="head")
    hl = c + look * r * 1.03 + np.array([r * pupil * 0.45, 0, r * pupil * 0.55])
    M.ball(r * pupil * 0.30, hl, col=WHITE, seg=6, rings=4, bind=bone, tag="head", glow=0.4)
    if lid is not None:
        # dome over the eye; lid > 0 closes past the equator, lid < 0 opens; lidrot = angry/sad tilt
        k = len(M.pieces)
        M.ball(r * 1.10, (0, 0, 0), col=hexc(lidcol), seg=14, rings=5, top=0.5, region=lidregion, bind=bone, tag="head")
        M.xform(M.since(k), rot=(-lid, lidrot, 0))
        M.xform(M.since(k), loc=c)


def tooth(M, at, w, h, rot=(0, 0, 0), bone="head", col="#fff2c4", tag="head"):
    M.box((w, w * 0.62, h), at, rot, hexc(col), bevel=w * 0.26, seg=1, taper=(0.72, 0.8), bind=bone, tag=tag)


def finish(M, R, name, path, gibs=True, extra=None):
    """Skin the body, split out gib meshes and export."""
    c = collection(name)
    arm_ob = armature(name + "_rig", R.bones(), c)
    body = M.build([p for p in M.pieces if p['tag'] != "gibcap"], name + "_body", ao_dist=0.34, ao_strength=1.05, rays=30, floor=-0.02, col=c)
    skin(body, arm_ob)
    print(name, "tris", tris(body))
    if gibs:
        for g, tags, bone, org, face in (("head", ("head", "jaw"), "head", R.neck, "down"),
                                         ("arm", ("arm.R",), "arm_u.R", (R.sh[0], R.sh[1], R.sh[2]), "up"),
                                         ("leg", ("leg.R",), "leg_l.R", (R.hipx, 0, R.knee), "up")):
            ps = [dict(p) for p in M.pieces if p['tag'] in tags]
            if g == "leg":      # keep only what is below the knee
                keep = []
                for p in ps:
                    if p['v'][:, 2].min() > R.knee - 0.02:
                        continue
                    z = p['v'].copy()
                    top = z[:, 2] > R.knee
                    z[top, 2] = R.knee
                    ctr = np.array([R.hipx, 0])
                    z[top, :2] = ctr + (z[top, :2] - ctr) * 0.9
                    p['v'] = z
                    keep.append(p)
                ps = keep
            for p in ps:
                p['bind'] = None
            n0 = len(M.pieces)
            r = dict(head=0.085, arm=0.055, leg=0.058)[g]
            if g == "head":
                stump(M, (org[0], org[1] - 0.01, org[2] + 0.045), r, None, down=True)
            else:
                stump(M, (org[0], org[1], org[2] + (0.02 if g == "arm" else 0.0)), r, None)
            ps += M.pieces[n0:]
            del M.pieces[n0:]
            allv = np.concatenate([p['v'] for p in ps])
            ctr = (allv.min(0) + allv.max(0)) / 2
            save = M.pieces
            M.pieces = ps
            M.build(ps, "gib_" + g, ao_dist=0.2, ao_strength=0.8, rays=18, col=c, origin=ctr)
            M.pieces = save
    if extra:
        extra(c)
    export(c, path)
    return c


# ============================================================= Zombies
SK = "#a9d67a"


def zombie_walker():
    M, R = Model("z_walker"), Rig(neck=(0, 0.035, 1.39), jaw=(0, 0.03, 1.56))
    # --- skull with sunken cheeks and a heavy brow
    h = ell((0, 0.03, 1.725), (0.240, 0.245, 0.205)).u(ell((0, 0.085, 1.570), (0.170, 0.175, 0.130)), 0.10)
    h = h.u(cap((-0.15, 0.225, 1.785), (0.15, 0.225, 1.762), 0.040), 0.05)
    h = h.u(ell((0.140, 0.16, 1.585), (0.052, 0.06, 0.045)).mirx(), 0.05)
    h = h.sub(ell((0.182, 0.13, 1.500), (0.045, 0.09, 0.06)).mirx(), 0.05)
    h = h.sub(sph((0.102, 0.255, 1.688), 0.082), 0.03).sub(sph((-0.108, 0.245, 1.694), 0.100), 0.03)
    h = h.u(ell((0, 0.265, 1.612), (0.032, 0.048, 0.034)), 0.025)
    h = h.sub(sph((0.015, 0.305, 1.603), 0.012).mirx(), 0.006)
    h = h.u(ell((0.242, -0.005, 1.665), (0.030, 0.056, 0.078), (0, 14, -18)), 0.025).u(ell((-0.242, -0.005, 1.665), (0.030, 0.054, 0.076), (0, -14, 18)), 0.025)
    h = h.sub(ell((-0.285, 0.02, 1.725), (0.05, 0.035, 0.03)), 0.01)
    h = h.sub(ell((0, 0.235, 1.490), (0.128, 0.14, 0.070)), 0.02)
    h = h.sub(ell((-0.10, 0.02, 1.930), (0.110, 0.120, 0.065), (0, -22, 0)), 0.012)
    M.clay(h, (-0.33, -0.27, 1.40), (0.33, 0.36, 1.97), 0.0195, hexc(SK), 0.27, region="skin", bind="head", tag="head",
           paint=both(blotch(0.12, f=8), fade(2, 1.42, 1.80, 0.84)))
    # brain peeking out of the cracked skull
    br = ell((-0.088, 0.02, 1.860), (0.110, 0.122, 0.078), (0, -22, 0)).disp(
        lambda p: 0.010 * np.sin(p[..., 0] * 80 + 2.2 * np.sin(p[..., 1] * 44)) * np.cos(p[..., 1] * 34)).cut(half(2, 1.83, -1))
    M.clay(br, (-0.25, -0.15, 1.80), (0.06, 0.18, 1.99), 0.0145, hexc("#ff8fb0"), 0.36, bind="head", tag="head")
    # mouth interior, teeth
    M.ball((0.118, 0.100, 0.066), (0, 0.170, 1.500), col=hexc("#5a1029"), seg=12, rings=6, bind="head", tag="head")
    for x, w, hh, r in ((-0.080, 0.038, 0.046, 6), (-0.030, 0.044, 0.060, -4), (0.026, 0.040, 0.042, 5), (0.082, 0.040, 0.064, -8)):
        tooth(M, (x, 0.268 - abs(x) * 0.42, 1.556 - hh * 0.42), w, hh, (180, r, 0))
    # eyes: one too big, one too small
    eye(M, (0.100, 0.226, 1.685), 0.074, (-0.14, 1, -0.10), 0.30, lid=-14, lidrot=-16, lidcol="#86b45c")
    eye(M, (-0.108, 0.212, 1.694), 0.095, (0.08, 1, -0.02), 0.22, lid=-34, lidrot=14, lidcol="#86b45c")
    # stringy hair
    for x, y, a, l in ((0.10, -0.02, 20, 0.15), (0.15, -0.08, 45, 0.17), (0.05, -0.12, -5, 0.16), (0.13, 0.05, 32, 0.11)):
        z0 = 1.905 - x * 0.35
        M.tube([(x, y, z0), (x + l * .35 * math.sin(math.radians(a)), y - 0.02, z0 + l * 0.42), (x + l * math.sin(math.radians(a)), y - 0.06, z0 + l * 0.40)],
               [0.018, 0.015, 0.003], hexc("#4b3a52"), seg=5, region="hair", bind="head", tag="head")
    # --- hanging jaw on its own bone
    j = ell((0, 0.135, 1.432), (0.128, 0.132, 0.052)).sub(ell((0, 0.150, 1.480), (0.098, 0.112, 0.050)), 0.012)
    j = j.u(ell((0, 0.235, 1.418), (0.056, 0.036, 0.040)), 0.04).u(cap((0.118, 0.07, 1.445), (0.128, 0.03, 1.530), 0.024).mirx(), 0.03)
    M.clay(j, (-0.18, -0.03, 1.34), (0.18, 0.31, 1.58), 0.019, hexc(SK), 0.30, region="skin", bind="jaw", tag="jaw", paint=fade(2, 1.37, 1.49, 0.80))
    M.ball((0.092, 0.100, 0.028), (0, 0.145, 1.446), col=hexc("#5a1029"), seg=10, rings=4, bind="jaw", tag="jaw")
    for x, w, hh, r in ((-0.064, 0.040, 0.052, -8), (0.012, 0.036, 0.038, 4), (0.068, 0.040, 0.058, 9)):
        tooth(M, (x, 0.250 - abs(x) * 0.42, 1.450 + hh * 0.42), w, hh, (0, r, 0), bone="jaw", tag="jaw")
    M.tube([(0.02, 0.12, 1.458), (0.03, 0.215, 1.472), (0.044, 0.288, 1.435), (0.050, 0.296, 1.365)], [0.036, 0.042, 0.038, 0.024],
           hexc("#f0607f"), seg=7, flat=0.5, bind="jaw", tag="jaw")
    # --- neck and hunched torso
    M.tube([(0, -0.01, 1.22), (0, 0.012, 1.34), (0, 0.03, 1.525)], [0.080, 0.062, 0.058], hexc(SK), seg=9, region="skin", bind="chest", paint=fade(2, 1.30, 1.44, 0.8))
    t = ell((0, 0.0, 1.155), (0.205, 0.130, 0.165)).u(ell((0, 0.012, 0.955), (0.165, 0.118, 0.150)), 0.10)
    t = t.u(cap((-0.17, 0, 1.262), (0.17, 0, 1.262), 0.066), 0.06).u(ell((0, -0.055, 1.20), (0.14, 0.10, 0.13)), 0.05)
    tb = chain(2, [("chest", 9), ("spine", 1.06), ("hips", 0.90)], 0.07)
    wob = ragged(0.030, 9)
    sh = t.grow(0.016).disp(lambda p: 0.005 * np.sin(p[..., 2] * 60 + 5 * p[..., 0])).cut(half(2, 0.855, -1, wob), 0.004)
    sh = sh.sub(ell((0.13, 0.115, 1.045), (0.062, 0.075, 0.075), (0, 0, -20)).disp(lambda p: 0.012 * np.sin(p[..., 2] * 90)), 0.006)
    M.clay(sh, (-0.30, -0.22, 0.80), (0.30, 0.22, 1.38), 0.0215, hexc("#f4efe2"), 0.27, region="shirt", bind=tb, paint=fade(2, 0.82, 1.3, 0.76))
    # exposed ribs through the shirt hole
    M.ball((0.064, 0.034, 0.072), (0.124, 0.090, 1.045), (0, 0, -24), BLOOD_D, seg=10, rings=6, bind=tb)
    for i in range(3):
        z = 1.085 - i * 0.040
        M.tube([(0.070, 0.128, z - 0.006), (0.112, 0.134, z + 0.004), (0.155, 0.112, z), (0.182, 0.078, z - 0.012)], [0.010, 0.0125, 0.012, 0.009], BONE, seg=5, bind=tb)
    # collar and loosened tie
    for sd in (1, -1):
        M.box((0.092, 0.018, 0.056), (0.052 * sd, 0.108, 1.322), (-28, 14 * sd, -24 * sd), hexc("#fffaf0"), 0.007, seg=1, region="shirt", bind="chest")
    tie = hexc("#e2495b")
    M.box((0.050, 0.034, 0.046), (0.006, 0.137, 1.280), (-14, 0, 6), tie, 0.010, seg=1, taper=(1.25, 1), region="accent", bind="chest")
    M.prism([(-0.008, 0.0), (0.008, 0.0), (0.010, -0.26), (0.0, -0.33), (-0.010, -0.26)], 0.078, (0.012, 0.160, 1.266), (4, 0, 5), tie, 0.007, seg=1, region="accent", bind=tb)
    # --- hips, belt, legs
    p = ell((0, 0.0, 0.815), (0.162, 0.118, 0.095)).u(cap((-0.09, 0, 0.77), (0.09, 0, 0.77), 0.088), 0.05)
    M.clay(p, (-0.25, -0.2, 0.66), (0.25, 0.2, 0.93), 0.027, hexc("#cfc6bd"), 0.30, region="pants", bind="hips", paint=fade(2, 0.6, 0.9, 0.80))
    M.lathe([(0.158, 0.862), (0.171, 0.866), (0.171, 0.898), (0.158, 0.902)], col=hexc("#4a3040"), seg=14, squash=(1, 0.745), bind="hips")
    M.box((0.056, 0.022, 0.050), (0, 0.130, 0.881), col=hexc("#ffc94a"), bevel=0.008, seg=1, bind="hips")
    leg(M, R, 1, cloth="#cfc6bd", hem=0.205)
    leg(M, R, -1, cloth="#cfc6bd", hem=0.300, ragg=0.05)
    shoe(M, R, 1, 1.06, "#7a5136")
    foot_bare(M, R, -1, 1.12, SK)
    # --- arms with ragged sleeves
    for sd, slv in ((1, 1.085), (-1, 1.145)):
        nails(M, arm(M, R, sd, col=SK, hand=1.36), sd)
        x = R.sh[0] * sd
        w2 = ragged(0.026, 6, 0.2 * sd)
        s = cap((x - 0.012 * sd, 0, 1.268), (x + 0.012 * sd, 0, 1.05), 0.074, 0.068).cut(half(2, slv, -1, lambda p, x=x: w2(p - np.array([x, 0, 0]))), 0.004)
        M.clay(s, (x - 0.12, -0.12, slv - 0.06), (x + 0.12, 0.12, 1.37), 0.0195, hexc("#f4efe2"), 0.30, region="shirt", bind="arm_u" + q_(sd), tag="arm" + q_(sd),
               paint=fade(2, 1.05, 1.3, 0.80))
    stumps(M, R, 0.070, 0.060, neck_z=0.155, shx=0.008)
    return finish(M, R, "z_walker", "characters/z_walker")


def stumps(M, R, rn, ra, rk=0.054, neck_z=0.045, shx=0.0):
    """Hidden inside the joints until a limb goes missing."""
    stump(M, (R.neck[0], R.neck[1] - 0.012, R.neck[2] + neck_z), rn, "chest")
    for sd in (1, -1):
        stump(M, ((R.sh[0] + shx) * sd, R.sh[1], R.sh[2]), ra, "chest", sideways=sd)
        stump(M, (R.hipx * sd, 0.004, R.knee + 0.012), rk, "leg_u" + q_(sd), down=True)
        stump(M, (R.hipx * sd, 0, R.hip - 0.055), rk * 1.18, "hips", down=True)


def band(M, z, rx, ry, h, col, bone, seg=16, cy=0.0, tag="", tilt=0.0, region="none", thick=0.012):
    k = len(M.pieces)
    M.lathe([(1.0, -h / 2), (1.0 + thick / rx, -h * .3), (1.0 + thick / rx, h * .3), (1.0, h / 2)], col=hexc(col), seg=seg, squash=(rx, ry), bind=bone, tag=tag, region=region)
    M.xform(M.since(k), rot=(tilt, 0, 0))
    M.xform(M.since(k), loc=(0, cy, z))


def zombie_runner():
    """The Jogger: all legs, all teeth, no brakes."""
    SKN = "#8fd6b4"
    M = Model("z_runner")
    R = Rig(hip=0.86, knee=0.47, ankle=0.10, hipx=0.088, spine=0.98, chest=1.13, sh=(0.190, 0, 1.285), elbow=0.99, wrist=0.71,
            neck=(0, 0.04, 1.385), jaw=(0, 0.03, 1.555))
    h = ell((0, 0.02, 1.735), (0.190, 0.215, 0.215)).u(ell((0, 0.085, 1.565), (0.150, 0.150, 0.105)), 0.09)
    h = h.u(ell((0, 0.255, 1.640), (0.026, 0.070, 0.030), (-18, 0, 0)), 0.025)
    h = h.sub(sph((0.082, 0.235, 1.715), 0.082).mirx(), 0.02)
    h = h.u(ell((0.198, -0.01, 1.665), (0.028, 0.050, 0.085), (0, 22, -18)).mirx(), 0.02)
    h = h.sub(ell((0, 0.225, 1.525), (0.138, 0.11, 0.046)), 0.012)
    M.clay(h, (-0.29, -0.24, 1.42), (0.29, 0.37, 1.99), 0.0195, hexc(SKN), 0.27, region="skin", bind="head", tag="head", paint=both(blotch(0.10, f=9, seed=4), fade(2, 1.42, 1.8, 0.85)))
    M.ball((0.128, 0.085, 0.045), (0, 0.170, 1.527), col=hexc("#5a1029"), seg=12, rings=6, bind="head", tag="head")
    for i in range(6):
        a = (i - 2.5) / 2.5
        tooth(M, (a * 0.100, 0.252 - abs(a) ** 2 * 0.055, 1.542), 0.034, 0.040 + 0.012 * ((i * 7) % 3), (180, 0, -a * 26))
    eye(M, (0.082, 0.205, 1.715), 0.080, (-0.10, 1, 0.02), 0.16, lid=-58, lidrot=-10, lidcol="#6fb494")
    eye(M, (-0.082, 0.205, 1.715), 0.080, (0.12, 1, 0.10), 0.16, lid=-58, lidrot=10, lidcol="#6fb494")
    j = ell((0, 0.120, 1.455), (0.112, 0.128, 0.046)).sub(ell((0, 0.135, 1.500), (0.085, 0.105, 0.045)), 0.012).u(ell((0, 0.225, 1.445), (0.045, 0.034, 0.036)), 0.035)
    j = j.u(cap((0.100, 0.06, 1.470), (0.108, 0.02, 1.545), 0.021).mirx(), 0.03)
    M.clay(j, (-0.16, -0.03, 1.37), (0.16, 0.30, 1.59), 0.019, hexc(SKN), 0.30, region="skin", bind="jaw", tag="jaw", paint=fade(2, 1.39, 1.50, 0.82))
    M.ball((0.082, 0.090, 0.024), (0, 0.130, 1.468), col=hexc("#5a1029"), seg=10, rings=4, bind="jaw", tag="jaw")
    for i in range(5):
        a = (i - 2) / 2
        tooth(M, (a * 0.080, 0.232 - abs(a) ** 2 * 0.055, 1.486), 0.034, 0.036 + 0.010 * ((i * 5) % 3), (0, 0, -a * 24), bone="jaw", tag="jaw")
    # sweatband + spiky hair
    band(M, 1.835, 0.186, 0.208, 0.050, "#ff5b6e", "head", cy=0.012, tag="head", tilt=10)
    for x, y, a, b, l in ((0, 0.10, 0, 20, .13), (0.05, 0.04, 18, 5, .16), (-0.05, 0.04, -18, 5, .15), (0, -0.03, 0, -10, .18), (0.08, -0.06, 32, -20, .15), (-0.08, -0.06, -32, -20, .15), (0, -0.12, 0, -38, .17)):
        d = np.array([math.sin(math.radians(a)), math.sin(math.radians(b)), 0.95])
        o = np.array([x, y, 1.935 - abs(x) * .4 - max(0, -y) * .35])
        M.tube([o - d * .03, o + d * l * .5, o + d * l], [0.034, 0.024, 0.003], hexc("#5a3f8f"), seg=6, region="hair", bind="head", tag="head")
    M.tube([(0, -0.02, 1.24), (0, 0.01, 1.36), (0, 0.025, 1.535)], [0.062, 0.048, 0.046], hexc(SKN), seg=8, region="skin", bind="chest", paint=fade(2, 1.3, 1.45, .8))
    t = ell((0, -0.005, 1.175), (0.158, 0.108, 0.145)).u(ell((0, 0.008, 0.985), (0.112, 0.088, 0.125)), 0.09).u(cap((-0.135, 0, 1.278), (0.135, 0, 1.278), 0.052), 0.05)
    tb = chain(2, [("chest", 9), ("spine", 1.09), ("hips", 0.94)], 0.06)
    M.clay(t, (-0.24, -0.16, 0.84), (0.24, 0.16, 1.37), 0.026, hexc(SKN), 0.30, region="skin", bind=tb, paint=blotch(seed=7))
    v = t.grow(0.014).cut(half(2, 0.90, -1, ragged(0.022, 8)), 0.003).sub(ell((0.205, 0, 1.30), (0.075, 0.12, 0.13)).mirx(), 0.01).sub(ell((0, 0.05, 1.375), (0.075, 0.14, 0.10)), 0.01)
    M.clay(v, (-0.23, -0.16, 0.85), (0.23, 0.17, 1.35), 0.0195, hexc("#f7f1e4"), 0.27, region="shirt", bind=tb, paint=fade(2, 0.88, 1.25, 0.8))
    M.box((0.115, 0.016, 0.085), (0.0, 0.118, 1.135), (6, 0, 0), WHITE, 0.006, seg=1, bind="chest")
    for x in (-0.026, 0.026):
        M.box((0.018, 0.012, 0.052), (x, 0.129, 1.136), (6, 0, 0), hexc("#33224a"), 0.003, seg=1, bind="chest")
    p = ell((0, 0, 0.875), (0.128, 0.098, 0.085)).u(cap((-0.07, 0, 0.83), (0.07, 0, 0.83), 0.075), 0.04)
    M.clay(p, (-0.2, -0.15, 0.74), (0.2, 0.15, 0.97), 0.026, hexc("#e9e2d6"), 0.30, region="pants", bind="hips")
    for sd in (1, -1):
        x = R.hipx * sd
        leg(M, R, sd, (0.066, 0.049, 0.038), SKN)
        c = cap((x, 0, R.hip), (x, 0.003, 0.62), 0.082, 0.082).cut(half(2, 0.62, -1), 0.004)
        M.clay(c, (x - 0.12, -0.12, 0.58), (x + 0.12, 0.12, 0.96), 0.024, hexc("#e9e2d6"), 0.30, region="pants", bind="leg_u" + q_(sd), tag="leg" + q_(sd), paint=fade(2, .6, .85, .8))
        M.tube([(x, -0.004, 0.115), (x, 0, 0.235)], [0.050, 0.052], WHITE, seg=9, bind="leg_l" + q_(sd), tag="leg" + q_(sd))
        M.tube([(x, 0, 0.196), (x, 0, 0.212)], [0.0545, 0.0545], hexc("#ff5b6e"), seg=9, caps=False, bind="leg_l" + q_(sd), tag="leg" + q_(sd))
        shoe(M, R, sd, 1.08, "#ff7a45", "#fff8ea")
        nails(M, arm(M, R, sd, (0.042, 0.030, 0.034), SKN, hand=1.22, claw=1.1), sd)
    band(M, 0.765, 0.036, 0.036, 0.05, "#ff5b6e", "arm_l.R", seg=9, tag="arm.R")
    for p_ in M.pieces[-1:]:
        p_['v'][:, 0] += R.sh[0] + R.armx
    stumps(M, R, 0.060, 0.047, 0.046, neck_z=0.165, shx=0.006)
    return finish(M, R, "z_runner", "characters/z_runner")


def zombie_brute():
    """The Bouncer: a fridge with fists. Tiny head, enormous everything else."""
    SKN = "#b7c777"
    M = Model("z_brute")
    R = Rig(hip=0.78, knee=0.43, ankle=0.12, hipx=0.185, spine=0.95, chest=1.25, sh=(0.50, 0.0, 1.60), elbow=1.10, wrist=0.64, armx=0.05,
            neck=(0, 0.13, 1.70), jaw=(0, 0.16, 1.86))
    hz = 1.93
    h = ell((0, 0.20, hz + .03), (0.165, 0.175, 0.150)).u(ell((0, 0.255, hz - .085), (0.160, 0.145, 0.095)), 0.07)
    h = h.u(cap((-0.12, 0.345, hz + .055), (0.12, 0.345, hz + .055), 0.042), 0.035).u(ell((0, 0.385, hz - .015), (0.042, 0.042, 0.032)), 0.02)
    h = h.sub(sph((0.066, 0.365, hz + .005), 0.045).mirx(), 0.02).u(ell((0.170, 0.17, hz - .01), (0.026, 0.044, 0.052), (0, 10, -16)).mirx(), 0.02)
    h = h.sub(ell((0, 0.385, hz - .105), (0.110, 0.09, 0.040)), 0.012)
    M.clay(h, (-0.24, -0.02, 1.72), (0.24, 0.47, 2.14), 0.0185, hexc(SKN), 0.27, region="skin", bind="head", tag="head", paint=both(blotch(0.10, f=8, seed=9), fade(2, 1.75, 2.0, .84)))
    M.ball((0.100, 0.075, 0.040), (0, 0.330, hz - .105), col=hexc("#5a1029"), seg=10, rings=5, bind="head", tag="head")
    eye(M, (0.066, 0.340, hz + .008), 0.046, (-0.10, 1, -0.05), 0.30, lid=-22, lidrot=-24, lidcol="#8f9e55")
    eye(M, (-0.066, 0.340, hz + .008), 0.046, (0.10, 1, -0.05), 0.30, lid=-22, lidrot=24, lidcol="#8f9e55")
    for i in range(3):   # stitches across the scalp
        M.tube([(0.035 + i * .035, 0.300 - i * .05, hz + .150 - i * .012), (0.075 + i * .035, 0.270 - i * .05, hz + .140 - i * .014)], 0.008, INK, seg=5, bind="head", tag="head")
    M.tube([(0.045, 0.31, hz + .150), (0.085, 0.24, hz + .150), (0.135, 0.17, hz + .118)], 0.008, INK, seg=5, bind="head", tag="head")
    j = ell((0, 0.275, hz - .170), (0.172, 0.158, 0.072)).sub(ell((0, 0.300, hz - .110), (0.125, 0.125, 0.058)), 0.015).u(ell((0, 0.400, hz - .175), (0.090, 0.040, 0.052)), 0.05)
    M.clay(j, (-0.24, 0.05, hz - .29), (0.24, 0.50, hz - .02), 0.020, hexc(SKN), 0.30, region="skin", bind="jaw", tag="jaw", paint=fade(2, 1.68, 1.84, .82))
    for x, w, hh in ((-0.088, 0.052, 0.090), (-0.030, 0.040, 0.044), (0.026, 0.040, 0.038), (0.088, 0.052, 0.082)):
        tooth(M, (x, 0.412 - abs(x) * .35, hz - .128 + hh * .40), w, hh, (6, x * 60, 0), bone="jaw", tag="jaw")
    # torso: barrel chest, gut and a mountain of trapezius
    t = ell((0, -0.02, 1.42), (0.445, 0.300, 0.330)).u(ell((0, 0.055, 1.06), (0.350, 0.300, 0.285)), 0.16)
    t = t.u(cap((-0.43, -0.02, 1.60), (0.43, -0.02, 1.60), 0.150), 0.12).u(ell((0, 0.02, 1.70), (0.25, 0.19, 0.14)), 0.12)
    tb = chain(2, [("chest", 9), ("spine", 1.20), ("hips", 0.93)], 0.12)
    M.clay(t, (-0.68, -0.42, 0.72), (0.68, 0.46, 1.90), 0.040, hexc(SKN), 0.34, region="skin", bind=tb, paint=both(blotch(0.10, f=5, seed=3), fade(2, .8, 1.6, .8)))
    v = t.grow(0.022).cut(half(2, 0.92, -1), 0.01).sub(ell((0.50, 0, 1.66), (0.21, 0.36, 0.30)).mirx(), 0.03).sub(ell((0, 0.13, 1.90), (0.24, 0.36, 0.26)), 0.03)
    v = v.sub(ell((-0.20, 0.36, 1.16), (0.085, 0.12, 0.075), (0, 25, 0)).disp(lambda p: 0.016 * np.sin(p[..., 0] * 70)), 0.006)
    M.clay(v, (-0.62, -0.42, 0.88), (0.62, 0.48, 1.86), 0.034, hexc("#f4efe2"), 0.27, region="shirt", bind=tb, paint=fade(2, .9, 1.6, .76))
    p = ell((0, 0.02, 0.86), (0.345, 0.285, 0.170)).u(cap((-0.16, 0, 0.74), (0.16, 0, 0.74), 0.165), 0.08)
    M.clay(p, (-0.45, -0.38, 0.52), (0.45, 0.42, 1.06), 0.040, hexc("#d8d2c8"), 0.34, region="pants", bind="hips", paint=fade(2, .55, .95, .8))
    band(M, 0.995, 0.345, 0.300, 0.075, "#4a3040", "hips", seg=20, cy=0.03, thick=0.016)
    M.box((0.120, 0.035, 0.095), (0, 0.345, 0.995), (0, 0, 0), hexc("#ffc94a"), 0.014, bind="hips")
    M.ball((0.030, 0.012, 0.030), (0, 0.366, 0.998), col=hexc("#4a3040"), seg=8, rings=4, bind="hips")
    for sd in (1, -1):
        leg(M, R, sd, (0.150, 0.122, 0.098), SKN, "#d8d2c8", 0.20 if sd > 0 else 0.25, 0.022, 0.045, res=0.034, ratio=0.30)
        shoe(M, R, sd, 1.62, "#5b4034", "#d9c9a8", res=0.03)
        nails(M, arm(M, R, sd, (0.165, 0.128, 0.150), SKN, hand=2.35, claw=0.78, curl=0.8, res=0.034, ratio=0.30), sd, r=0.020)
        x = (R.sh[0] + R.armx) * sd
        for z, r in ((0.80, 0.158), (0.86, 0.156)):
            M.tube([(x, 0, z - .012), (x, 0, z + .012)], [r, r], hexc("#4a3040"), seg=12, caps=False, bind="arm_l" + q_(sd), tag="arm" + q_(sd))
    k = len(M.pieces)
    stumps(M, R, 0.115, 0.155, 0.112, neck_z=0.08, shx=0.02)
    return finish(M, R, "z_brute", "characters/z_brute")


def zombie_bloater():
    """The Tourist: ate the buffet, then the staff. Pops."""
    SKN = "#c3dc6e"
    M = Model("z_bloater")
    R = Rig(hip=0.62, knee=0.36, ankle=0.10, hipx=0.165, spine=0.82, chest=1.12, sh=(0.345, 0.0, 1.315), elbow=1.05, wrist=0.80,
            neck=(0, 0.03, 1.47), jaw=(0, 0.06, 1.60), armx=0.05)
    h = ell((0, 0.03, 1.735), (0.185, 0.19, 0.165)).u(ell((0, 0.075, 1.605), (0.205, 0.18, 0.105)), 0.08).u(ell((0, 0.235, 1.670), (0.036, 0.046, 0.032)), 0.02)
    h = h.u(ell((0.195, -0.01, 1.68), (0.026, 0.045, 0.055), (0, 10, -16)).mirx(), 0.02).sub(ell((0, 0.255, 1.575), (0.090, 0.10, 0.040)), 0.012)
    M.clay(h, (-0.28, -0.22, 1.45), (0.28, 0.32, 1.95), 0.0195, hexc(SKN), 0.27, region="skin", bind="head", tag="head", paint=both(blotch(0.12, (1.0, .72, .72), 7, 5), fade(2, 1.48, 1.8, .85)))
    M.ball((0.082, 0.070, 0.040), (0, 0.200, 1.575), col=hexc("#5a1029"), seg=10, rings=5, bind="head", tag="head")
    for x in (-0.045, 0.035):
        tooth(M, (x, 0.258, 1.592), 0.038, 0.040, (180, x * 90, 0))
    # sunglasses, one lens gone
    eye(M, (-0.078, 0.185, 1.728), 0.050, (0.25, 1, 0.1), 0.26, lid=-30, lidcol="#9cb552")
    g = hexc("#ff4f8b")
    for sd in (1, -1):
        M.lathe([(0.058, -.010), (0.070, -.008), (0.070, .008), (0.058, .010)], (0.080 * sd, 0.232, 1.728), (-86, 0, 6 * -sd), g, seg=14, bind="head", tag="head")
        M.tube([(0.146 * sd, 0.215, 1.740), (0.190 * sd, 0.10, 1.735), (0.198 * sd, 0.0, 1.725)], 0.010, g, seg=5, bind="head", tag="head")
    M.ball((0.060, 0.060, 0.008), (0.080, 0.234, 1.728), (-86, 0, -6), hexc("#2a1f4a"), seg=12, rings=4, bind="head", tag="head")
    M.box((0.016, 0.006, 0.055), (0.066, 0.243, 1.735), (4, 28, 0), hexc("#b9a7ff"), 0.002, seg=1, bind="head", tag="head")
    M.tube([(-0.022, 0.236, 1.742), (0, 0.246, 1.750), (0.022, 0.236, 1.742)], 0.009, g, seg=5, bind="head", tag="head")
    # bucket hat
    M.lathe([(0.265, 1.800), (0.272, 1.808), (0.205, 1.852), (0.186, 1.862), (0.165, 1.965), (0.150, 1.978), (0, 1.985)], (0, 0.0, 0.0), (0, 0, 0), hexc("#fff1cf"), seg=16, bind="head", tag="head")
    M.lathe([(0.255, 1.800), (0.18, 1.835), (0, 1.84)][::-1], col=hexc("#c9ad84"), seg=16, bind="head", tag="head")
    band(M, 1.876, 0.184, 0.184, 0.030, "#ff7a45", "head", tag="head", thick=.008)
    j = ell((0, 0.115, 1.508), (0.170, 0.150, 0.060)).sub(ell((0, 0.165, 1.555), (0.082, 0.10, 0.035)), 0.012)
    M.clay(j, (-0.22, -0.06, 1.42), (0.22, 0.30, 1.60), 0.020, hexc(SKN), 0.30, region="skin", bind="jaw", tag="jaw", paint=fade(2, 1.43, 1.55, .82))
    # the belly
    t = ell((0, 0.055, 0.96), (0.435, 0.430, 0.405)).u(ell((0, -0.01, 1.28), (0.275, 0.195, 0.155)), 0.16)
    tb = chain(2, [("chest", 9), ("spine", 1.14), ("hips", 0.74)], 0.10)
    M.clay(t.u(cap((0, 0, 1.36), (0, 0.02, 1.56), 0.105, 0.085), .06), (-0.52, -0.46, 0.50), (0.52, 0.56, 1.66), 0.040, hexc(SKN), 0.26, region="skin", bind=tb,
           paint=both(blotch(0.10, (.95, .8, .75), 5, 1), fade(2, .55, 1.3, .8)))
    M.ball(0.018, (0, 0.488, 0.93), col=hexc("#7d8a3a"), seg=8, rings=5, bind="spine")
    for i in range(7):    # crooked surgical seam
        z = 1.17 - i * 0.062
        y = 0.055 + 0.43 * math.sqrt(max(0, 1 - ((z - .96) / .405) ** 2 - (0.13 / .435) ** 2)) + .006
        M.tube([(-0.155, y - .006, z + .012), (-0.13, y + .004, z), (-0.105, y + .002, z - .010)], 0.0085, INK, seg=5, bind=tb)
    M.tube([(-0.13, 0.055 + 0.43 * math.sqrt(max(0, 1 - ((z - .96) / .405) ** 2 - .089)) + .004, z) for z in np.linspace(1.20, .77, 9)], 0.007, INK, seg=5, bind=tb)
    rs = np.random.RandomState(4)
    for (x, z, r) in ((0.21, 1.06, .058), (0.14, 0.80, .046), (0.30, 0.90, .040), (-0.30, 0.86, .052), (0.06, 1.13, .034), (-0.23, 1.08, .032), (0.24, 1.21, .030)):
        d = np.array([x / .435 ** 2, 0, (z - .96) / .405 ** 2])
        y = 0.055 + 0.43 * math.sqrt(max(0, 1 - (x / .435) ** 2 - ((z - .96) / .405) ** 2))
        M.ball((r, r * .8, r), (x, y - r * .1, z), col=hexc("#f5e02e"), seg=8, rings=5, glow=0.22, bind=tb)
        M.ball((r * 1.35, r * .5, r * 1.35), (x, y - r * .32, z), col=hexc("#9a5fb0"), seg=10, rings=5, bind=tb)
    # open hawaiian shirt
    v = t.grow(0.022).cut(half(2, 0.66, -1), 0.006).sub(S(lambda p: np.abs(p[..., 0]) - np.clip(0.30 - (p[..., 2] - .9) * .42, .06, .4)).cut(half(1, 0.05, -1)), 0.01).sub(ell((0, 0.05, 1.48), (0.13, 0.17, 0.11)), 0.01)
    M.clay(v, (-0.52, -0.46, 0.60), (0.52, 0.56, 1.52), 0.036, hexc("#ff8a3d"), 0.22, region="shirt", bind=tb, paint=fade(2, .65, 1.25, .76))
    k = len(M.pieces)
    for x, y, z in ((0.0, -0.40, 1.02), (0.24, -0.31, 1.13), (-0.25, -0.30, 1.05), (0.13, -0.36, 0.79), (-0.15, -0.36, 0.80), (0.415, 0.0, 1.07), (-0.415, 0.0, 1.07), (0.0, -0.225, 1.33), (0.42, 0.12, .84), (-.42, .12, .84)):
        p0 = np.array([[x, y, z]], float)
        n0 = grad(v, p0)[0]
        p0 = (p0 - v(p0)[:, None] * n0)[0] + n0 * .004
        yaw, pit = math.degrees(math.atan2(-n0[0], n0[1])), -90 + math.degrees(math.asin(np.clip(n0[2], -1, 1)))
        kk = len(M.pieces)
        for a in range(5):
            w = math.radians(a * 72)
            M.ball((.036, .024, .008), (math.cos(w) * .038, math.sin(w) * .038, 0), (0, 0, a * 72), hexc("#fff4d8"), seg=6, rings=4, bind=tb)
        M.ball((.018, .018, .012), (0, 0, .004), col=hexc("#ffd23f"), seg=6, rings=4, bind=tb)
        M.xform(M.since(kk), rot=(pit, 0, yaw))
        M.xform(M.since(kk), loc=p0)
    p = ell((0, 0.02, 0.70), (0.350, 0.330, 0.175)).cut(half(2, 0.76, 1), .02).u(cap((-0.14, 0, 0.60), (0.14, 0, 0.60), 0.135), .06)
    M.clay(p, (-0.45, -0.40, 0.42), (0.45, 0.44, 0.84), 0.036, hexc("#5cc7d8"), 0.34, region="pants", bind="hips", paint=fade(2, .45, .75, .8))
    for sd in (1, -1):
        x = R.hipx * sd
        leg(M, R, sd, (0.115, 0.082, 0.066), SKN, "#5cc7d8", 0.40, 0.026, 0.012, res=0.028, ratio=0.28)
        M.tube([(x, 0, 0.10), (x, 0, 0.22)], [0.076, 0.080], WHITE, seg=10, bind="leg_l" + q_(sd), tag="leg" + q_(sd))
        shoe(M, R, sd, 1.28, "#a9693f", "#5b3a2a")
        arm(M, R, sd, (0.092, 0.066, 0.062), SKN, hand=1.42, claw=.75, curl=.5, res=.022)
        s = cap(((R.sh[0] - .01) * sd, 0, 1.315), ((R.sh[0] + .03) * sd, 0, 1.12), 0.118, 0.108).cut(half(2, 1.135, -1), .006)
        M.clay(s, (min(.2 * sd, .52 * sd), -.16, 1.08), (max(.2 * sd, .52 * sd), .16, 1.46), 0.026, hexc("#ff8a3d"), .30, region="shirt", bind="arm_u" + q_(sd), tag="arm" + q_(sd), paint=fade(2, 1.1, 1.35, .8))
    # camera on a strap
    M.box((0.115, 0.055, 0.080), (0.0, 0.445, 1.155), (-24, 0, 4), hexc("#3a3550"), 0.012, seg=1, bind="chest")
    M.cyl(0.032, 0.05, (0.0, 0.480, 1.140), (66, 0, 0), hexc("#6b6590"), seg=10, bevel=.006, bind="chest")
    M.tube([(0.05, 0.43, 1.19), (0.12, 0.22, 1.40), (0.10, 0.02, 1.475), (0, -0.09, 1.50), (-0.10, 0.02, 1.475), (-0.12, 0.22, 1.40), (-0.05, 0.43, 1.19)], 0.011, INK, seg=5, bind="chest")
    stumps(M, R, 0.108, 0.088, 0.074, neck_z=0.125, shx=0.02)
    return finish(M, R, "z_bloater", "characters/z_bloater")


def sleeve(M, R, sd, r0, r1, r2, end, col, region="shirt", rag=0.0, res=0.020, ratio=0.28, dark=.78):
    q = q_(sd)
    sx, ex, wx = R.sh[0] * sd, (R.sh[0] + R.armx * .5) * sd, (R.sh[0] + R.armx) * sd
    sy = R.sh[1]
    s = cap((sx, sy, R.sh[2]), (ex, sy, R.elbow), r0, r1).u(cap((ex, sy, R.elbow), (wx, sy, R.wrist), r1, r2), .02)
    w = ragged(rag, 6, .2 * sd)
    s = s.cut(half(2, end, -1, (lambda p: w(p - np.array([wx, sy, 0]))) if rag else None), .005)
    m = max(r0, r1, r2) + .04
    M.clay(s, (min(sx, wx) - m, sy - m, end - .05 - rag), (max(sx, wx) + m, sy + m, R.sh[2] + m), res, hexc(col), ratio, region=region,
           bind=chain(2, [("arm_u" + q, 9), ("arm_l" + q, R.elbow)], .035), tag="arm" + q, paint=fade(2, end, R.sh[2], dark))


def zombie_spitter():
    """The Fisherman: went out for cod, came back as cod. Spits glowing goo."""
    SKN, YEL, GOO = "#7ccbc6", "#ffcb2e", "#b6f03c"
    M = Model("z_spitter")
    R = Rig(hip=0.78, knee=0.42, ankle=0.10, hipx=0.110, spine=0.92, chest=1.10, sh=(0.225, 0, 1.255), elbow=0.97, wrist=0.69,
            neck=(0, 0.05, 1.37), jaw=(0, 0.07, 1.46))
    h = ell((0, 0.055, 1.715), (0.180, 0.195, 0.175)).u(ell((0.105, 0.150, 1.580), (0.110, 0.115, 0.100)).mirx(), 0.07).u(ell((0, 0.10, 1.585), (0.13, .15, .11)), .06)
    h = h.u(tor((0, 0.282, 1.578), 0.052, 0.030, (90, 0, 0)), 0.03).sub(ell((0, 0.31, 1.578), (0.040, 0.09, 0.040)), 0.01)
    h = h.sub(sph((0.138, 0.165, 1.735), 0.080).mirx(), 0.02)
    M.clay(h, (-0.27, -0.18, 1.44), (0.27, 0.36, 1.92), 0.0185, hexc(SKN), 0.27, region="skin", bind="head", tag="head", paint=both(blotch(0.12, (.55, .85, 1.0), 9, 2), fade(2, 1.45, 1.8, .84)))
    M.ball((0.046, 0.030, 0.046), (0, 0.262, 1.578), col=hexc(GOO), seg=10, rings=5, glow=.35, bind="head", tag="head")
    for sd in (1, -1):
        eye(M, (0.140 * sd, 0.165, 1.738), 0.078, (0.34 * sd, 1, 0.03), 0.30, white="#fff3a8", lid=-30, lidrot=16 * sd, lidcol="#5aa6a4")
        for i, (l, a) in enumerate(((.13, 34), (.15, 8), (.12, -20))):     # ear fins
            M.tube([(0.170 * sd, .02, 1.665 + .02 * (1 - i)), ((0.170 + l * .6 * math.cos(math.radians(a))) * sd, -.01, 1.665 + l * .6 * math.sin(math.radians(a)) + .02 * (1 - i)),
                    ((0.170 + l * math.cos(math.radians(a))) * sd, -.03, 1.665 + l * math.sin(math.radians(a)) + .02 * (1 - i))], [.030, .026, .004], hexc("#ff8f7a"), seg=6, flat=.45, bind="head", tag="head")
    for x, l in ((-0.030, .085), (0.006, .150), (0.036, .060)):      # drool
        M.tube([(x, 0.290, 1.536), (x, 0.304, 1.520), (x, 0.300, 1.520 - l * .7), (x, 0.298, 1.520 - l)], [.013, .013, .008, .014], hexc(GOO), seg=6, glow=.30, bind="head", tag="head")
    # throat sac on the jaw bone: it swells before a spit
    M.clay(ell((0, 0.105, 1.425), (0.122, 0.118, 0.105)).disp(lambda p: .005 * np.sin(p[..., 2] * 90)), (-.16, -.05, 1.29), (.16, .26, 1.56), 0.021, hexc("#a9e23a"), 0.30, bind="jaw", tag="jaw", glow=.12, paint=fade(2, 1.3, 1.45, .7))
    # sou'wester hat
    k = len(M.pieces)
    M.lathe([(0.250, -.005), (0.262, .006), (0.196, .045), (0.182, .062), (0.160, .150), (0.105, .200), (0, .212)], col=hexc(YEL), seg=16, squash=(1, 1.0), bind="head", tag="head", paint=lambda v, n, c: c * (.82 + .18 * np.clip((v[:, 2:3]) / .1, 0, 1)))
    M.lathe([(0.245, -.003), (0.17, .03), (0, .035)][::-1], col=hexc("#b9861c"), seg=16, bind="head", tag="head")
    for p in M.since(k):          # long brim at the back
        b = np.clip(-p['v'][:, 1] / .26, 0, 1)
        p['v'][:, 1] -= b * .09
        p['v'][:, 2] -= b * .055
    M.xform(M.since(k), rot=(8, 0, 0))
    M.xform(M.since(k), loc=(0, 0.045, 1.800))
    M.tube([(0.10, .19, 1.905), (.13, .23, 1.90), (.145, .225, 1.865), (.125, .22, 1.845), (.112, .225, 1.862)], [.007, .007, .007, .006, .002], hexc("#cfd6e6"), seg=5, bind="head", tag="head")
    M.tube([(0, 0, 1.22), (0, 0.02, 1.34), (0, 0.04, 1.55)], [.085, .070, .062], hexc(SKN), seg=9, region="skin", bind="chest")
    # raincoat
    t = ell((0, -0.005, 1.140), (0.205, 0.140, 0.165)).u(cap((-0.16, 0, 1.250), (0.16, 0, 1.250), 0.072), .06).u(ell((0, -.05, 1.20), (.15, .11, .13)), .05)
    c = t.u(cap((0, 0, 1.05), (0, 0.005, 0.66), 0.165, 0.250), .10).disp(lambda p: .008 * np.sin(np.arctan2(p[..., 0], p[..., 1]) * 9) * np.clip((1.0 - p[..., 2]) / .3, 0, 1)).cut(half(2, 0.60, -1), .008)
    c = c.sub(cap((0, 0, .50), (0, 0, .63), .22, .20), .01)
    tb = chain(2, [("chest", 9), ("spine", 1.05), ("hips", 0.90)], .07)
    M.clay(c, (-0.36, -0.33, 0.55), (0.36, 0.34, 1.40), 0.026, hexc(YEL), 0.26, region="shirt", bind=tb, paint=fade(2, .6, 1.2, .72))
    M.tube([(0, .172, 1.27), (0, .176, 1.10), (0, .180, .95), (0, .215, .80), (0, .246, .64)], .010, hexc("#c98f14"), seg=5, bind=tb)
    for z, y in ((1.20, .172), (1.06, .178), (.92, .188), (.78, .222)):
        M.cyl(.024, .018, (.040, y, z), (90, 0, 0), hexc("#5b3a2a"), seg=8, bevel=.004, bind=tb)
    for sd in (1, -1):
        M.box((.115, .022, .070), (.135 * sd, .170, .82), (12, 0, -30 * sd), hexc("#eab31f"), .010, seg=1, bind="hips")
        M.box((.115, .020, .070), (.060 * sd, .105, 1.330), (-24, 20 * sd, -30 * sd), hexc("#ffd64d"), .010, seg=1, bind="chest")
        leg(M, R, sd, (.082, .066, .058), SKN, "#3d5a80", .24, .014, .006)
        shoe(M, R, sd, 1.16, "#3f9e6b", "#e9d9a8", high=.17, lace=False)
        arm(M, R, sd, (.050, .038, .042), SKN, hand=1.36, claw=.95)
        sleeve(M, R, sd, .078, .064, .074, .735, YEL)
    stumps(M, R, .080, .062, .058, neck_z=.200, shx=.008)
    return finish(M, R, "z_spitter", "characters/z_spitter")


def zombie_boss():
    """Captain Rotbeard. Built at man height, scaled up in game."""
    SKN, RED, GOLD, WEED = "#8fc9a0", "#c4304a", "#ffc53a", "#2f9d78"
    M = Model("z_boss")
    R = Rig(hip=0.76, knee=0.43, ankle=0.10, hipx=0.140, spine=0.92, chest=1.12, sh=(0.335, 0, 1.340), elbow=1.03, wrist=0.735, armx=.03,
            neck=(0, 0.06, 1.44), jaw=(0, 0.06, 1.60))
    h = ell((0, 0.075, 1.770), (0.200, 0.205, 0.185)).u(ell((0, 0.115, 1.640), (0.170, 0.165, 0.105)), .08)
    h = h.u(cap((-.13, .245, 1.815), (.13, .245, 1.835), .036), .04).u(cap((0, .26, 1.755), (0, .330, 1.690), .030, .042), .03)
    h = h.sub(sph((-.082, .255, 1.765), .066), .02).u(ell((.202, .03, 1.73), (.028, .048, .060), (0, 12, -16)).mirx(), .02)
    h = h.sub(ell((0, .270, 1.600), (.105, .10, .046)), .012)
    M.clay(h, (-.27, -.17, 1.50), (.27, .41, 1.98), .0185, hexc(SKN), .27, region="skin", bind="head", tag="head", paint=both(blotch(.12, (.7, .9, .95), 9, 6), fade(2, 1.5, 1.85, .84)))
    M.ball((.098, .080, .044), (0, .215, 1.602), col=hexc("#5a1029"), seg=10, rings=5, bind="head", tag="head")
    for x, w, hh, c in ((-.062, .036, .044, "#fff2c4"), (-.018, .040, .052, "#ffc53a"), (.030, .034, .034, "#fff2c4"), (.070, .034, .048, "#fff2c4")):
        tooth(M, (x, .292 - abs(x) * .4, 1.636 - hh * .4), w, hh, (180, x * 80, 0), col=c)
    eye(M, (-.080, .222, 1.765), .066, (.10, 1, .02), .20, white="#fff0e0", iris="#ff3b3b", lid=-26, lidrot=22, lidcol="#6fae84")
    M.ball((.064, .030, .058), (.082, .246, 1.765), (0, 0, -16), INK, seg=12, rings=6, bind="head", tag="head")
    M.tube([(.082, .270, 1.80), (-.03, .272, 1.862), (-.16, .16, 1.905)], .011, INK, seg=5, bind="head", tag="head")
    M.tube([(.105, .262, 1.75), (.19, .12, 1.735), (.20, 0, 1.76)], .011, INK, seg=5, bind="head", tag="head")
    # seaweed beard and moustache
    rs = np.random.RandomState(8)
    for i in range(11):
        a = (i - 5) / 5.0
        x0, y0, z0 = a * .165, .235 - abs(a) ** 2 * .155, 1.560 + abs(a) ** 2 * .075
        L = .31 - abs(a) * .11 + rs.rand() * .06
        cx = rs.rand() * .08 - .04
        pts = [(x0, y0 - .02, z0 + .02), (x0 * 1.10, y0 + .042, z0 - L * .25), (x0 * 1.02 + cx, y0 + .050, z0 - L * .62), (x0 * 1.0 + cx * 2.2, y0 + .072, z0 - L * .92), (x0 + cx * 3.0, y0 + .105, z0 - L)]
        M.tube(pts, [.040, .040, .031, .019, .005], hexc(WEED) * (0.80 + .3 * rs.rand()), seg=6, region="hair", bind="jaw", tag="jaw")
    for sd in (1, -1):
        M.tube([(.012 * sd, .325, 1.655), (.085 * sd, .318, 1.640), (.165 * sd, .262, 1.655), (.215 * sd, .205, 1.710), (.200 * sd, .185, 1.752)], [.026, .032, .026, .017, .005], hexc("#3fb489"), seg=6, region="hair", bind="head", tag="head")
    j = ell((0, .135, 1.530), (.135, .130, .048)).sub(ell((0, .165, 1.580), (.095, .105, .045)), .012)
    M.clay(j, (-.18, -.04, 1.45), (.18, .31, 1.61), .021, hexc(SKN), .30, region="skin", bind="jaw", tag="jaw")
    for x in (-.05, .012, .062):
        tooth(M, (x, .245 - abs(x) * .4, 1.572), .034, .040, bone="jaw", tag="jaw")
    # the hat
    k = len(M.pieces)
    hat = ell((0, 0, .055), (.190, .195, .150)).u(ell((0, .0, .070), (.345, .105, .135)).cut(half(2, -.005, -1), .02).u(ell((0, 0, .03), (.30, .19, .05)), .05), .03)
    hat = hat.sub(ell((0, .0, -.075), (.215, .215, .105)), .01)
    M.clay(hat, (-.40, -.25, -.08), (.40, .25, .26), .022, hexc("#3b2f5e"), .27, bind="head", tag="head", paint=fade(2, -.05, .15, .68))
    M.tube([(-.345, .02, .050), (-.27, .03, .140), (-.15, .035, .196), (0, .037, .214), (.15, .035, .196), (.27, .03, .140), (.345, .02, .050)], .0165, hexc(GOLD), seg=6, bind="head", tag="head")
    M.ball((.058, .030, .054), (0, .118, .118), (0, 0, 0), WHITE, seg=10, rings=6, bind="head", tag="head")
    M.box((.056, .032, .034), (0, .126, .072), (0, 0, 0), WHITE, .009, seg=1, bind="head", tag="head")
    for sd in (1, -1):
        M.ball((.016, .010, .018), (.022 * sd, .146, .112), col=INK, seg=7, rings=4, bind="head", tag="head")
        M.tube([(-.095 * sd, .135, .040), (.095 * sd, .115, .165)], .013, WHITE, seg=6, bind="head", tag="head")
        for z, x, y in ((.032, -.100, .137), (.048, -.104, .135), (.158, .104, .113), (.175, .098, .113)):
            M.ball(.017, (x * sd, y, z), col=WHITE, seg=6, rings=4, bind="head", tag="head")
    M.tube([(.17, -.03, .15), (.25, -.08, .28), (.24, -.15, .39), (.15, -.21, .43)], [.022, .055, .055, .012], hexc("#ff4f6e"), seg=6, flat=.30, bind="head", tag="head")
    M.xform(M.since(k), rot=(7, -5, 0))
    M.xform(M.since(k), loc=(0, .050, 1.880))
    M.tube([(0, 0, 1.30), (0, .03, 1.42), (0, .05, 1.60)], [.125, .100, .088], hexc(SKN), seg=10, region="skin", bind="chest")
    # torso, striped shirt, coat
    t = ell((0, 0, 1.200), (.285, .185, .215)).u(ell((0, .035, .965), (.240, .200, .165)), .12).u(cap((-.27, 0, 1.340), (.27, 0, 1.340), .090), .08)
    tb = chain(2, [("chest", 9), ("spine", 1.09), ("hips", .90)], .08)
    M.clay(t, (-.40, -.24, .78), (.40, .28, 1.48), .032, hexc("#f7efe0"), .30, bind=tb, paint=fade(2, .8, 1.3, .78))
    for z in (1.27, 1.20, 1.13, 1.06, .99):
        yy = .185 * math.sqrt(max(.05, 1 - ((z - 1.2) / .215) ** 2)) if z > 1.08 else .200 + (1.0 - z) * .2
        M.tube([(-.135, yy * .90 + .010, z), (-.07, yy * .985 + .012, z - .004), (0, yy + .014, z - .006), (.07, yy * .985 + .012, z - .004), (.135, yy * .90 + .010, z)], .0135, hexc("#e2495b"), seg=5, bind=tb)
    coat = t.grow(.030).u(cap((0, -.01, .98), (0, -.025, .50), .225, .315), .10).cut(half(2, .44, -1, ragged(.03, 11)), .006)
    op = S(lambda p: np.abs(p[..., 0]) - np.clip(.095 + (1.05 - p[..., 2]) * .22, .095, .4)).cut(half(1, .02, -1))
    coat = coat.sub(op, .012).sub(cap((0, 0, .30), (0, 0, .78), .285, .215), .01).sub(ell((0, .05, 1.50), (.15, .19, .14)), .012)
    M.clay(coat, (-.44, -.40, .38), (.44, .38, 1.50), .030, hexc(RED), .24, region="shirt", bind=tb, paint=fade(2, .45, 1.25, .66))
    for sd in (1, -1):
        for z, w in ((1.30, .120), (1.18, .118), (1.06, .120)):
            M.ball((.022, .014, .022), (w * sd, math.sqrt(max(0, 1 - (w / .33) ** 2)) * .215 + .006 - abs(z - 1.18) * .15, z), col=hexc(GOLD), seg=8, rings=4, bind=tb)
        # epaulettes
        M.ball((.135, .110, .060), (.335 * sd, 0, 1.408), (0, 14 * sd, 0), hexc(GOLD), seg=12, rings=6, top=.55, bind="chest")
        for i in range(7):
            a = (i - 3) / 3 * 1.25
            M.tube([((.335 + math.cos(a) * .115) * sd, math.sin(a) * .105, 1.390 - math.cos(a) * .02), ((.340 + math.cos(a) * .138) * sd, math.sin(a) * .125, 1.330 - math.cos(a) * .02)], [.018, .021], hexc("#f0a51f"), seg=5, bind="chest")
    p = ell((0, .01, .80), (.225, .180, .115)).u(cap((-.12, 0, .745), (.12, 0, .745), .118), .06)
    M.clay(p, (-.33, -.25, .58), (.33, .27, .95), .032, hexc("#5c4a86"), .30, region="pants", bind="hips")
    band(M, .885, .243, .208, .070, "#3a2438", "hips", seg=18, cy=.018, thick=.016)
    M.box((.110, .030, .092), (0, .240, .885), (0, 0, 0), hexc(GOLD), .014, bind="hips")
    M.ball((.026, .014, .028), (0, .256, .888), col=INK, seg=8, rings=4, bind="hips")
    # legs: left boot, right peg
    leg(M, R, -1, (.118, .096, .080), SKN, "#5c4a86", .30, .016, .02, res=.028, ratio=.28)
    shoe(M, R, -1, 1.50, "#43314f", "#2a1d33", high=.17, lace=False, res=.027)
    x = -R.hipx
    M.lathe([(.098, .300), (.128, .318), (.132, .372), (.112, .385)], (x, -.02, 0), col=hexc("#5a4468"), seg=12, bind="leg_l.L", tag="leg.L")
    leg(M, R, 1, (.118, .092, .080), SKN, "#5c4a86", .335, .016, .035, res=.028, ratio=.28, bare=False)
    x = R.hipx
    M.lathe([(0, .0), (.034, .0), (.038, .012), (.033, .05), (.040, .20), (.062, .305), (.070, .345), (0, .36)], (x, 0, 0), col=hexc("#a9713f"), seg=10, bind="leg_l.R", tag="leg.R", paint=fade(2, 0, .3, .7))
    M.tube([(x, 0, .270), (x, 0, .300)], [.066, .070], hexc(GOLD), seg=10, caps=False, bind="leg_l.R", tag="leg.R")
    # arms: claw on the right, hook on the left
    nails(M, arm(M, R, 1, (.085, .062, .064), SKN, hand=1.72, claw=1.0, res=.021), 1, r=.015)
    arm(M, R, -1, (.085, .062, .058), SKN, hand=0)
    for sd in (1, -1):
        sleeve(M, R, sd, .118, .098, .112, .815, RED, res=.026)
        x = (R.sh[0] + R.armx) * sd
        M.lathe([(.098, .800), (.128, .806), (.134, .880), (.110, .890)], (x, 0, 0), col=hexc("#e8b13a"), seg=12, bind="arm_l" + q_(sd), tag="arm" + q_(sd))
    x = -(R.sh[0] + R.armx)
    M.cyl(.066, .10, (x, 0, .725), col=hexc("#8d93ad"), r2=.080, seg=12, bind="hand.L", tag="arm.L")
    M.tube([(x, 0, .690), (x, 0, .610), (x, .045, .545), (x, .105, .560), (x, .125, .620), (x, .105, .660)], [.024, .024, .024, .021, .015, .003], hexc("#dfe4f2"), seg=7, bind="hand.L", tag="arm.L")
    stumps(M, R, .108, .092, .086, neck_z=.180, shx=.012)
    return finish(M, R, "z_boss", "characters/z_boss")


# ============================================================= Survivor
def player():
    """The hero. Jacket, hair and skin are tint regions so every player looks different."""
    M = Model("player")
    R = Rig(hip=.655, knee=.375, ankle=.10, hipx=.100, spine=.765, chest=.92, sh=(.205, 0, 1.100), elbow=.865, wrist=.655, armx=.015,
            neck=(0, .0, 1.185), jaw=(0, .03, 1.30))
    SKN = "#ffcfa3"
    h = ell((0, 0, 1.490), (.232, .232, .218)).u(ell((0, .045, 1.385), (.192, .185, .140)), .10).u(ell((0, .110, 1.300), (.090, .080, .050)), .07)
    h = h.u(sph((0, .243, 1.418), .027), .022).u(ell((.232, -.01, 1.43), (.026, .046, .058), (0, 10, -14)).mirx(), .02).sub(ell((.255, .015, 1.43), (.02, .026, .034)).mirx(), .012)
    M.clay(h, (-.29, -.26, 1.21), (.29, .30, 1.74), .0195, hexc(SKN), .27, region="skin", bind="head", tag="head",
           paint=lambda v, n, c: c * (1 - .16 * np.exp(-(((np.abs(v[:, 0]) - .135) / .05) ** 2 + ((v[:, 2] - 1.375) / .04) ** 2)) * (v[:, 1] > .08))[:, None] ** np.array([0, 1.6, 1.4]) * (.86 + .14 * np.clip((v[:, 2:3] - 1.24) / .2, 0, 1)))
    for sd in (1, -1):
        M.ball((.056, .030, .074), (.088 * sd, .200, 1.470), (0, 0, -16 * sd), WHITE, seg=14, rings=8, bind="head", tag="head")
        M.ball((.033, .012, .048), (.082 * sd, .2275, 1.466), (0, 0, -14 * sd), hexc("#3d2a1e"), seg=12, rings=5, bind="head", tag="head")
        M.ball((.021, .010, .032), (.081 * sd, .2345, 1.466), (0, 0, -14 * sd), INK, seg=10, rings=4, bind="head", tag="head")
        M.ball((.012, .006, .014), (.081 * sd + .012, .243, 1.486), col=WHITE, seg=6, rings=4, glow=.5, bind="head", tag="head")
        M.tube([(.034 * sd, .238, 1.560), (.085 * sd, .236, 1.583), (.140 * sd, .196, 1.566)], [.014, .019, .009], hexc("#6b3f2a"), seg=6, region="hair", bind="head", tag="head")
    M.tube([(-.046, .216, 1.336), (-.012, .230, 1.326), (.030, .228, 1.330), (.060, .206, 1.350)], [.004, .0085, .0085, .004], hexc("#7a2f3a"), seg=5, bind="head", tag="head")
    # quiff
    hr = ell((0, -.018, 1.512), (.246, .240, .222)).cut(S(lambda p: -(p[..., 2] - 1.560 - (p[..., 1] - .14) * .66)), .012)
    for a, b, ra, rb in (((-.10, .12, 1.66), (.13, .26, 1.700), .085, .030), ((-.05, .09, 1.70), (.16, .16, 1.790), .085, .022), ((.0, .0, 1.70), (.15, .02, 1.825), .09, .02),
                         ((-.14, .08, 1.62), (-.225, .19, 1.560), .06, .015), ((.15, .10, 1.62), (.235, .17, 1.560), .06, .015), ((-.02, -.12, 1.66), (.06, -.18, 1.78), .09, .018),
                         ((-.12, -.03, 1.66), (-.17, -.08, 1.77), .08, .018), ((0, -.20, 1.50), (0, -.29, 1.42), .10, .02), ((.13, -.16, 1.50), (.18, -.24, 1.40), .08, .015), ((-.13, -.16, 1.50), (-.18, -.24, 1.40), .08, .015)):
        hr = hr.u(cap(a, b, ra, rb), .030)
    M.clay(hr, (-.30, -.34, 1.32), (.30, .33, 1.88), .0195, hexc("#8a5230"), .27, region="hair", bind="head", tag="hair_quiff", paint=fade(2, 1.36, 1.74, .72))
    short = ell((0, -.018, 1.505), (.243, .238, .222)).cut(S(lambda p: -(p[..., 2] - 1.545 - (p[..., 1] - .14) * .66)), .012)
    # --- hats (each carries its own cropped hair)
    def hair_under(tag, top):
        M.clay(short.cut(half(2, top, 1), .01), (-.28, -.30, 1.32), (.28, .28, 1.76), .024, hexc("#8a5230"), .28, region="hair", bind="head", tag=tag, paint=fade(2, 1.36, 1.6, .74))
    hair_under("hat_cap", 1.60)
    dome = ell((0, -.012, 1.535), (.256, .254, .215)).cut(half(2, 1.555, -1), .008)
    M.clay(dome, (-.30, -.30, 1.52), (.30, .30, 1.78), .024, hexc("#ff5b4a"), .28, bind="head", tag="hat_cap", paint=fade(2, 1.54, 1.70, .80))
    M.clay(ell((0, .245, 1.572), (.165, .175, .022), (-7, 0, 0)).cut(half(1, .16, -1), .01), (-.2, .1, 1.5), (.2, .45, 1.63), .021, hexc("#ffe0b0"), .3, bind="head", tag="hat_cap")
    M.ball(.020, (0, -.012, 1.752), col=hexc("#ffe0b0"), seg=7, rings=4, bind="head", tag="hat_cap")
    M.box((.105, .02, .075), (0, .232, 1.640), (24, 0, 0), WHITE, .012, seg=1, bind="head", tag="hat_cap")
    M.prism([(-.010, .028), (.010, .028), (.010, -.028), (-.010, -.028)], .06, (0, .238, 1.640), (24, 0, 0), hexc("#ff5b4a"), .003, seg=1, bind="head", tag="hat_cap")
    hair_under("hat_cowboy", 1.60)
    k = len(M.pieces)
    M.lathe([(.395, 1.590), (.405, 1.600), (.265, 1.598), (.250, 1.612), (.225, 1.76), (.170, 1.800), (.07, 1.782), (0, 1.775)], col=hexc("#b9793f"), seg=20, squash=(1, .94), bind="head", tag="hat_cowboy", paint=fade(2, 1.58, 1.75, .78))
    M.lathe([(0, 1.592), (.25, 1.586), (.395, 1.588)], col=hexc("#7d4c26"), seg=20, squash=(1, .94), bind="head", tag="hat_cowboy")
    for p in M.since(k):
        side = np.clip((np.abs(p['v'][:, 0]) - .22) / .18, 0, 1)
        p['v'][:, 2] += side ** 1.5 * .115
        top = np.clip((p['v'][:, 2] - 1.70) / .1, 0, 1)
        p['v'][:, 2] -= top * .05 * np.exp(-(p['v'][:, 0] / .05) ** 2)
        p['n'] = face_weighted_normals(p['v'], p['f'])
    band(M, 1.632, .247, .233, .040, "#5b2f3f", "head", seg=18, tag="hat_cowboy")
    M.xform(M.since(k), rot=(-4, 0, 0), about=(0, 0, 1.6))
    hair_under("hat_beanie", 1.56)
    M.clay(ell((0, -.018, 1.530), (.260, .258, .245)).cut(half(2, 1.545, -1), .008).disp(lambda p: .0045 * np.cos(np.arctan2(p[..., 0], p[..., 1]) * 22)), (-.3, -.3, 1.5), (.3, .3, 1.81), .021, hexc("#38c2b0"), .3, bind="head", tag="hat_beanie", paint=fade(2, 1.55, 1.75, .8))
    band(M, 1.560, .258, .256, .075, "#fff1d6", "head", seg=20, cy=-.018, tag="hat_beanie", thick=.018)
    M.clay(sph((0, -.018, 1.812), .062).disp(lambda p: .010 * np.sin(p[..., 0] * 90) * np.sin(p[..., 1] * 90) * np.sin(p[..., 2] * 90)), (-.1, -.12, 1.72), (.1, .08, 1.90), .019, hexc("#fff1d6"), .4, bind="head", tag="hat_beanie")
    hair_under("hat_helmet", 1.56)
    M.clay(ell((0, -.02, 1.525), (.285, .290, .245)).cut(half(2, 1.530, -1, lambda p: .035 * (np.abs(p[..., 0]) > .0) * np.clip(-(p[..., 1] - .1) * -1.2, 0, 1)), .010), (-.33, -.34, 1.48), (.33, .31, 1.80), .025, hexc("#7d9a4a"), .28, bind="head", tag="hat_helmet",
           paint=both(blotch(.16, (.62, .70, .55), 11, 3), fade(2, 1.5, 1.7, .8)))
    M.tube([(math.sin(a) * .287, -.02 + math.cos(a) * .292, 1.540 + .02 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 19)], .013, hexc("#5d7336"), seg=5, caps=False, bind="head", tag="hat_helmet")
    M.box((.070, .02, .105), (.12, .228, 1.660), (28, 0, -26), WHITE, .006, seg=1, bind="head", tag="hat_helmet")
    M.box((.040, .022, .012), (.12, .236, 1.690), (28, 0, -26), hexc("#ff4f5e"), .002, seg=1, bind="head", tag="hat_helmet")
    # --- body
    M.tube([(0, 0, 1.06), (0, 0, 1.16), (0, .01, 1.27)], [.085, .070, .066], hexc(SKN), seg=9, region="skin", bind="chest", paint=fade(2, 1.1, 1.24, .82))
    t = ell((0, 0, .985), (.172, .115, .130)).u(ell((0, .006, .815), (.148, .112, .115)), .09).u(cap((-.135, 0, 1.082), (.135, 0, 1.082), .060), .05)
    tb = chain(2, [("chest", 9), ("spine", .89), ("hips", .74)], .06)
    jk = t.grow(.024).disp(lambda p: .004 * np.sin(p[..., 2] * 55 + 6 * p[..., 0])).cut(half(2, .715, -1), .01).sub(ell((0, .09, 1.185), (.062, .10, .085)), .012)
    M.clay(jk, (-.27, -.20, .68), (.27, .21, 1.20), .021, hexc("#f2f2f2"), .28, region="shirt", bind=tb, paint=fade(2, .70, 1.05, .76))
    M.ball((.070, .040, .075), (0, .078, 1.115), (-20, 0, 0), WHITE, seg=10, rings=6, bind="chest")
    M.tube([(0, .134, 1.095), (0, .143, 1.0), (0, .140, .90), (0, .142, .80), (0, .138, .725)], .0085, hexc("#fff1c9"), seg=5, bind=tb)
    M.box((.020, .014, .036), (0, .148, 1.060), (4, 0, 0), hexc("#ffc53a"), .004, seg=1, bind="chest")
    M.tube([(math.sin(a) * (.112 if math.cos(a) > 0 else .128), -.018 + math.cos(a) * (.090 if math.cos(a) > 0 else .125), 1.160 - .030 * math.cos(a)) for a in np.linspace(.42, 2 * math.pi - .42, 13)],
           [.020] + [.034 + .016 * math.sin(math.pi * i / 10) for i in range(11)] + [.020], hexc("#f2f2f2"), seg=7, region="shirt", bind="chest", paint=fade(2, 1.1, 1.2, .8))
    band(M, .726, .165, .130, .042, "#d9d9d9", "hips", seg=16, region="shirt", thick=.014)
    for sd in (1, -1):
        M.box((.085, .016, .068), (.088 * sd, .128, .815), (0, 0, -20 * sd), hexc("#e2e2e2"), .008, seg=1, region="shirt", bind=tb)
        M.box((.088, .020, .022), (.088 * sd, .134, .845), (0, 0, -20 * sd), hexc("#c9c9c9"), .006, seg=1, region="shirt", bind=tb)
    # --- pants and boots
    PN = "#d6cdbd"
    p = ell((0, 0, .685), (.142, .112, .085)).u(cap((-.085, 0, .640), (.085, 0, .640), .082), .04)
    M.clay(p, (-.22, -.17, .54), (.22, .17, .79), .026, hexc(PN), .30, region="pants", bind="hips")
    band(M, .712, .146, .117, .034, "#5b3a2a", "hips", seg=16, thick=.014)
    M.box((.050, .020, .044), (0, .130, .712), col=hexc("#ffc53a"), bevel=.007, seg=1, bind="hips")
    for sd in (1, -1):
        x = R.hipx * sd
        leg(M, R, sd, (.076, .062, .056), SKN, PN, .17, .016, .004, res=.022, ratio=.26)
        M.box((.028, .080, .085), (x + .088 * sd, 0, .505), (0, 0, 0), hexc("#c2b8a6"), .010, seg=1, region="pants", bind="leg_u" + q_(sd))
        M.box((.034, .086, .024), (x + .090 * sd, 0, .540), (0, 0, 0), hexc("#aea48f"), .007, seg=1, region="pants", bind="leg_u" + q_(sd))
        shoe(M, R, sd, 1.13, "#8a5230", "#fff0d0", high=.045)
        M.lathe([(.064, .160), (.080, .166), (.082, .200), (.066, .206)], (x, -.012, 0), col=hexc("#6b3d22"), seg=11, bind="leg_l" + q_(sd))
        # arms: rolled sleeve, bare forearm, chunky glove
        arm(M, R, sd, (.050, .040, .042), SKN, hand=0, paint=fade(2, .6, .9, .88))
        sleeve(M, R, sd, .070, .061, .058, .800, "#f2f2f2", res=.019)
        wx = (R.sh[0] + R.armx) * sd
        M.lathe([(.054, .786), (.070, .791), (.071, .824), (.056, .830)], (wx - .004 * sd, 0, 0), col=hexc("#d9d9d9"), seg=11, region="shirt", bind="arm_l" + q_(sd))
        g = rbx((wx, .006, .598), (.038, .050, .050), .034)
        for i in range(4):
            y = -.036 + i * .0265
            g = g.u(cap((wx - .006 * sd, y, .566), (wx - .040 * sd, y, .572), .0165), .006)
        g = g.u(cap((wx - .010 * sd, .044, .612), (wx - .046 * sd, .040, .585), .018), .008).u(cap((wx, 0, .640), (wx, 0, .662), .044, .047), .02)
        M.clay(g, (wx - .09, -.08, .52), (wx + .09, .09, .72), .0155, hexc("#5a4a7a"), .34, bind="hand" + q_(sd), paint=fade(2, .54, .64, .74))
        M.lathe([(.046, .660), (.056, .664), (.057, .686), (.046, .690)], (wx, 0, 0), col=hexc("#ffc53a"), seg=10, bind="hand" + q_(sd))
    # --- backpack: what you look at all game, so it gets the love
    bp = rbx((0, -.205, .945), (.142, .078, .160), .055).u(rbx((0, -.292, .880), (.098, .030, .068), .028), .012)
    M.clay(bp, (-.19, -.35, .75), (.19, -.09, 1.14), .021, hexc("#c4813f"), .30, bind="chest", paint=fade(2, .78, 1.08, .74))
    M.clay(rbx((0, -.212, 1.065), (.150, .092, .062), .045).cut(half(2, 1.012, -1), .006), (-.19, -.34, .98), (.19, -.09, 1.16), .021, hexc("#9a5c2c"), .30, bind="chest")
    for sd in (1, -1):
        M.box((.024, .014, .115), (.070 * sd, -.306, 1.005), (6, 0, 0), hexc("#5b3a2a"), .004, seg=1, bind="chest")
        M.box((.036, .016, .030), (.070 * sd, -.316, .965), (0, 0, 0), hexc("#ffc53a"), .005, seg=1, bind="chest")
        M.tube([(.098 * sd, -.145, 1.100), (.110 * sd, -.075, 1.178), (.112 * sd, .030, 1.172), (.112 * sd, .118, 1.070), (.118 * sd, .128, .950), (.150 * sd, .060, .860), (.150 * sd, -.10, .840)], .019, hexc("#7a4a2a"), seg=6, flat=.6, bind="chest")
        M.cyl(.058, .020, (.205 * sd, -.215, 1.180), (0, 90, 0), hexc("#fff1d6"), seg=12, bevel=.004, bind="chest")
        M.cyl(.030, .024, (.206 * sd, -.215, 1.180), (0, 90, 0), hexc("#2aa79b"), seg=9, bevel=.003, bind="chest")
    M.cyl(.066, .40, (0, -.215, 1.180), (0, 90, 0), hexc("#38c2b0"), seg=14, bevel=.010, bind="chest")
    for x in (-.11, .11):
        M.tube([(x - .013, -.215, 1.180), (x + .013, -.215, 1.180)], [.0705, .0705], hexc("#5b3a2a"), seg=14, caps=False, bind="chest")
    M.ball((.046, .012, .042), (0, -.3245, .895), col=WHITE, seg=10, rings=5, bind="chest")
    M.box((.044, .014, .024), (0, -.3245, .858), col=WHITE, bevel=.005, seg=1, bind="chest")
    for sd in (1, -1):
        M.ball((.012, .006, .014), (.017 * sd, -.334, .893), col=INK, seg=6, rings=4, bind="chest")
    M.cyl(.034, .125, (.176, -.205, .870), col=hexc("#5cc7e8"), seg=10, bevel=.010, bind="chest")
    M.cyl(.022, .030, (.176, -.205, .948), col=WHITE, seg=8, bevel=.004, bind="chest")

    c = collection("player")
    rig = armature("player_rig", R.bones(), c)
    full = M.pieces
    tags = sorted({p['tag'] for p in full if p['tag'].startswith(("hair_", "hat_"))})
    for nm, sel in [("body", lambda p: not p['tag'].startswith(("hair_", "hat_")))] + [(t, lambda p, t=t: p['tag'] == t) for t in tags]:
        M.pieces = [p for p in full if sel(p)] if nm != "body" else [p for p in full if not p['tag'].startswith("hat_")]
        ob = M.build([p for p in full if sel(p)], "player_" + nm, ao_dist=.30, rays=30, floor=-.02, col=c)
        skin(ob, rig)
        print("player", nm, tris(ob))
    export(c, "characters/player")
    return c
