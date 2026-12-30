# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""zkit - the tiny modelling kit behind every ZIsland model.

Runs inside Blender. Two ways to make geometry:
  * SDF pieces  - signed-distance "clay" for organic shapes (characters, rocks, trees)
  * hard pieces - bevelled boxes / lathes / prisms / tubes (guns, buildings, props)

Every piece is plain numpy until Model.build() merges it into one Blender mesh with:
  COLOR  rgb = paint colour (sRGB-encoded), a = baked ambient occlusion
  UV.x   = tint region   (see REGION)      UV.y = glow amount
"""
import bpy, bmesh, math, os, random
import numpy as np
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models")

REGION = dict(none=0, skin=1, shirt=2, pants=3, hair=4, accent=5)


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def mix(a, b, t):
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def rotm(rx=0, ry=0, rz=0):
    return np.array(Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix())


# --------------------------------------------------------------------------- SDF
def _len(v):
    return np.sqrt(np.sum(v * v, axis=-1))


class S:
    """A signed distance function with chainable clay operations."""

    def __init__(self, f):
        self.f = f

    def __call__(self, p):
        return self.f(p)

    def u(self, o, k=0.0):
        return S(lambda p: smin(self.f(p), o.f(p), k))

    def sub(self, o, k=0.0):
        return S(lambda p: -smin(-self.f(p), o.f(p), k))

    def cut(self, o, k=0.0):
        return S(lambda p: -smin(-self.f(p), -o.f(p), k))

    def move(self, x=0, y=0, z=0):
        t = np.array([x, y, z], float)
        return S(lambda p: self.f(p - t))

    def rot(self, rx=0, ry=0, rz=0, about=(0, 0, 0)):
        m = rotm(rx, ry, rz)
        c = np.array(about, float)
        return S(lambda p: self.f((p - c) @ m + c))

    def mirx(self):
        return S(lambda p: self.f(np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)))

    def grow(self, r):
        return S(lambda p: self.f(p) - r)

    def disp(self, fn):
        return S(lambda p: self.f(p) + fn(p))


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def sph(c, r):
    c = np.array(c, float)
    return S(lambda p: _len(p - c) - r)


def ell(c, r, rot=None):
    c, r = np.array(c, float), np.array(r, float)
    m = rotm(*rot) if rot else None

    def f(p):
        q = p - c
        if m is not None:
            q = q @ m
        k0 = _len(q / r)
        k1 = np.maximum(_len(q / (r * r)), 1e-9)
        return k0 * (k0 - 1.0) / k1
    return S(f)


def cap(a, b, ra, rb=None):
    """Round cone / capsule from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    rb = ra if rb is None else rb
    ba = b - a
    L2 = max(float(ba @ ba), 1e-9)

    def f(p):
        t = np.clip(((p - a) @ ba) / L2, 0, 1)
        return _len(p - (a + t[..., None] * ba)) - (ra + (rb - ra) * t)
    return S(f)


def rbx(c, half, r=0.02, rot=None):
    c, half = np.array(c, float), np.array(half, float)
    m = rotm(*rot) if rot else None

    def f(p):
        q = p - c
        if m is not None:
            q = q @ m
        d = np.abs(q) - (half - r)
        return _len(np.maximum(d, 0)) + np.minimum(np.max(d, axis=-1), 0) - r
    return S(f)


def tor(c, R, r, rot=None):
    c = np.array(c, float)
    m = rotm(*rot) if rot else None

    def f(p):
        q = p - c
        if m is not None:
            q = q @ m
        a = np.sqrt(q[..., 0] ** 2 + q[..., 1] ** 2) - R
        return np.sqrt(a * a + q[..., 2] ** 2) - r
    return S(f)


def half(axis, at, sign=1, wob=None):
    """Half-space: keeps the side where sign*(p[axis]-at) < 0. wob(p) shifts the cut."""
    def f(p):
        w = wob(p) if wob else 0.0
        return sign * (p[..., axis] - at - w)
    return S(f)


