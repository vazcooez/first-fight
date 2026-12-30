"""Builds assets/warriors/*.glb and their textures. Usage: python3 build.py [textures] [bodies]"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import mh
from glb import Glb

OUT = os.path.abspath(os.path.dirname(__file__) + "/../../assets/warriors")
VIK = mh.SRC + "/packs/hm08-RP_Viking_set_CC0/assets/"
SYS = mh.SRC + "/packs/hm08-mh_system_CC0/assets/"
BODY = {"macrodetails/caucasian-male-young": 1, "macrodetails/universal-male-young-maxmuscle-averageweight": .75, "macrodetails/universal-male-young-averagemuscle-averageweight": .25}
SLOTS = ["handslot_r", "handslot_l"]


def norms(v, tri):
    n = np.zeros_like(v); a, b, c = v[tri[:, 0]], v[tri[:, 1]], v[tri[:, 2]]; f = np.cross(b - a, c - a)
    for k in range(3): np.add.at(n, tri[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def tris(faces):
    return np.array([t for f in faces for t in ([(f[0], f[1], f[2])] if len(f) == 3 else [(f[0], f[1], f[2]), (f[0], f[2], f[3])])], int)


class Builder:
    def __init__(self, face):
        self.h = h = mh.Human({**BODY, **face})
        self.grip = h.fist()
        self.bones, self.W = h.fold_weights()
        self.bones = ["Root"] + self.bones; self.W = np.hstack([np.zeros((len(self.W), 1)), self.W])
        self.head = {b: h.head[b] for b in self.bones}; self.tail = h.tail
        self.parent = {b: h.parent[b] for b in self.bones}
        self.rot = {}
        for s in "rl":
            c, across, palm, fwd = self.grip[s]; y = across; b = "handslot_" + s
            if s == "r": x = fwd - y * (fwd @ y); x /= np.linalg.norm(x); z = np.cross(x, y)
            else: z = -palm + y * (palm @ y); z /= np.linalg.norm(z); x = np.cross(y, z)
            self.rot[b] = np.stack([x, y, z], 1); self.head[b] = c; self.parent[b] = "hand_" + s
        self.bones = self.topo(self.bones + SLOTS); self.W = np.hstack([self.W, np.zeros((len(self.W), 2))])
        old = ["Root"] + h.fold_weights()[0] + SLOTS
        self.W = self.W[:, [old.index(b) for b in self.bones]]
        self.prims = []
        self.ax = {}
        H, T = self.head, h.tail
        for s in "lr":
            self.ax["arm_" + s] = (H[f"upperarm_{s}"], H[f"hand_{s}"], .055); self.ax["leg_" + s] = (H[f"thigh_{s}"], H[f"foot_{s}"], .075)
        self.dom = np.argmax(self.W, 1)
        self.solid = []        # everything that casts occlusion

    def topo(self, bs):
        out = []
        while len(out) < len(bs):
            for b in bs:
                if b not in out and (not self.parent.get(b) or self.parent[b] in out): out.append(b)
        return out

    def bi(self, b): return self.bones.index(b)

    def region(self, w):
        """body part of each vertex: torso, head, arm_l.."""
        names = []
        for b in self.bones:
            p, s = b.rsplit("_", 1) if "_" in b else (b, "")
            names.append("arm_" + s if p in ("upperarm", "lowerarm", "hand", "handslot") else "leg_" + s if p in ("thigh", "calf", "foot", "ball") else "head" if p in ("head",) or b == "neck_01" else "torso")
        return np.array(names)[np.argmax(w, 1)]

    def limb(self, v, part):
        a, b, r = self.ax[part]; d = b - a; return ((v - a) @ d) / (d @ d)

    def uv_metric(self, v, w, faces):
        """Per-corner cylindrical UVs in metres, so cloth and mail keep one scale."""
        reg = self.region(w); out = []
        for f in faces:
            r = reg[f[0]]; p = v[f]
            if r in self.ax:
                a, b, R = self.ax[r]; d = (b - a) / np.linalg.norm(b - a); q = p - a; y = q @ d; e = np.array([0, 0, 1.]); e -= d * (e @ d); e /= np.linalg.norm(e); g = np.cross(d, e)
                an = np.arctan2(q @ g, q @ e)
            else:
                R = .10 if r == "head" else .16; y = p[:, 1]; an = np.arctan2(p[:, 0], p[:, 2] - .02)
            an = an[0] + np.angle(np.exp(1j * (an - an[0])))
            out.append(np.stack([an * R, -y], 1))
        return out

    def add(self, mat, v, w, faces, uv=None, uv2=None, col=None, smooth=True, solid=True, front=None):
        """uv, uv2: per-face corner arrays. Splits vertices on UV seams while keeping smooth normals."""
        tri0 = tris(faces); n = norms(v, tri0) if smooth else None
        if uv is None: uv = self.uv_metric(v, w, faces)
        if mat == "tabard": uv, uv2 = uv2, uv      # heraldry on the first set, weave on the second
        key = {}; V, idx = [], []
        for fi, f in enumerate(faces):
            loop = []
            for k, i in enumerate(f):
                u = uv[fi][k]; u2 = uv2[fi][k] if uv2 is not None else (0, 0)
                q = (i, round(float(u[0]), 5), round(float(u[1]), 5), round(float(u2[0]), 5), round(float(u2[1]), 5), 0 if smooth else fi)
                if q not in key: key[q] = len(V); V.append(q)
                loop.append(key[q])
            idx.append(loop)
        i = np.array([q[0] for q in V]); t = tris(idx)
        p = dict(mat=mat, v=v[i], n=n[i] if smooth else None, uv=np.array([q[1:3] for q in V]), w=w[i], tri=t)
        if not smooth: p["n"] = norms(v[i], t)
        if uv2 is not None: p["uv2"] = np.array([q[3:5] for q in V])
        p["base"] = np.ones((len(i), 3)) if col is None else (col[i] if np.ndim(col) == 2 else np.tile(col, (len(i), 1)))
        self.prims.append(p)
        if solid: self.solid.append((v, tri0))
        return p

    # --- shells: garments grown from the body --------------------------------

    def tights(self): return self.h.v, self.W, self.h.group("helper-tights")[0]

    def pick(self, faces, v, fn):
        c = np.array([v[f].mean(0) for f in faces]); w = np.array([self.W[f].mean(0) for f in faces]); reg = self.region(w)
        return [f for f, k in zip(faces, fn(c, reg, w)) if k]

    def smooth(self, v, faces, n, keep=()):
        nb = {}
        for f in faces:
            for a, b in zip(f, list(f[1:]) + [f[0]]): nb.setdefault(a, set()).add(b); nb.setdefault(b, set()).add(a)
        cnt = {}
        for f in faces:
            for a, b in zip(f, list(f[1:]) + [f[0]]): k = (min(a, b), max(a, b)); cnt[k] = cnt.get(k, 0) + 1
        edge = {}
        for (a, b), c in cnt.items():
            if c == 1: edge.setdefault(a, []).append(b); edge.setdefault(b, []).append(a)
        ids = list(nb); v = v.copy()
        for _ in range(n):
            new = {i: v[edge.get(i, list(nb[i]))].mean(0) for i in ids}
            for i in ids: v[i] = v[i] * .4 + new[i] * .6
        return v

    def shell(self, mat, src, faces, off, thick=.006, relax=0, bone=None, col=None, uv2=None, y=None, inflate=None, solid=True):
        v0, w0, _ = src; ids = sorted({i for f in faces for i in f}); m = {a: k for k, a in enumerate(ids)}
        F = [[m[i] for i in f] for f in faces]; v = v0[ids]; w = w0[ids].copy()
        if relax: v = self.smooth(v, F, relax)
        n = norms(v, tris(F)); o = np.full(len(v), off) if inflate is None else off + inflate(v, w)
        v = v + n * o[:, None]
        if y is not None: v[:, 1] = np.maximum(v[:, 1], y)
        if bone: w[:] = 0; w[:, self.bi(bone)] = 1
        # rim: fold the open edges inward so the garment has thickness
        cnt = {}
        for f in F:
            for a, b in zip(f, f[1:] + [f[0]]): cnt[(a, b)] = 1
        rim = [(a, b) for (a, b) in cnt if (b, a) not in cnt]
        if rim and thick:
            r = {a: len(v) + k for k, a in enumerate(sorted({i for e in rim for i in e}))}; k = list(r)
            v = np.vstack([v, v[k] - n[k] * thick]); w = np.vstack([w, w[k]]); n2 = len(ids)
            F = F + [[b, a, r[a], r[b]] for a, b in rim]
        return self.add(mat, v, w, F, uv2=uv2(v, F) if uv2 else None, uv=None, col=col, solid=solid)

    def ring_radius(self, src_v, y, th, pad=.03):
        """Outer radius of a point cloud around the body axis at height y, by angle."""
        q = src_v[abs(src_v[:, 1] - y) < pad]; q = q[abs(q[:, 0]) < .27]; a = np.arctan2(q[:, 0], q[:, 2] - .02); r = np.hypot(q[:, 0], q[:, 2] - .02); R = np.zeros(len(th))
        for k, t in enumerate(th):
            d = abs(np.angle(np.exp(1j * (a - t)))); m = d < .22; R[k] = r[m].max() if m.any() else 0
        R = np.where(R > 0, R, R[R > 0].mean() if (R > 0).any() else .15)
        for _ in range(3): R = (np.roll(R, 1) + R * 2 + np.roll(R, -1)) / 4
        return R

    def skirt(self, mat, top, hem, off, folds=.012, flare=.06, n=72, rows=12, slit=0., uv2=None, col=None, nf=11):
        th = np.linspace(0, 2 * np.pi, n, endpoint=False); tv = np.vstack([self.h.v[sorted({i for f in self.h.group("helper-tights")[0] for i in f})]])
        V, W = [], []; hip = self.ring_radius(tv, .92, th)
        for r in range(rows + 1):
            t = r / rows; y = top + (hem - top) * t; k = np.clip((top - y) / .12, 0, 1)
            R = self.ring_radius(tv, max(y, .92), th) * (1 - k) + np.maximum(hip, self.ring_radius(tv, max(y, .92), th)) * k + off + flare * t ** 1.2
            R = R + folds * t * (np.sin(th * nf + np.sin(th * 3) * 1.3) + .5 * np.sin(th * (nf * 2 - 3) + 1))
            x, z = np.sin(th) * R, np.cos(th) * R + .02
            V.append(np.stack([x, np.full(n, y) + .006 * t * np.sin(th * 5), z], 1))
            w = np.zeros((n, len(self.bones))); sl = np.clip(x / .10, -1, 1) * .5 + .5; d = np.clip((self.head["pelvis"][1] + .02 - y) / .22, 0, 1); d = d * d * (3 - 2 * d) * .92
            w[:, self.bi("thigh_l")] = sl * d; w[:, self.bi("thigh_r")] = (1 - sl) * d; u = np.clip((y - .98) / .08, 0, 1)
            w[:, self.bi("pelvis")] = (1 - d) * (1 - u); w[:, self.bi("spine_01")] = (1 - d) * u
            W.append(w)
        v = np.vstack(V); w = np.vstack(W); F = [[r * n + k, (r + 1) * n + k, (r + 1) * n + (k + 1) % n, r * n + (k + 1) % n] for r in range(rows) for k in range(n)]
        F = [f for f in F if not (slit and v[f][:, 1].mean() < slit and abs(v[f][:, 0].mean()) < .012)]
        # inner side
        nn = norms(v, tris(F)); m = len(v); v = np.vstack([v, v - nn * .006]); w = np.vstack([w, w]); last = rows * n
        F2 = F + [[f[3] + m, f[2] + m, f[1] + m, f[0] + m] for f in F] + [[last + k, last + k + m, last + (k + 1) % n + m, last + (k + 1) % n] for k in range(n)]
        c = np.ones((len(v), 3)); c[m:] *= .45
        return self.add(mat, v, w, F2, uv2=uv2(v, F2) if uv2 else None, col=c if col is None else c * col)

    def lathe(self, mat, prof, bone, centre, squash=(1, 1), n=40, col=None, cap=True, arc=None, front=None, solid=True):
        """prof: [(radius, y)] bottom to top, around the Y axis."""
        th = np.linspace(*(arc or (0, 2 * np.pi)), n, endpoint=arc is not None); V = []; F = []
        for r, y in prof:
            q = np.stack([np.sin(th) * r * squash[0], np.full(n, y), np.cos(th) * r * squash[1]], 1)
            if front: q = front(q, th)
            V.append(q)
        v = np.vstack(V) + centre; m = n if arc is None else n - 1
        for r in range(len(prof) - 1):
            for k in range(m): F.append([r * n + k, r * n + (k + 1) % n, (r + 1) * n + (k + 1) % n, (r + 1) * n + k])
        w = np.zeros((len(v), len(self.bones))); w[:, self.bi(bone)] = 1
        uv = [np.stack([[f[k] % n / n + (1 if f[k] % n == 0 and k in (1, 2) else 0) for k in range(4)], [v[f[k], 1] for k in range(4)]], 1) * [.6, -1] for f in F]
        return self.add(mat, v, w, F, uv=uv, col=col, solid=solid)

    def boxes(self, mat, bone, items, col=None):
        """items: (centre, half size, 3x3 rotation or None), bevelled a little."""
        V, F = [], []
        for c, h, R in items:
            c, h = np.array(c, float), np.array(h, float); b = min(h) * .35; k = len(V)
            pts = []
            for ax in range(3):
                for s in (-1, 1):
                    o = [(ax + 1) % 3, (ax + 2) % 3]
                    for a, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                        p = np.zeros(3); p[ax] = s * h[ax]; p[o[0]] = a * s * (h[o[0]] - b); p[o[1]] = d * (h[o[1]] - b); pts.append(p)
            pts = np.array(pts); f = [[k + i * 4 + j for j in range(4)] for i in range(6)]
            from scipy.spatial import ConvexHull
            hull = ConvexHull(pts); cen = pts.mean(0)
            for s in hull.simplices:
                a, q, r = pts[s]
                f_ = [int(x) for x in s] if np.cross(q - a, r - a) @ (a - cen) > 0 else [int(x) for x in s[::-1]]
                F.append([k + x for x in f_])
            V += list((pts @ (np.eye(3) if R is None else np.array(R).T)) + c)
        v = np.array(V); w = np.zeros((len(v), len(self.bones))); w[:, self.bi(bone)] = 1
        uv = [np.stack([v[f][:, 0] + v[f][:, 2], -v[f][:, 1]], 1) for f in F]
        return self.add(mat, v, w, F, uv=uv, smooth=False, col=col)

    def belt(self, y, off, under, h=.045, col=(1, 1, 1), buckle=True, tail=True):
        th = np.linspace(0, 2 * np.pi, 48, endpoint=False); R = self.ring_radius(under, y, th, .035) + off; V = []
        for r, dy in ((-.004, -h / 2), (.004, -h / 2 + .004), (.004, h / 2 - .004), (-.004, h / 2)): V.append(np.stack([np.sin(th) * (R + r), np.full(48, y + dy), np.cos(th) * (R + r) + .02], 1))
        v = np.vstack(V); w = np.zeros((len(v), len(self.bones))); w[:, self.bi("spine_01")] = .5; w[:, self.bi("pelvis")] = .5
        F = [[r * 48 + k, r * 48 + (k + 1) % 48, (r + 1) * 48 + (k + 1) % 48, (r + 1) * 48 + k] for r in range(3) for k in range(48)]
        uv = [np.stack([(np.array([f[0] % 48, f[0] % 48 + 1, f[0] % 48 + 1, f[0] % 48])) * .02, -v[f][:, 1]], 1) for f in F]
        self.add("leather", v, w, F, uv=uv, col=np.array(col))
        z = R[0] + .02
        if buckle: self.boxes("brass", "pelvis", [((0, y + s * h * .55, z + .008), (h * .62, .005, .006), None) for s in (-1, 1)] + [((s * h * .58, y, z + .008), (.005, h * .55, .006), None) for s in (-1, 1)] + [((.01, y, z + .013), (h * .5, .003, .003), None)])
        if tail:
            self.boxes("leather", "pelvis", [((-.07, y - .10, z + .004), (.017, .11, .004), None)], col=np.array(col))

    # --- face, hair ---------------------------------------------------------

    def body(self, keep, mat="skin"):
        """Visible skin, using the painted MakeHuman UVs."""
        f, ft = self.h.group("body"); v = self.h.fisted; vt = self.h.o["vt"]
        c = np.array([v[q].mean(0) for q in f]); w = np.array([self.W[q].mean(0) for q in f]); k = keep(c, self.region(w), w)
        F = [q for q, a in zip(f, k) if a]; U = [vt[q] * [1, -1] + [0, 1] for q, a in zip(ft, k) if a]
        self.add(mat, v, self.W, F, uv=U)

    def wear(self, path, mat, off=0., col=None, only=None, metric=False, solid=False, y=None):
        c = self.h.clothes(path, self.W); v = c["v"]; F, FT = c["f"], c["ft"]
        if off: v = v + norms(v, tris(F)) * off
        if only is not None:
            k = [only(v[f].mean(0), c["vt"][t].mean(0)) for f, t in zip(F, FT)]; F = [f for f, a in zip(F, k) if a]; FT = [f for f, a in zip(FT, k) if a]
        if y is not None: v = v.copy(); v[:, 1] = np.maximum(v[:, 1], y)
        m = [c["vt"][t] * [1, -1] + [0, 1] for t in FT]
        return self.add(mat, v, c["w"], F, uv=self.uv_metric(v, c["w"], F) if metric else m, uv2=self.uv_metric(v, c["w"], F) if not metric else None, col=col, solid=solid)

    def face(self, brow="eyebrow001", hair=None, hair_col=(1, 1, 1), beard=False, eye="brown"):
        self.wear(SYS + "eyes/low-poly/low-poly.mhclo", "eye")
        self.wear(SYS + f"eyebrows/{brow}/{brow}.mhclo", "brow_" + brow, col=np.array(hair_col))
        if hair: self.wear(SYS + f"hair/{hair}/{hair}.mhclo", "hair_" + hair, col=np.array(hair_col))
        if beard:
            self.wear(VIK + "clothes/beard_viking/beardviking.mhclo", "beard", col=np.array(hair_col)); self.wear(VIK + "clothes/moustache_viking/moustacheviking.mhclo", "moustache", col=np.array(hair_col))

    def gloves(self, mat, off=.004, col=None):
        f, _ = self.h.group("body"); v = self.h.fisted; src = (v, self.W, f)
        self.shell(mat, src, self.pick(f, v, lambda c, r, w: w[:, [self.bi("hand_l"), self.bi("hand_r")]].sum(1) > .35), off, .004, 1, col=col)
        # cuffs over the wrist
        tv, tw, tf = self.tights()
        for s in "lr":
            fs = self.pick(tf, tv, lambda c, r, w, s=s: (r == "arm_" + s) & (self.limb(c, "arm_" + s) > .80))
            self.shell(mat, self.tights(), fs, off + .006, .006, 2, inflate=lambda v, w, s=s: .016 * np.clip((.97 - self.limb(v, "arm_" + s)) / .15, 0, 1), col=col)

    def coif(self, mat, off=.010, relax=14, mantle=True, col=None, open_=(.062, 1.655, 1.785)):
        """Close-fitting hood of mail or cloth with a face opening."""
        f, _ = self.h.group("body"); v = self.h.v; hw, y0, y1 = open_
        def sel(c, r, w):
            face = (c[:, 2] > .085) & ((c[:, 0] / hw) ** 2 + ((c[:, 1] - (y0 + y1) / 2) / ((y1 - y0) / 2)) ** 2 < 1)
            inside = (abs(c[:, 0]) < .05) & (c[:, 2] > .02) & (c[:, 2] < .135) & (c[:, 1] < 1.76) & (c[:, 1] > 1.62)
            return (r == "head") & (c[:, 1] > 1.50) & ~face & ~inside
        self.shell(mat, (v, self.W, f), self.pick(f, v, sel), off, .024, relax, col=col)
        if mantle:
            tv, _, tf = self.tights()
            self.shell(mat, self.tights(), self.pick(tf, tv, lambda c, r, w: (c[:, 1] > 1.44) & ((r == "torso") | (r == "head") | (np.char.startswith(r.astype(str), "arm") & (abs(c[:, 0]) < .235)))), .034, .008, 6, col=col)

    # --- finish --------------------------------------------------------------

    def ao(self):
        import bpy, mathutils
        from mathutils.bvhtree import BVHTree
        V, T, o = [], [], 0
        for v, t in self.solid: V.append(v); T.append(t + o); o += len(v)
        tree = BVHTree.FromPolygons(np.vstack(V).tolist(), np.vstack(T).tolist()); rng = np.random.default_rng(1)
        d = rng.normal(size=(20, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
        for p in self.prims:
            uniq, inv = np.unique(np.round(np.hstack([p["v"], p["n"]]), 4), axis=0, return_inverse=True); a = np.zeros(len(uniq))
            for i, q in enumerate(uniq):
                n = q[3:]; o = mathutils.Vector(q[:3] + n * .004); hit = 0; tot = 0
                for e in d:
                    e = e if e @ n > 0 else -e; k = e @ n
                    h = tree.ray_cast(o, mathutils.Vector(e), .22); tot += k
                    if h[0] is not None: hit += k * (1 - (h[3] / .22) * .6)
                a[i] = 1 - hit / tot
            a = a[inv.reshape(-1)]; a = np.clip(a * 1.12, .12, 1) ** .9
            dirt = np.clip((.55 - p["v"][:, 1]) / .5, 0, 1) if p["mat"] not in ("skin", "eye") else np.zeros(len(a))
            c = p["base"] * a[:, None]; c = c * (1 - dirt[:, None] * .35 * np.array([.6, .85, 1.1]))
            p["col"] = np.hstack([np.clip(c, 0, 1), np.ones((len(a), 1))])

    def save(self, name):
        self.ao(); g = Glb(); g.skeleton(self.bones, {b: self.parent.get(b) for b in self.bones}, self.head, self.rot)
        mats = {}
        for p in self.prims: mats.setdefault(p["mat"], []).append(p)
        prims = []
        for m, ps in mats.items():
            q = dict(mat=m); o = 0; tri = []
            for p in ps: tri.append(p["tri"] + o); o += len(p["v"])
            q["tri"] = np.vstack(tri)
            for k in ("v", "n", "uv", "col", "w"): q[k] = np.vstack([p[k] for p in ps])
            if any("uv2" in p for p in ps): q["uv2"] = np.vstack([p.get("uv2", p["uv"]) for p in ps])
            prims.append(q)
        g.mesh(name, prims); g.save(f"{OUT}/{name}.glb")
        print(name, "tris", sum(len(p["tri"]) for p in prims), "verts", sum(len(p["v"]) for p in prims), "surfaces", len(prims), [m for m in mats])
        json.dump(dict(bones=self.bones, parent={b: self.parent.get(b) for b in self.bones}, head={b: self.head[b].tolist() for b in self.bones}, rot={b: r.tolist() for b, r in self.rot.items()}, tail={b: self.tail[b].tolist() for b in self.bones if b in self.tail}), open(os.path.dirname(os.path.abspath(__file__)) + "/skeleton.json", "w"))


# --- outfits ------------------------------------------------------------------

FACE = lambda c, r, w: (r == "head") & (c[:, 2] > .045) & (c[:, 1] > 1.60) & (c[:, 1] < 1.81)
HEADC = np.array([0, 0, .072])


def arms(b, a, z):
    return lambda c, r, w: ((r == "arm_l") & (b.limb(c, "arm_l") > a) & (b.limb(c, "arm_l") < z)) | ((r == "arm_r") & (b.limb(c, "arm_r") > a) & (b.limb(c, "arm_r") < z))


def legs(b, a, z):
    return lambda c, r, w: ((r == "leg_l") & (b.limb(c, "leg_l") > a) & (b.limb(c, "leg_l") < z)) | ((r == "leg_r") & (b.limb(c, "leg_r") > a) & (b.limb(c, "leg_r") < z))


def torso(sleeve, neck=1.545, low=.90):
    return lambda b: (lambda c, r, w: ((r == "torso") | (r == "head") | arms(b, -1, sleeve)(c, r, w) | (legs(b, -1, .12)(c, r, w))) & (c[:, 1] < neck) & (c[:, 1] > low))


def tabard_uv(v, F):
    """Front and back projection for the heraldry."""
    out = []
    for f in F:
        p = v[f]; s = 1 if p[:, 2].mean() > .02 else -1; out.append(np.stack([.5 + s * p[:, 0] / .74, 1 - (p[:, 1] - .50) / 1.02], 1))
    return out


def plate(b, mat, part, a, z, off, side=None, relax=4, bone=None, inflate=None, thick=.004):
    tv, tw, tf = b.tights()
    def fn(c, r, w):
        k = (r == part) & (b.limb(c, part) > a) & (b.limb(c, part) < z)
        if side is not None:
            A, B, _ = b.ax[part]; d = (B - A) / np.linalg.norm(B - A); q = c - A; q = q - (q @ d)[:, None] * d; q /= np.linalg.norm(q, axis=1, keepdims=True); k &= (q @ np.array(side[0])) > side[1]
        return k
    return b.shell(mat, b.tights(), b.pick(tf, tv, fn), off, thick, relax, bone=bone, inflate=inflate)


def boots(b, top=.42, col=(1, 1, 1)):
    tv, _, tf = b.tights()
    b.shell("leather", b.tights(), b.pick(tf, tv, lambda c, r, w: np.char.startswith(r.astype(str), "leg") & (c[:, 1] < top)), .015, .008, 3, col=np.array(col), y=.0,
            inflate=lambda v, w: .010 * np.clip((v[:, 1] - top + .12) / .1, 0, 1))


def shoulder(b, mat, lames=3):
    for s in "lr":
        up = np.array([.25 if s == "l" else -.25, 1, 0]); up /= np.linalg.norm(up); part = "arm_" + s
        for k in range(lames):
            plate(b, mat, part, -.14 + k * .10, .06 + k * .10, .030 - k * .003, ((up), -.15), 5, "upperarm_" + s, lambda v, w, k=k, part=part: .012 * np.clip((b.limb(v, part) - (-.10 + k * .10)) / .2, 0, 1), .005)


def knee(b, mat):
    for s in "lr": plate(b, mat, "leg_" + s, .44, .60, .024, ((0, 0, 1.), .05), 3, "calf_" + s, lambda v, w, s=s: .014 * np.clip(1 - abs(b.limb(v, "leg_" + s) - .52) / .08, 0, 1))


def knight():
    b = Builder({"head/head-square": .5, "chin/chin-prominent-incr": .4, "nose/nose-hump-incr": .3})
    tv, _, tf = b.tights()
    b.body(FACE); b.face("eyebrow001")
    b.shell("mail", b.tights(), b.pick(tf, tv, legs(b, .10, 2.)), .008, .004, 2, y=.0)
    b.shell("mail", b.tights(), b.pick(tf, tv, torso(.97)(b)), .013, .006, 2)
    b.skirt("mail", 1.0, .66, .016, .006, .03)
    b.coif("mail"); b.gloves("mail", .006)
    # surcoat: heraldic front and back
    b.shell("tabard", b.tights(), b.pick(tf, tv, torso(.14, 1.50, .92)(b)), .026, .007, 6, uv2=tabard_uv)
    b.skirt("tabard", 1.06, .44, .034, .016, .09, slit=.80, uv2=tabard_uv)
    b.belt(1.04, .004, b.prims[-2]["v"], col=(.75, .6, .5))
    shoulder(b, "steel"); knee(b, "steel")
    for s in "lr": plate(b, "steel", "leg_" + s, .58, .95, .017, ((0, 0, 1.), -.1), 5, "calf_" + s)
    for s in "lr": plate(b, "steel", "arm_" + s, .60, .90, .020, None, 6, "lowerarm_" + s)
    b.boxes("leather", "foot_l", [((.205, .012, .10), (.045, .012, .12), None)], col=np.array((.4, .35, .3))) if 0 else None
    # great helm: flat top, eye slit, brass cross
    C = HEADC; sq = (.92, 1.10); r = .122
    def prow(q, th): q = q.copy(); q[:, 2] += .020 * np.exp(-(np.angle(np.exp(1j * th)) / .35) ** 2); return q
    P = [(.128, 1.615), (.130, 1.62), (.126, 1.66), (.124, 1.728)]
    b.lathe("steel", P + [(.119, 1.728), (.119, 1.735)], "head", C, sq, 56, front=prow)
    b.lathe("dark", [(.114, 1.70), (.114, 1.77)], "head", C, sq, 40, front=prow, solid=False)
    b.lathe("steel", [(.119, 1.742), (.125, 1.742), (.125, 1.80), (.122, 1.862), (.112, 1.884), (.10, 1.888), (.0, 1.893)], "head", C, sq, 56, front=prow)
    zf = .072 + .127 * 1.10 + .020
    b.boxes("brass", "head", [((0, 1.745, zf), (.011, .125, .005), None)] + [((s * .048, 1.7355, zf - .012), (.040, .012, .004), mh.rodrigues((0, 1, 0), s * .42)) for s in (-1, 1)][:0])
    for s in (-1, 1): b.boxes("steel", "head", [((s * .098, 1.735, .125), (.022, .010, .004), mh.rodrigues((0, 1, 0), s * 1.0))])
    b.boxes("dark", "head", [((s * (.035 + .017 * i), 1.665 - .02 * j, zf - .012 - .009 * i - .002 * j), (.0035, .006, .003), mh.rodrigues((0, 1, 0), s * .5)) for s in (-1, 1) for i in range(3) for j in range(2)])
    b.save("knight")


def huskarl():
    b = Builder({"head/head-fat-decr": .2, "nose/nose-scale-horiz-incr": .3, "chin/chin-width-incr": .5, "head/head-rectangular": .5})
    b.body(lambda c, r, w: ((r == "head") & (c[:, 1] > 1.50)) | (w[:, [b.bi("hand_l"), b.bi("hand_r")]].sum(1) > .2)); b.face("eyebrow012", None, (.62, .42, .26), True)
    b.wear(VIK + "clothes/pants_viking/pantsviking.mhclo", "wool", metric=True, col=np.array((.40, .33, .26)), solid=True)
    b.wear(VIK + "clothes/tunic_viking/tunicviking.mhclo", "vtunic", solid=True)
    b.wear(VIK + "clothes/boots_viking/bootsviking.mhclo", "vboots", solid=True, y=.0)
    for s in "lr": plate(b, "leather", "arm_" + s, .62, .93, .020, None, 3, None)
    # fur mantle
    tv, _, tf = b.tights(); rng = np.random.default_rng(3)
    b.shell("fur", b.tights(), b.pick(tf, tv, lambda c, r, w: (c[:, 1] > 1.40) & (c[:, 1] < 1.535) & (abs(c[:, 0]) < .27)), .042, .02, 3, inflate=lambda v, w: rng.uniform(-.006, .010, len(v)))
    # nasal helm with mail curtain
    C = HEADC; sq = (.93, 1.12)
    b.lathe("steel", [(.108, 1.748), (.112, 1.750), (.112, 1.790), (.109, 1.792), (.104, 1.825), (.086, 1.868), (.058, 1.902), (.026, 1.925), (.006, 1.934), (.0, 1.935)], "head", C, sq, 48)
    b.lathe("brass", [(.1125, 1.748), (.1155, 1.750), (.1155, 1.780), (.1125, 1.782)], "head", C, sq, 48)
    zf = .072 + .1155 * 1.12
    b.boxes("brass", "head", [((0, 1.722, zf + .003), (.011, .042, .004), mh.rodrigues((1, 0, 0), -.06)), ((0, 1.692, zf + .006), (.016, .014, .004), None)])
    for a in range(4):
        t = a * np.pi / 2
        b.boxes("brass", "head", [(C + [np.sin(t) * R * sq[0], y, np.cos(t) * R * sq[1]], (.009, h, .003), mh.rodrigues((0, 1, 0), t) @ mh.rodrigues((1, 0, 0), -l)) for R, y, h, l in ((.110, 1.808, .022, .18), (.098, 1.847, .024, .43), (.075, 1.886, .024, .72))])
    b.lathe("mail", [(.150, 1.545), (.132, 1.59), (.118, 1.65), (.112, 1.70), (.110, 1.752)], "head", C, sq, 40, arc=(np.pi * .36, np.pi * 1.64))
    b.save("huskarl")


def manatarms():
    b = Builder({"head/head-age-incr": .8, "head/head-oval": .5, "nose/nose-scale-vert-incr": .4, "cheek/l-cheek-bones-incr": .5, "cheek/r-cheek-bones-incr": .5})
    tv, _, tf = b.tights()
    b.body(FACE); b.face("eyebrow008", None, (.45, .38, .32))
    b.shell("wool", b.tights(), b.pick(tf, tv, legs(b, -.05, .90)), .008, .004, 2, col=np.array((.36, .30, .25)))
    b.shell("mail", b.tights(), b.pick(tf, tv, torso(.62)(b)), .014, .006, 2)
    b.shell("quilt", b.tights(), b.pick(tf, tv, arms(b, .45, .98)), .012, .005, 3)
    b.shell("quilt", b.tights(), b.pick(tf, tv, torso(.30, 1.52, .90)(b)), .026, .008, 6)
    b.skirt("quilt", 1.05, .62, .032, .007, .05, slit=.78, nf=9)
    b.belt(1.04, .004, b.prims[-2]["v"], col=(.55, .42, .34))
    b.coif("mail"); b.gloves("leather", .005, np.array((.62, .5, .4))); boots(b, .44, (.55, .45, .38)); knee(b, "steel")
    C = HEADC; sq = (.95, 1.10)
    b.lathe("steel", [(.180, 1.722), (.183, 1.724), (.182, 1.728), (.150, 1.752), (.119, 1.770), (.113, 1.778), (.112, 1.82), (.100, 1.862), (.070, 1.895), (.035, 1.91), (.0, 1.914)], "head", C + [0, .032, 0], sq, 56)
    b.lathe("steel", [(.110, 1.765), (.150, 1.746), (.180, 1.722)][::-1][::-1], "head", C + [0, .032, 0], sq, 56, col=np.array((.5, .5, .5)))
    b.lathe("brass", [(.1135, 1.779), (.1160, 1.781), (.1160, 1.795), (.1135, 1.797)], "head", C + [0, .032, 0], sq, 48)
    b.save("manatarms")


def outlaw():
    b = Builder({"head/head-invertedtriangular": .4, "nose/nose-hump-incr": .7, "chin/chin-bones-incr": .4})
    tv, _, tf = b.tights()
    b.body(lambda c, r, w: FACE(c, r, w) | (w[:, [b.bi("hand_l"), b.bi("hand_r")]].sum(1) > .2)); b.face("eyebrow006", None, (.3, .24, .2))
    b.shell("wool", b.tights(), b.pick(tf, tv, legs(b, -.05, .90)), .010, .005, 3, col=np.array((.42, .37, .30)))
    b.shell("linen", b.tights(), b.pick(tf, tv, torso(.95)(b)), .014, .006, 4, col=np.array((.80, .74, .62)))
    b.shell("wool_team", b.tights(), b.pick(tf, tv, torso(.32, 1.52, .92)(b)), .024, .007, 7)
    b.skirt("wool_team", 1.05, .60, .030, .013, .07, nf=10)
    b.shell("leather", b.tights(), b.pick(tf, tv, lambda c, r, w: (r == "torso") & (c[:, 1] < 1.42) & (c[:, 1] > 1.0)), .034, .008, 8, col=np.array((.62, .48, .38)))
    b.belt(1.04, .006, b.prims[-1]["v"], .05, (.45, .34, .27)); b.belt(1.10, .006, b.prims[-3]["v"], .025, (.45, .34, .27), True, False)
    for s in "lr": plate(b, "leather", "arm_" + s, .60, .95, .020, None, 3, None)
    b.coif("wool_team", .020, 22, True, open_=(.072, 1.635, 1.80))
    boots(b, .40, (.50, .40, .33))
    b.save("outlaw")


# --- textures -------------------------------------------------------------------

def nrm(h, s):
    """Height (0..1, tiling) to an OpenGL normal map."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s; n = np.stack([-dx, dy, np.ones_like(h)], 2); n /= np.linalg.norm(n, axis=2, keepdims=True); return n * .5 + .5