def ragged(amp, freq, phase=0.0, axis_a=0, axis_b=1):
    """Zig-zag torn hem as a function of the angle around the vertical axis."""
    def f(p):
        a = np.arctan2(p[..., axis_a], p[..., axis_b]) * freq / (2 * math.pi) + phase
        return amp * (np.abs((a % 1.0) - 0.5) * 4 - 1) + amp * 0.35 * np.sin(a * 5.1)
    return f


def surface_nets(sdf, lo, hi, res):
    lo, hi = np.array(lo, float), np.array(hi, float)
    n = np.maximum(np.ceil((hi - lo) / res).astype(int) + 1, 3)
    ax = [lo[i] + np.arange(n[i]) * res for i in range(3)]
    P = np.stack(np.meshgrid(*ax, indexing='ij'), -1)
    D = sdf(P.reshape(-1, 3)).reshape(n)
    ins = D < 0
    cs = np.zeros(n - 1, int)
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]

    def sl(A, c):
        return A[c[0]:A.shape[0] - 1 + c[0], c[1]:A.shape[1] - 1 + c[1], c[2]:A.shape[2] - 1 + c[2]]
    for c in corners:
        cs += sl(ins, c)
    act = (cs > 0) & (cs < 8)
    idx = -np.ones(n - 1, int)
    idx[act] = np.arange(act.sum())
    acc = np.zeros((act.sum(), 3))
    cnt = np.zeros(act.sum())
    base = np.stack(np.meshgrid(*[np.arange(m - 1) for m in n], indexing='ij'), -1)[act]
    for a in corners:
        for d in range(3):
            if a[d] == 1:
                continue
            b = list(a)
            b[d] = 1
            da, db = sl(D, a)[act], sl(D, b)[act]
            x = (da < 0) != (db < 0)
            t = da[x] / (da[x] - db[x])
            q = np.tile(np.array(a, float), (x.sum(), 1))
            q[:, d] += t
            acc[x] += q
            cnt[x] += 1
    v = lo + (base + acc / cnt[:, None]) * res
    faces = []
    for d in range(3):
        e, f = [(1, 2), (2, 0), (0, 1)][d]
        sa = [slice(None)] * 3
        sb = [slice(None)] * 3
        sa[d], sb[d] = slice(0, -1), slice(1, None)
        for q in (e, f):
            sa[q] = sb[q] = slice(1, -1)
        A, B = ins[tuple(sa)], ins[tuple(sb)]
        for flip, mask in ((False, A & ~B), (True, ~A & B)):
            g = np.argwhere(mask)
            if not len(g):
                continue
            g[:, e] += 1
            g[:, f] += 1
            q = []
            for oe, of in ((1, 1), (0, 1), (0, 0), (1, 0)):
                h = g.copy()
                h[:, e] -= oe
                h[:, f] -= of
                q.append(idx[h[:, 0], h[:, 1], h[:, 2]])
            q = np.stack(q, -1)
            faces.append(q[:, ::-1] if flip else q)
    return v, np.concatenate(faces) if faces else np.zeros((0, 4), int)


def grad(sdf, p, h=1e-3):
    g = np.zeros_like(p)
    for i in range(3):
        e = np.zeros(3)
        e[i] = h
        g[:, i] = sdf(p + e) - sdf(p - e)
    L = np.maximum(_len(g), 1e-9)
    return g / L[:, None]


def _project(sdf, v, it=2, lim=0.05):
    for _ in range(it):
        v = v - np.clip(sdf(v), -lim, lim)[:, None] * grad(sdf, v)
    return v


def _relax(v, faces, amt=0.5):
    acc, cnt = np.zeros_like(v), np.zeros(len(v))
    m = faces.shape[1]
    for i in range(m):
        a, b = faces[:, i], faces[:, (i + 1) % m]
        np.add.at(acc, a, v[b])
        np.add.at(acc, b, v[a])
        np.add.at(cnt, a, 1)
        np.add.at(cnt, b, 1)
    return v * (1 - amt) + acc / np.maximum(cnt, 1)[:, None] * amt


def decimate(v, faces, ratio):
    me = bpy.data.meshes.new("_tmp")
    me.from_pydata(v.tolist(), [], faces.tolist())
    ob = bpy.data.objects.new("_tmp", me)
    bpy.context.scene.collection.objects.link(ob)
    mod = ob.modifiers.new("d", 'DECIMATE')
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m2 = ev.to_mesh()
    v2 = np.empty(len(m2.vertices) * 3)
    m2.vertices.foreach_get("co", v2)
    f2 = np.array([list(p.vertices) for p in m2.polygons if len(p.vertices) == 3], int)
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return v2.reshape(-1, 3), f2


# ------------------------------------------------------------------------- pieces
def face_weighted_normals(v, faces):
    """Area-weighted vertex normals: big faces stay flat, bevels catch the light."""
    n = np.zeros_like(v)
    for f in faces:
        p = v[list(f)]
        c = np.zeros(3)
        for i in range(1, len(f) - 1):
            c += np.cross(p[i] - p[0], p[i + 1] - p[0])
        L = np.linalg.norm(c)
        if L > 1e-12:
            n[list(f)] += c * (L ** 0.6)
    return n / np.maximum(_len(n), 1e-9)[:, None]


class Model:
    def __init__(self, name):
        self.name = name
        self.pieces = []
        self.colliders = []

    # -- low level
    def add(self, v, faces, col, region="none", n=None, glow=0.0, bind=None, tag="", paint=None, occl=True, flat=False, aomin=0.0):
        v = np.asarray(v, float)
        faces = [tuple(int(i) for i in f) for f in faces]
        if flat:        # hard edges: every face owns its vertices
            nv, nf = [], []
            for f in faces:
                nf.append(tuple(range(len(nv), len(nv) + len(f))))
                nv += [v[i] for i in f]
            v, faces, n = np.array(nv), nf, None
        if n is None:
            n = face_weighted_normals(v, faces)
        c = np.tile(np.asarray(col, float), (len(v), 1))
        if paint is not None:
            c = np.clip(paint(v, n, c), 0, 1)
        self.pieces.append(dict(v=v, f=faces, n=n, c=c, r=REGION[region], g=glow, bind=bind, tag=tag, occl=occl, aomin=aomin or getattr(self, 'aomin', 0.0)))
        return self.pieces[-1]

    # -- clay
    def clay(self, sdf, lo, hi, res, col, ratio=1.0, **kw):
        v, f = surface_nets(sdf, lo, hi, res)
        if not len(f):
            raise ValueError("empty clay in " + self.name)
        v = _project(sdf, v, 2, res)
        for _ in range(2):
            v = _project(sdf, _relax(v, f, 0.5), 1, res)
        if ratio < 1.0:
            v, f = decimate(v, f, ratio)
            v = _project(sdf, v, 1, res * 0.5)
        return self.add(v, f, col, n=grad(sdf, v, res * 0.25), **kw)

    # -- hard surface
    def _bm(self, bm, loc, rot, col, **kw):
        bm.normal_update()
        v = np.array([x.co[:] for x in bm.verts])
        bm.verts.index_update()
        f = [[x.index for x in fa.verts] for fa in bm.faces]
        bm.free()
        v = v @ rotm(*rot).T + np.array(loc, float)
        return self.add(v, f, col, **kw)

    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), bevel=0.02, seg=2, taper=(1, 1), shear=(0, 0), **kw):
        """size = full extents. taper scales the top (x,y); shear offsets the top (x,y)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            top = v.co.z > 0
            v.co.x *= size[0] * (taper[0] if top else 1)
            v.co.y *= size[1] * (taper[1] if top else 1)
            v.co.z *= size[2]
            if top:
                v.co.x += shear[0]
                v.co.y += shear[1]
        b = min(bevel, min(size) * 0.45)
        if b > 0:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=seg, profile=0.5, affect='EDGES')
        return self._bm(bm, loc, rot, col, **kw)

    def prism(self, pts, depth, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), bevel=0.01, seg=2, **kw):
        """Polygon in the YZ plane (y forward, z up) extruded symmetrically along X."""
        bm = bmesh.new()
        a = [bm.verts.new((-depth / 2, y, z)) for y, z in pts]
        b = [bm.verts.new((depth / 2, y, z)) for y, z in pts]
        m = len(pts)
        area = sum(pts[i][0] * pts[(i + 1) % m][1] - pts[(i + 1) % m][0] * pts[i][1] for i in range(m))
        bm.faces.new(a[::-1] if area > 0 else a)
        bm.faces.new(b if area > 0 else b[::-1])
        for i in range(m):
            j = (i + 1) % m
            q = [a[i], a[j], b[j], b[i]]
            bm.faces.new(q if area > 0 else q[::-1])
        if bevel > 0:
            ed = [e for e in bm.edges if abs(e.verts[0].co.x - e.verts[1].co.x) < 1e-6]
            bmesh.ops.bevel(bm, geom=ed, offset=bevel, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        return self._bm(bm, loc, rot, col, **kw)

    def lathe(self, prof, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), seg=16, arc=360, squash=(1, 1), **kw):
        """Revolve (radius, z) profile around Z. Radius 0 ends are closed to a point."""
        v, f, rings = [], [], []
        full = arc >= 360
        cols = seg if full else seg + 1
        for r, z in prof:
            if r < 1e-6:
                rings.append([len(v)])
                v.append((0, 0, z))
            else:
                ring = []
                for i in range(cols):
                    t = math.radians(arc) * i / seg
                    ring.append(len(v))
                    v.append((math.cos(t) * r * squash[0], math.sin(t) * r * squash[1], z))
                rings.append(ring)
        for a, b in zip(rings[:-1], rings[1:]):
            for i in range(seg):
                j = (i + 1) % cols
                if len(a) == 1 and len(b) == 1:
                    continue
                if len(a) == 1:
                    f.append((a[0], b[j], b[i]))
                elif len(b) == 1:
                    f.append((a[i], a[j], b[0]))
                else:
                    f.append((a[i], a[j], b[j], b[i]))
        v = np.array(v, float) @ rotm(*rot).T + np.array(loc, float)
        return self.add(v, f, col, **kw)

    def cyl(self, r, h, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), r2=None, bevel=0.01, seg=14, **kw):
        """Cylinder/cone centred on loc, along Z before rotation."""
        r2 = r if r2 is None else r2
        b = min(bevel, r * 0.6, h * 0.3)
        p = [(0, -h / 2), (r - b, -h / 2), (r - b * .3, -h / 2 + b * .3), (r, -h / 2 + b)]
        b2 = min(b, r2 * 0.6)
        p += [(r2, h / 2 - b2), (r2 - b2 * .3, h / 2 - b2 * .3), (max(r2 - b2, 1e-4), h / 2), (0, h / 2)]
        if bevel <= 0:
            p = [(0, -h / 2), (r, -h / 2), (r2, h / 2), (0, h / 2)]
        return self.lathe(p, loc, rot, col, seg, **kw)

    def ball(self, r, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), seg=12, rings=8, top=1.0, **kw):
        """Ellipsoid; r scalar or (rx,ry,rz). top<1 keeps only the upper part (dome)."""
        r = np.array([r] * 3 if np.isscalar(r) else r, float)
        prof = [(math.sin(math.pi * top * i / rings), math.cos(math.pi * top * i / rings)) for i in range(rings + 1)]
        prof = [(0 if a < 1e-6 else a, b) for a, b in prof][::-1]
        p = self.lathe(prof, col=col, seg=seg, **kw)
        nn = p['v'] / r
        v = p['v'] * r
        m = rotm(*rot).T
        p['v'] = v @ m + np.array(loc, float)
        nn = nn / np.maximum(_len(nn), 1e-9)[:, None]
        p['n'] = nn @ m
        return p

    def tube(self, pts, rad, col=(1, 1, 1), seg=8, caps=True, flat=1.0, **kw):
        """Sweep a circle along points; rad scalar or per-point list."""
        pts = [np.array(p, float) for p in pts]
        m = len(pts)
        rad = [rad] * m if np.isscalar(rad) else rad
        v, f = [], []
        up = np.array([0, 0, 1.0])
        prev = None
        for i, p in enumerate(pts):
            t = pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]
            t = t / max(np.linalg.norm(t), 1e-9)
            if prev is None:
                a = np.cross(t, up)
                if np.linalg.norm(a) < 1e-3:
                    a = np.cross(t, np.array([0, 1.0, 0]))
            else:
                a = prev - t * (prev @ t)
            a = a / np.linalg.norm(a)
            prev = a
            b = np.cross(t, a)
            for k in range(seg):
                w = 2 * math.pi * k / seg
                v.append(p + rad[i] * (math.cos(w) * a + math.sin(w) * b * flat))
        for i in range(m - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                f.append((i * seg + k, i * seg + k2, (i + 1) * seg + k2, (i + 1) * seg + k))
        if caps:
            for i, s in ((0, -1), (m - 1, 1)):
                t = pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]
                t = t / max(np.linalg.norm(t), 1e-9)
                c = len(v)
                v.append(pts[i] + s * t * rad[i] * 0.6)
                for k in range(seg):
                    k2 = (k + 1) % seg
                    f.append((c, i * seg + k2, i * seg + k) if s < 0 else (c, i * seg + k, i * seg + k2))
        return self.add(np.array(v), f, col, **kw)

    def slab(self, outline, z0, z1, loc=(0, 0, 0), rot=(0, 0, 0), col=(1, 1, 1), bevel=0.02, seg=2, **kw):
        """Polygon in the XY plane (counter-clockwise) extruded from z0 to z1."""
        bm = bmesh.new()
        a = [bm.verts.new((x, y, z0)) for x, y in outline]
        b = [bm.verts.new((x, y, z1)) for x, y in outline]
        m = len(outline)
        bm.faces.new(a[::-1])
        bm.faces.new(b)
        for i in range(m):
            j = (i + 1) % m
            bm.faces.new([a[i], a[j], b[j], b[i]])
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        return self._bm(bm, loc, rot, col, **kw)

    # -- transforms of the most recent pieces
    def since(self, k):
        return self.pieces[k:]

    def xform(self, pieces, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0, about=(0, 0, 0)):
        m = rotm(*rot).T
        s = np.array([scale] * 3 if np.isscalar(scale) else scale, float)
        a = np.array(about, float)
        for p in pieces:
            p['v'] = ((p['v'] - a) * s) @ m + a + np.array(loc, float)
            nn = (p['n'] / s) @ m
            p['n'] = nn / np.maximum(_len(nn), 1e-9)[:, None]
            if np.prod(s) < 0:
                p['f'] = [f[::-1] for f in p['f']]
        return pieces

    def mirror(self, pieces, rename=None):
        """Duplicate pieces mirrored across X=0 (right -> left)."""
        out = []
        for p in list(pieces):
            q = dict(p)
            q['v'] = p['v'] * np.array([-1, 1, 1])
            q['n'] = p['n'] * np.array([-1, 1, 1])
            q['f'] = [f[::-1] for f in p['f']]
            q['c'] = p['c'].copy()
            if rename:
                q['bind'] = rename(p['bind'])
                q['tag'] = rename(p['tag'])
            self.pieces.append(q)
            out.append(q)
        return out

    def collide(self, size, loc=(0, 0, 0), rot=(0, 0, 0)):
        """Convex box collider exported as '<name>-convcolonly' (Godot turns it into a body)."""
        self.colliders.append((size, loc, rot))

    def collide_mesh(self, v, f):
        self.colliders.append((np.asarray(v, float), f))

    # -- assembly
    def merged(self, pieces=None):
        pieces = self.pieces if pieces is None else pieces
        off, v, n, c, r, g, f = 0, [], [], [], [], [], []
        for p in pieces:
            v.append(p['v'])
            n.append(p['n'])
            c.append(p['c'])
            r.append(np.full(len(p['v']), p['r'], float))
            g.append(np.full(len(p['v']), p['g'], float) if np.isscalar(p['g']) else p['g'])
            f += [tuple(i + off for i in fa) for fa in p['f']]
            off += len(p['v'])
        return dict(v=np.concatenate(v), n=np.concatenate(n), c=np.concatenate(c),
                    r=np.concatenate(r), g=np.concatenate(g), f=f)

    def bake_ao(self, m, dist=0.6, rays=28, strength=1.0, floor=None, seed=3):
        """Per-vertex ambient occlusion by ray casting against the model (plus optional floor)."""
        occ = self.merged([p for p in self.pieces if p['occl']])
        ov, of = [tuple(x) for x in occ['v']], list(occ['f'])
        if floor is not None:
            b = len(ov)
            ov += [(-50, -50, floor), (50, -50, floor), (50, 50, floor), (-50, 50, floor)]
            of.append((b, b + 1, b + 2, b + 3))
        tree = BVHTree.FromPolygons(ov, of, all_triangles=False, epsilon=0.0)
        rs = np.random.RandomState(seed)
        u1, u2 = rs.rand(rays), rs.rand(rays)
        rr, th = np.sqrt(u1), 2 * np.pi * u2
        local = np.stack([rr * np.cos(th), rr * np.sin(th), np.sqrt(1 - u1)], -1)
        ao = np.ones(len(m['v']))
        eps = dist * 0.012
        for i, (p, n) in enumerate(zip(m['v'], m['n'])):
            t = np.cross(n, [0, 0, 1.0]) if abs(n[2]) < 0.9 else np.cross(n, [1.0, 0, 0])
            t /= max(np.linalg.norm(t), 1e-9)
            b = np.cross(n, t)
            o = Vector(p + n * eps)
            hit = 0.0
            for l in local:
                d = l[0] * t + l[1] * b + l[2] * n
                h = tree.ray_cast(o, Vector(d), dist)
                if h[0] is not None:
                    hit += 1.0 - 0.6 * (h[3] / dist)
            ao[i] = 1.0 - strength * hit / rays
        return np.clip(ao, 0, 1)

    def build(self, pieces=None, name=None, ao=True, ao_dist=0.6, ao_strength=1.0, rays=28, floor=None, col=None, origin=(0, 0, 0)):
        """Merge pieces into a single Blender object."""
        pieces = self.pieces if pieces is None else pieces
        m = self.merged(pieces)
        a = self.bake_ao(m, ao_dist, rays, ao_strength, floor) if ao else np.ones(len(m['v']))
        k = 0
        for p in pieces:            # hidden stumps sit inside limbs: keep them clean and bright
            if not p['occl']:
                a[k:k + len(p['v'])] = 0.97
            elif p.get('aomin'):    # long boards have few vertices: stop them going black
                a[k:k + len(p['v'])] = p['aomin'] + (1 - p['aomin']) * a[k:k + len(p['v'])]
            k += len(p['v'])
        name = name or self.name
        me = bpy.data.meshes.new(name)
        me.from_pydata((m['v'] - np.array(origin, float)).tolist(), [], m['f'])
        me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
        ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
        ca.data.foreach_set("color", np.concatenate([m['c'], a[:, None]], 1).astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        uv = me.uv_layers.new(name="UVMap")
        li = np.empty(len(me.loops), int)
        me.loops.foreach_get("vertex_index", li)
        uv.data.foreach_set("uv", np.stack([(m['r'][li] + 0.5) / 16.0, 1.0 - m['g'][li]], -1).astype(np.float32).ravel())
        me.normals_split_custom_set_from_vertices(m['n'].tolist())
        me.materials.append(material("toon"))
        ob = bpy.data.objects.new(name, me)
        (col or bpy.context.scene.collection).objects.link(ob)
        k = 0
        for p in pieces:
            b = p['bind']
            cnt = len(p['v'])
            if b is not None:
                if isinstance(b, str):
                    b = lambda v, bb=b: {bb: np.ones(len(v))}
                for bone, w in b(p['v']).items():
                    vg = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
                    for i in np.nonzero(w > 1e-3)[0]:
                        vg.add([int(k + i)], float(w[i]), 'REPLACE')
            k += cnt
        return ob

    def build_colliders(self, col=None, parent=None):
        out = []
        for i, c in enumerate(self.colliders):
            nm = "%s_c%d-convcolonly" % (self.name, i)
            me = bpy.data.meshes.new(nm)
            if len(c) == 3:
                size, loc, rot = c
                h = np.array(size, float) / 2
                v = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float) * h
                f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
                v = v @ rotm(*rot).T + np.array(loc, float)
            else:
                v, f = c
            me.from_pydata(v.tolist(), [], [tuple(x) for x in f])
            ob = bpy.data.objects.new(nm, me)
            (col or bpy.context.scene.collection).objects.link(ob)
            if parent:
                ob.parent = parent
            out.append(ob)
        return out


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        try:
            m.use_nodes = True
        except Exception:
            pass
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if bsdf:
            at = nt.nodes.new('ShaderNodeVertexColor')
            at.layer_name = "Color"
            nt.links.new(at.outputs[0], bsdf.inputs['Base Color'])
            bsdf.inputs['Roughness'].default_value = 0.8
    return m


# --------------------------------------------------------------------- rig helpers
def ramp(axis, a, b, lo, hi, blend):
    """Weight split between bone a (above) and b (below) across a joint at height lo..hi."""
    def f(v):
        t = np.clip((v[:, axis] - (lo - blend)) / (2 * blend), 0, 1)
        t = t * t * (3 - 2 * t)
        return {a: t, b: 1 - t}
    return f


def chain(axis, joints, blend=0.05):
    """joints = [(bone, top_height), ...] from top to bottom. Smooth skin weights along an axis."""
    def f(v):
        out = {}
        z = v[:, axis]
        rest = np.ones(len(v))
        for i, (bone, _) in enumerate(joints):
            if i == len(joints) - 1:
                out[bone] = out.get(bone, 0) + rest
                break
            cut = joints[i + 1][1]
            t = np.clip((z - (cut - blend)) / (2 * blend), 0, 1)
            t = t * t * (3 - 2 * t)
            out[bone] = out.get(bone, 0) + rest * t
            rest = rest * (1 - t)
        return out
    return f


def armature(name, bones, col):
    """bones = {name: (parent, (x,y,z))}. All bones point up so Godot sees identity rests."""
    ad = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, ad)
    col.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    for b, (par, h) in bones.items():
        eb = ad.edit_bones.new(b)
        eb.head = h
        eb.tail = (h[0], h[1], h[2] + 0.08)
        eb.roll = 0
        if par:
            eb.parent = ad.edit_bones[par]
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob


def skin(ob, arm):
    ob.parent = arm
    md = ob.modifiers.new("Armature", 'ARMATURE')
    md.object = arm


def collection(name, offset=None):
    c = bpy.data.collections.get(name)
    if c:
        for o in list(c.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


def export(col, path):
    """Export every object of a collection to assets/models/<path>.glb."""
    full = os.path.join(OUT, path + ".glb")
    os.makedirs(os.path.dirname(full), exist_ok=True)
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')
    for o in col.objects:
        o.hide_set(False)
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=full, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=False, export_animations=False, export_vertex_color='ACTIVE',
                              export_all_vertex_colors=False, export_normals=True, export_tangents=False,
                              export_materials='EXPORT', export_image_format='NONE', export_skins=True,
                              export_def_bones=False, export_morph=False)
    return full


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def layout_hide(col, x, y=0):
    """Park a finished asset at a grid position in the .blend so they don't overlap."""
    for o in col.objects:
        if o.parent is None:
            o.location.x += x
            o.location.y += y