def img(a, name, **k):
    a = np.clip(a, 0, 1); Image.fromarray((a * 255 + .5).astype(np.uint8)).save(f"{OUT}/{name}", **k)


def noise(n, octs, seed):
    r = np.random.default_rng(seed); out = np.zeros((n, n)); t = 0
    for o in octs:
        g = r.random((o, o)); g = np.pad(g, (0, 1), mode="wrap"); x = np.arange(n) * o / n; i = x.astype(int); f = x - i; f = f * f * (3 - 2 * f)
        a = g[np.ix_(i, i)] * np.outer(1 - f, 1 - f) + g[np.ix_(i + 1, i)] * np.outer(f, 1 - f) + g[np.ix_(i, i + 1)] * np.outer(1 - f, f) + g[np.ix_(i + 1, i + 1)] * np.outer(f, f); out += a / o ** .7; t += 1 / o ** .7
    return out / t


def textures():
    os.makedirs(OUT, exist_ok=True); n = 512; Y, X = np.mgrid[0:n, 0:n] / n
    # riveted mail, 4-in-1: rows of rings, alternate rows lean the other way
    R = 12; H = np.zeros((n, n)); cell = n / R
    for row in range(-1, R * 2 + 1):
        for c in range(-1, R + 1):
            cx, cy = (c + (row % 2) * .5 + .5) * cell, (row * .5 + .5) * cell; x, y = X * n - cx, Y * n - cy
            x = (x + n / 2) % n - n / 2; y = (y + n / 2) % n - n / 2; d = np.hypot(x, y * 1.12); ring = np.clip(1 - (abs(d - cell * .40) / (cell * .135)) ** 2, 0, 1) ** .5
            tilt = .55 + .45 * (y / cell) * (1 if row % 2 else -1); H = np.maximum(H, ring * np.clip(tilt, .15, 1.2) * (abs(x) < cell) * (abs(y) < cell))
    H /= H.max(); g = noise(n, (4, 9, 40), 1)
    a = .10 + .62 * H ** 1.1; a = a * (.75 + .5 * g); img(np.stack([a * 1.02, a, a * .97], 2), "mail.png"); img(nrm(H, 5.0), "mail_n.png")
    img(np.stack([np.clip(H * 1.4, .15, 1), .62 - .28 * H + .2 * (g - .5), np.clip(H * 1.6, 0, 1)], 2), "mail_orm.png")
    # cloths
    def weave(k, tw):
        w = .5 + .5 * np.sin(2 * np.pi * k * X) * np.sign(np.sin(2 * np.pi * k * (Y + (X if tw else 0)))); return w
    g = noise(n, (3, 7, 17, 60), 2)
    for nm, k, tw, st in (("wool", 64, True, 1.2), ("linen", 80, False, 1.0)):
        w = weave(k // 2, tw); h = w * .6 + noise(n, (60, 128), 5) * .8; img(np.stack([.80 + .22 * (g - .5) - .18 * (1 - w)] * 3, 2), nm + ".png"); img(nrm(h, st), nm + "_n.png")
    # gambeson: vertical quilting, cross stitched
    q = abs(np.sin(np.pi * X * 8)) ** .45; q = q * (.93 + .07 * abs(np.sin(np.pi * Y * 6)) ** .3); w = noise(n, (6, 90, 128), 7)
    img(np.stack([(.45 + .5 * q) * (.88 + .25 * (g - .5))] * 3, 2), "quilt.png"); img(nrm(q * 6 + w * .8, 1.4), "quilt_n.png")
    # leather
    c = noise(n, (30, 60, 110), 9); big = noise(n, (3, 6, 14), 10); l = .55 + .5 * (big - .5) + .25 * (c - .5)
    img(np.stack([l * .62, l * .40, l * .26], 2), "leather.png"); img(nrm(c * 1.5 + big, 2.2), "leather_n.png")
    # steel: scratches and stains
    r = np.random.default_rng(11); im = Image.new("L", (n * 3, n * 3), 0); d = ImageDraw.Draw(im)
    for _ in range(420):
        x, y, a, L = r.random() * n, r.random() * n, r.normal(.2, .7), r.exponential(40)
        for ox in range(3):
            for oy in range(3): d.line([(x + ox * n, y + oy * n), (x + ox * n + np.cos(a) * L, y + oy * n + np.sin(a) * L)], fill=int(r.integers(40, 180)))
    sc = np.asarray(im.crop((n, n, 2 * n, 2 * n))) / 255.; st = noise(n, (4, 9, 21, 50), 12); m = .60 + .22 * (st - .5) + sc * .10
    img(np.stack([m, m * 1.005, m * 1.02], 2), "steel.png"); img(nrm(-sc * .5 + noise(n, (6, 12), 13) * 1.5, 1.6), "steel_n.png")
    img(np.stack([np.ones((n, n)), np.clip(.34 + .5 * (st - .45) + sc * .2, .16, .8), np.ones((n, n))], 2), "steel_orm.png")
    f = np.random.default_rng(4).random((n, n)); f = np.asarray(Image.fromarray((f * 255).astype(np.uint8)).resize((n, n // 10)).resize((n, n), 1)) / 255.
    img(np.stack([(.25 + .5 * f) * k for k in (.62, .48, .36)], 2), "fur.png"); img(nrm(f, 3), "fur_n.png")
    heraldry(); painted()


def heraldry():
    n = 1024
    for t, (field, charge, trim) in enumerate((((22, 48, 120), (214, 168, 62), (214, 168, 62)), ((140, 20, 22), (226, 212, 180), (226, 212, 180)))):
        im = Image.new("RGB", (n, n), field); d = ImageDraw.Draw(im)
        if t == 0:   # gold cross flory
            d.rectangle((482, 150, 542, 640), fill=charge); d.rectangle((300, 300, 724, 360), fill=charge)
            for x, y, dx, dy in ((512, 150, 0, -1), (512, 640, 0, 1), (300, 330, -1, 0), (724, 330, 1, 0)):
                px, py = -dy, dx
                d.polygon([(x + dx * 78, y + dy * 78), (x + px * 34, y + py * 34), (x - dx * 14, y - dy * 14), (x - px * 34, y - py * 34)], fill=charge)
                for s in (-1, 1): cx, cy = x + px * 52 * s + dx * 12, y + py * 52 * s + dy * 12; d.ellipse((cx - 26, cy - 26, cx + 26, cy + 26), fill=charge)
        else:        # three pale chevrons
            for k in range(3):
                y = 190 + k * 175; d.polygon([(512, y), (830, y + 235), (830, y + 325), (512, y + 88), (194, y + 325), (194, y + 235)], fill=charge)
        d.rectangle((0, 985, n, 1003), fill=trim)
        a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.2))) / 255.; g = noise(n, (4, 9, 30, 130), 20 + t); y = np.linspace(0, 1, n)[:, None]
        a = a * (.80 + .45 * (g - .5))[:, :, None]; mud = np.clip((y - .72) * 2.6, 0, 1) * np.clip(g * 1.6 - .3, 0, 1); a = a * (1 - mud[:, :, None] * .6) + np.array([.20, .15, .10]) * mud[:, :, None] * .6
        img(a, f"tabard_{['blue', 'red'][t]}.jpg", quality=90)


def painted():
    """Skins and hair come from the MakeHuman packs; the tunic is recoloured per team."""
    for nm, src in (("skin_knight", "young_caucasian_male2"), ("skin_huskarl", "young_caucasian_male"), ("skin_manatarms", "old_caucasian_male"), ("skin_outlaw", "middleage_caucasian_male")):
        d = SYS + "skins/" + src; f = [x for x in os.listdir(d) if x.lower().endswith((".png", ".jpg")) and "diffuse" in x.lower()] or [x for x in os.listdir(d) if x.lower().endswith(".png")]
        Image.open(f"{d}/{f[0]}").convert("RGB").resize((2048, 2048), 1).save(f"{OUT}/{nm}.jpg", quality=88)
    e = SYS + "eyes/materials"; Image.open(e + "/brown_eye.png").convert("RGBA").resize((256, 256), 1).convert("RGB").save(f"{OUT}/eye.png")
    for x in ("001", "012", "008", "006"): Image.open(f"{SYS}eyebrows/eyebrow{x}/eyebrow{x}.png").convert("RGBA").resize((256, 256), 1).save(f"{OUT}/brow_eyebrow{x}.png")
    for nm, p in (("beard", "beard_viking/BeardViking"), ("moustache", "moustache_viking/MoustacheViking")):
        im = Image.open(f"{VIK}clothes/{p}.png").convert("RGBA"); im.resize((512, 512), 1).save(f"{OUT}/{nm}.png")
    Image.open(VIK + "clothes/boots_viking/BootsViking.png").convert("RGB").resize((512, 512), 1).save(f"{OUT}/vboots.jpg", quality=88)
    t = Image.open(VIK + "clothes/tunic_viking/TUNIC_Viking.png").convert("RGB").resize((1024, 1024), 1); a = np.asarray(t) / 255.
    a = a.copy(); y0, y1, x0, x1 = 235, 350, 165, 265      # paint out the chest badge with clean mail beside it
    a[y0:y1, x0:x1] = a[y0:y1, x1 + 2:x1 + 2 + (x1 - x0)]
    lum = a.mean(2); Yy, Xx = np.mgrid[0:1024, 0:1024] / 1024.; sat = a.max(2) - a.min(2)
    mail = ((Yy > .145) & (Yy < .465) & (((Xx > .09) & (Xx < .345)) | ((Xx > .56) & (Xx < .80)))) & (a[:, :, 1] > a[:, :, 2] * 1.02)
    mail = np.asarray(Image.fromarray((mail * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(9)).filter(ImageFilter.GaussianBlur(2))) / 255.
    gold = np.clip((a[:, :, 0] - a[:, :, 2] - .10) * 12, 0, 1) * (1 - mail)
    for nm, c in (("blue", (.075, .115, .24)), ("red", (.30, .045, .04))):
        cloth = np.array(c)[None, None] * (.35 + lum[:, :, None] * 5.2); m = (a * [1.25, 1.2, 1.3] + .03); o = cloth * (1 - mail[:, :, None]) + m * mail[:, :, None]; o = o * (1 - gold[:, :, None]) + np.array([.62, .47, .22]) * gold[:, :, None]
        img(o, f"vtunic_{nm}.jpg", quality=90)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); a = sys.argv[1:]
    if not a or "textures" in a: textures()
    for f in (knight, huskarl, manatarms, outlaw):
        if not a or "bodies" in a or f.__name__ in a: f()
