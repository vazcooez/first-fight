"""Builds assets/horse/horse.glb: a war horse carved from smooth-blended muscle shapes, skinned, with tack and trapper.
+Z is forward, +Y up."""
import os
import bpy
import numpy as np
from skimage.measure import marching_cubes
from scipy.ndimage import gaussian_filter1d
import mh
from glb import Glb
from build import tris

OUT = os.path.dirname(os.path.abspath(__file__)) + "/../../assets/horse/horse.glb"
A = lambda *v: np.array(v, float)
J = dict(root=A(0, 0, 0), body=A(0, 1.20, -.10), neck1=A(0, 1.30, .55), neck2=A(0, 1.60, .83), head=A(0, 1.86, 1.05), jawtip=A(0, 1.44, 1.42),
         tail1=A(0, 1.40, -.93), tail2=A(0, 1.17, -1.07), tail3=A(0, .85, -1.10), tailtip=A(0, .45, -1.08))
SIDE = dict(shoulder=A(.15, 1.13, .60), elbow=A(.165, .93, .44), knee=A(.155, .53, .49), ffet=A(.15, .19, .47), ftoe=A(.15, .02, .55),
            hip=A(.13, 1.22, -.58), stifle=A(.19, .94, -.40), hock=A(.16, .60, -.80), hfet=A(.155, .20, -.77), htoe=A(.155, .02, -.68))
BONES = ["root", "body", "neck1", "neck2", "head", "tail1", "tail2", "tail3"]; PAR = dict(body="root", neck1="body", neck2="neck1", head="neck2", tail1="body", tail2="tail1", tail3="tail2")
SEG = dict(body=[(A(0, 1.15, .45), A(0, 1.2, -.6))], neck1=[(J["neck1"], J["neck2"])], neck2=[(J["neck2"], J["head"])], head=[(J["head"], J["jawtip"])], tail1=[(J["tail1"], J["tail2"])], tail2=[(J["tail2"], J["tail3"])], tail3=[(J["tail3"], J["tailtip"])])
for s, m in (("l", 1), ("r", -1)):
    M = A(m, 1, 1); par = "body"
    for ch in (("shoulder", "elbow", "knee", "ffet", "ftoe"), ("hip", "stifle", "hock", "hfet", "htoe")):
        par = "body"
        for a, b in zip(ch[:-1], ch[1:]): n = f"{a}_{s}"; BONES.append(n); PAR[n] = par; J[n] = SIDE[a] * M; SEG[n] = [(SIDE[a] * M, SIDE[b] * M)]; par = n


def cone(p, a, b, ra, rb, sx=1., sq=None):
    """Tapered capsule; sx < 1 flattens it sideways."""
    q = p.copy(); c = (a + b) / 2
    if sx != 1: q = q.copy(); q[:, 0] = (q[:, 0] - c[0]) / sx + c[0]
    d = b - a; t = np.clip(((q - a) @ d) / (d @ d), 0, 1); return (np.linalg.norm(q - a - t[:, None] * d, axis=1) - (ra + (rb - ra) * t)) * min(1, sx)


def ell(p, c, r, tilt=0.):
    q = p - c
    if tilt: q = q @ mh.rodrigues((1, 0, 0), np.radians(tilt))
    k = np.linalg.norm(q / r, axis=1); return k * (k - 1) / np.maximum(np.linalg.norm(q / np.square(r), axis=1), 1e-6)


def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)


def sdf(P):
    p = P.copy(); p[:, 0] = abs(p[:, 0]); S = SIDE
    # trunk
    d = ell(p, A(0, 1.12, .02), A(.275, .325, .62)); d = smin(d, ell(p, A(0, 1.17, .42), A(.235, .335, .36), -8), .12); d = smin(d, ell(p, A(.06, 1.24, -.60), A(.225, .27, .36), 6), .12)
    d = smin(d, cone(p, A(0, 1.40, .34), A(0, 1.36, -.15), .085, .10), .12); d = smin(d, cone(p, A(0, 1.36, -.15), A(0, 1.42, -.62), .10, .09), .10); d = smin(d, ell(p, A(.085, 1.08, .64), A(.105, .15, .115)), .08)
    # neck: deep at the shoulders, crested
    d = smin(d, cone(p, A(0, 1.24, .52), A(0, 1.60, .84), .245, .165, .62), .10); n2 = cone(p, A(0, 1.58, .82), A(0, 1.84, 1.03), .165, .115, .62); d = smin(d, n2, .06); d = smin(d, cone(p, A(0, 1.46, .44), A(0, 1.86, .93), .07, .06, .6), .06)
    # shoulder and upper legs
    d = smin(d, cone(p, A(.14, 1.36, .40), S["shoulder"], .10, .12, .8), .07); d = smin(d, cone(p, S["shoulder"], S["elbow"], .115, .095), .06); d = smin(d, cone(p, S["elbow"] + (0, .02, 0), A(.16, .72, .47), .092, .062), .05)
    d = smin(d, cone(p, A(.16, .72, .47), S["knee"], .06, .045), .04); d = smin(d, ell(p, S["knee"] + (0, 0, .006), A(.046, .062, .050)), .025); d = smin(d, cone(p, S["knee"], S["ffet"], .034, .030, .9), .03); d = smin(d, cone(p, S["knee"] + (0, -.06, -.024), S["ffet"] + (0, .03, -.026), .016, .016), .015)
    d = smin(d, ell(p, S["ffet"] + (0, 0, -.006), A(.040, .044, .046)), .02); d = smin(d, cone(p, S["ffet"], S["ftoe"] + (0, .075, -.03), .033, .036), .02)
    d = smin(d, cone(p, S["hip"], S["stifle"], .19, .135, .80), .09); d = smin(d, cone(p, A(.13, 1.18, -.80), A(.155, .86, -.66), .12, .085, .85), .08); d = smin(d, cone(p, S["stifle"], A(.17, .74, -.64), .105, .062, .85), .06)
    d = smin(d, cone(p, A(.17, .74, -.64), S["hock"], .060, .046, .85), .04); d = smin(d, cone(p, A(.16, .82, -.72), S["hock"] + (0, .035, -.045), .028, .022), .03); d = smin(d, ell(p, S["hock"] + (0, 0, -.004), A(.044, .066, .058), 20), .03)
    d = smin(d, cone(p, S["hock"], S["hfet"], .040, .032, .9), .03); d = smin(d, ell(p, S["hfet"] + (0, 0, -.006), A(.041, .045, .047)), .02); d = smin(d, cone(p, S["hfet"], S["htoe"] + (0, .075, -.03), .034, .037), .02)
    # head
    h = cone(p, A(0, 1.84, 1.06), A(0, 1.68, 1.22), .108, .098, .74); h = smin(h, ell(p, A(.045, 1.70, 1.13), A(.050, .115, .10), 40), .04); h = smin(h, cone(p, A(0, 1.70, 1.22), A(0, 1.475, 1.415), .088, .060, .72), .05); h = smin(h, ell(p, A(0, 1.455, 1.425), A(.056, .066, .062)), .03)
    h = smin(h, ell(p, A(0, 1.405, 1.40), A(.036, .034, .042)), .02); h = smin(h, ell(p, A(.070, 1.785, 1.19), A(.020, .024, .034), 42), .025); h = np.maximum(h, -ell(p, A(.040, 1.470, 1.468), A(.013, .021, .014), 25) - .0); h = np.maximum(h, -cone(p, A(0, 1.425, 1.49), A(.06, 1.455, 1.385), .003, .003)); h = np.maximum(h, -ell(p, A(.088, 1.785, 1.194), A(.012, .014, .019), 42))
    e = cone(p, A(.050, 1.93, 1.03), A(.062, 2.055, 1.055), .030, .006); e = np.maximum(e, -cone(p, A(.054, 1.97, 1.075), A(.064, 2.05, 1.085), .022, .004)); h = smin(h, e, .02)
    return smin(d, h, .045)


def surface():
    s = .0135; lo, hi = A(-.42, .03, -1.12), A(.42, 2.10, 1.56); g = [np.arange(a, b, s) for a, b in zip(lo, hi)]; X = np.stack(np.meshgrid(*g, indexing="ij"), -1); D = np.concatenate([sdf(c.reshape(-1, 3)) for c in np.array_split(X, 24)]).reshape(X.shape[:3])
    v, f, n, _ = marching_cubes(D, 0, spacing=(s,) * 3); v = v + lo
    me = bpy.data.meshes.new("h"); me.from_pydata(v.tolist(), [], f.tolist()); o = bpy.data.objects.new("h", me); bpy.context.collection.objects.link(o); m = o.modifiers.new("d", "DECIMATE"); m.ratio = 17000 / len(f)
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); e.calc_loop_triangles(); return np.array([x.co for x in e.vertices]), np.array([t.vertices for t in e.loop_triangles])


def grad(v, e=.004): I = np.eye(3) * e; n = np.stack([sdf(v + I[k]) - sdf(v - I[k]) for k in range(3)], 1); return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def weights(v):
    W = np.zeros((len(v), len(BONES)))
    for i, b in enumerate(BONES):
        if b not in SEG: continue
        d = np.min([cone(v, a, c, 0, 0) for a, c in SEG[b]], 0)
        if b == "body": d = np.maximum(d - .24, 0) + .02
        if b == "neck1": d = d * .75
        if b.startswith("tail"): d = d + .3
        if b[-2:] in ("_l", "_r"):
            d = d + np.where(v[:, 0] * (1 if b[-1] == "l" else -1) < 0, .5, 0)
            if b.startswith("shoulder"): d = d + np.clip((v[:, 1] - 1.0) * .55, 0, 1) + .02
            if b.startswith("hip"): d = d + np.clip((v[:, 1] - 1.08) * .55, 0, 1)
        W[:, i] = 1 / (d + .012) ** 5
    return W / W.sum(1, keepdims=True)


def rigid(v, b): W = np.zeros((len(v), len(BONES))); W[:, BONES.index(b)] = 1; return W


def side_x(y, z, off):
    """Outer half-width of the body at height y, along z."""
    x = np.linspace(0, .5, 101); P = np.stack([x, np.full(101, y), np.full(101, z)], 1); i = np.where(sdf(P) < off)[0]; return x[i[-1]] if len(i) else 0


def top_y(z, x=0.): y = np.linspace(1.0, 1.9, 300); P = np.stack([np.full(300, x), y, np.full(300, z)], 1); i = np.where(sdf(P) < 0)[0]; return y[i[-1]] if len(i) else 1.2


def normals(v, F): t = tris(F); fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); n = np.zeros_like(v); [np.add.at(n, t[:, k], fn) for k in range(3)]; return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def grid(R):
    """Two-sided sheet through rows of points."""
    R = np.array(R); r, c = R.shape[:2]; v = R.reshape(-1, 3); F = [[i * c + k, i * c + k + 1, (i + 1) * c + k + 1, (i + 1) * c + k] for i in range(r - 1) for k in range(c - 1)]; return v, F


def drape(z, off, low, n=22, hang=None):
    """Cross-section over the back: from the left hem up and over to the right hem."""
    o = A(0, 1.14, z); P = []
    for a in np.linspace(0, np.pi, n):
        d = A(np.cos(a), np.sin(a), 0); t = np.linspace(.05, .6, 160); i = np.where(sdf(o + t[:, None] * d) < off)[0]; P.append(o + d * (t[i[-1]] if len(i) else .3))
    P = np.array(P); w = max(P[:, 0].max(), .24)
    if hang is None: return P
    k = 7; ys = np.linspace(1.14, low, k + 1)[1:]; sk = lambda s: [A(s * (w + .10 * ((1.14 - y) / (1.14 - low)) ** .7 + .012 * np.sin(z * 23 + s) * (1.14 - y) * 3), y, z) for y in ys]
    return np.array(sk(1)[::-1] + list(P) + sk(-1))


def main():
    pr = []
    def add(mat, v, F, w, col=None, uv=None, n=None, scale=1.): v = np.asarray(v, float); t = tris(F); n = normals(v, F) if n is None else n; pr.append(dict(mat=mat, v=v, n=n, tri=t, uv=uv if uv is not None else np.stack([v[:, 2] + v[:, 0] * .5, -v[:, 1]], 1) * scale, col=np.hstack([np.ones((len(v), 3)) if col is None else col, np.ones((len(v), 1))]), w=w))
    v, f = surface(); n = grad(v); f = f if np.einsum("ij,ij->i", np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), n[f[:, 0]]).mean() > 0 else f[:, ::-1]
    # colour: darker lower legs and muzzle, shading in the folds, faint mottling
    y, z = v[:, 1], v[:, 2]; leg = np.clip((.66 - y) / .22, 0, 1) * (z < 1.2); muz = np.clip(1 - np.linalg.norm(v - A(0, 1.43, 1.44), axis=1) / .13, 0, 1) ** .6; ear = np.clip((y - 1.98) / .08, 0, 1)
    ao = np.clip(1 - np.clip(.05 - sdf(v + n * .05), 0, .05) / .05 * .9, .35, 1); belly = 1 - .25 * np.clip((1.0 - y) / .2, 0, 1); r = np.random.default_rng(2); fr = r.normal(size=(9, 3)) * 9; mot = 1 + .05 * np.sin(v @ fr.T + r.uniform(0, 6, 9)).mean(1) * 3; dark = 1 - .72 * np.maximum(np.maximum(leg, muz), ear * .8); c = np.stack([ao * belly * mot * dark] * 3, 1)
    add("coat", v, f, weights(v), c, n=n)
    for m in (1, -1):
        for b, t in (("ffet", "ftoe"), ("hfet", "htoe")):     # hooves
            c0 = SIDE[t] * (m, 1, 1); a = np.linspace(0, 2 * np.pi, 18, endpoint=False); R = [np.stack([np.cos(a) * q * .92 + c0[0], np.full(18, h), np.sin(a) * q + c0[2] + s], 1) for q, h, s in ((.001, .0, .0), (.064, .0, .0), (.062, .012, -.002), (.047, .088, -.030), (.035, .10, -.034))]
            vv = np.vstack(R); F = [[i * 18 + k, (i + 1) * 18 + k, (i + 1) * 18 + (k + 1) % 18, i * 18 + (k + 1) % 18] for i in range(4) for k in range(18)]; add("hoof", vv, F, rigid(vv, f"{b}_{'l' if m > 0 else 'r'}"))
        a, b = np.meshgrid(np.linspace(0, np.pi, 9), np.linspace(0, 2 * np.pi, 12, endpoint=False), indexing="ij"); q = np.stack([np.cos(a), np.sin(a) * np.cos(b), np.sin(a) * np.sin(b)], -1).reshape(-1, 3); e = q * (.012, .0145, .0195) @ mh.rodrigues((1, 0, 0), np.radians(42)).T + A(.079 * m, 1.785, 1.194); F = [[i * 12 + k, i * 12 + (k + 1) % 12, (i + 1) * 12 + (k + 1) % 12, (i + 1) * 12 + k] for i in range(8) for k in range(12)]; add("eye", e, F, rigid(e, "head"))
    # mane, forelock and tail: tapered locks
    r = np.random.default_rng(4)
    def lock(p, d, L, w, wt, out, k=7, g=1.):
        P = [p]; d = d / np.linalg.norm(d)
        for i in range(k): d = d + A(0, -.42 * g, 0) + r.normal(0, .07, 3); d /= np.linalg.norm(d); P.append(P[-1] + d * L / k)
        P = np.array(P)
        for i in range(1, len(P)):       # keep it off the skin
            for _ in range(2): q = P[i:i + 1]; s = sdf(q)[0]; P[i] += grad(q)[0] * max(0, out - s)
        T = np.gradient(P, axis=0); S = np.cross(T, grad(P)); S /= np.maximum(np.linalg.norm(S, axis=1, keepdims=True), 1e-6); W = w * np.array([.7, 1, 1, .95, .85, .7, .45, .06])[:, None]; N = np.cross(S, T); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
        V = np.stack([P - S * W, P + N * w * .5 * (W / w), P + S * W], 1).reshape(-1, 3); F = [[i * 3 + a, i * 3 + a + 1, i * 3 + a + 4, i * 3 + a + 3] for i in range(k) for a in range(2)]; F += [q[::-1] for q in F]
        add("hair", V, F, wt(V), np.repeat(np.linspace(.6, 1.15, k + 1), 3)[:, None] * np.ones(3) * r.uniform(.7, 1.15), uv=np.tile(np.stack([np.tile([0, .5, 1], k + 1), np.repeat(np.linspace(0, 1, k + 1), 3)], 1), 1))
    nk = lambda V: weights(np.clip(V, [-.02, 0, -2], [.02, 3, 3]) + 0)
    for t in np.sort(r.uniform(0, 1, 150)):
        c0 = A(0, 1.50, .42) * (1 - t) + A(0, 1.955, 1.02) * t; yy = np.linspace(-.12, .16, 60); q = c0 + np.stack([yy * 0, yy * .8, -yy * .6], 1); i = np.where(sdf(q) < 0)[0]; p = q[i[-1]] if len(i) else c0; sd = 1 if r.random() < .82 else -1; W0 = weights(p[None]); lock(p + (r.uniform(-.012, .012), 0, 0), A(sd * .9, .35, r.uniform(-.2, .2)), r.uniform(.20, .32) * (1.1 - .3 * t), .017, lambda V: np.repeat(W0, len(V), 0), .012)
    for _ in range(14): lock(A(r.uniform(-.03, .03), 1.95, 1.05), A(r.uniform(-.3, .3), .2, 1), r.uniform(.14, .24), .014, lambda V: rigid(V, "head"), .010)
    def tw(V): W = np.zeros((len(V), len(BONES))); y = V[:, 1]; a = np.clip((1.28 - y) / .16, 0, 1); b = np.clip((.98 - y) / .2, 0, 1); W[:, 5] = 1 - a; W[:, 6] = a * (1 - b); W[:, 7] = a * b; return W
    for _ in range(110): lock(A(r.uniform(-.03, .03), 1.40 - r.uniform(0, .05), -.90), A(r.normal(0, .22), .25, -1), r.uniform(.75, 1.02), .020, tw, .0, g=.95)
    # trapper, saddle and bridle
    Z = np.linspace(-1.0, .24, 26); v, F = grid([drape(z, .020 + .012 * np.cos(z * 9), .74 + .02 * np.sin(z * 14), hang=True) for z in Z]); n = normals(v, F); s = np.sign((n * (v - A(0, 1.0, -.3))).sum(1).mean()); F = F if s > 0 else [q[::-1] for q in F]; W = weights(v) * 0; W[:, 1] = 1
    u = np.stack([np.tile(np.linspace(0, 1, 36), len(Z)), np.repeat(np.linspace(0, 1, len(Z)), 36)], 1); hem = np.minimum(u[:, 0], 1 - u[:, 0]) < .05
    add("team", v, F, W, np.where(hem[:, None], A(2.6, 2.2, 1.4), 1.), uv=np.stack([v[:, 2], np.cumsum(np.r_[0, np.linalg.norm(np.diff(v, axis=0), axis=1)]) % 50], 1)); add("team", v - normals(v, F) * .004, [q[::-1] for q in F], W, np.full((len(v), 3), .6))
    Zs = np.linspace(-.36, .20, 22); R = []
    for z in Zs:
        k = (z + .08) / .28; q = drape(z, .040, 0, 25); a = np.linspace(-1, 1, 25); lift = (.13 * max(0, k) ** 3 + .16 * max(0, -k) ** 3) * np.exp(-(a / .42) ** 2) + .022 * np.exp(-(a / .35) ** 2); m = abs(a) < .86 - .15 * k * k; q = q + np.stack([0 * a, lift, 0 * a], 1); R.append(q[3:-3])
    v, F = grid(R); n = normals(v, F); F = F if (n[:, 1]).mean() > 0 else [q[::-1] for q in F]; W = rigid(v, "body"); add("leather", v, F, W); add("leather", v - A(0, .02, 0), [q[::-1] for q in F], W, np.full((len(v), 3), .5))
    def band(P, w, mat, b, th=.004, col=None):      # flat strap along points
        P = np.array(P, float); T = np.gradient(P, axis=0); N = grad(P); S = np.cross(T, N); S /= np.maximum(np.linalg.norm(S, axis=1, keepdims=True), 1e-9); V = np.stack([P - S * w - N * th, P - S * w + N * th, P + S * w + N * th, P + S * w - N * th], 1).reshape(-1, 3); F = [[i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k] for i in range(len(P) - 1) for k in range(4)]; F += [q[::-1] for q in F]; add(mat, V, F, rigid(V, b) if isinstance(b, str) else b(V))
    def loop(c, nrm, off, k=33):
        nrm = nrm / np.linalg.norm(nrm); e1 = np.cross(nrm, A(1, 0, 0)); e1 /= np.linalg.norm(e1); e2 = A(1, 0, 0); P = []
        for a in np.linspace(0, 2 * np.pi, k): d = e1 * np.cos(a) + e2 * np.sin(a); t = np.linspace(.005, .7, 300); i = np.where(sdf(c + t[:, None] * d) > off)[0]; P.append(c + d * t[i[0]])
        return P
    hd = A(0, -.42, .37); band(loop(A(0, 1.565, 1.325), hd, .006), .011, "leather", "head"); band(loop(A(0, 1.80, 1.09), hd + A(0, .05, -.35), .006), .011, "leather", "head"); band(loop(A(0, 1.09, .16), A(0, 0, 1), .034), .03, "leather", "body")
    for m in (1, -1):
        t = np.linspace(0, 1, 12)[:, None]; P = (1 - t) * A(.075 * m, 1.78, 1.15) + t * A(.05 * m, 1.50, 1.385); P = np.array([q + grad(q[None])[0] * (.007 - sdf(q[None])[0]) for q in P]); band(P, .008, "leather", "head")
        P = np.array([A(.055 * m, 1.485, 1.40), A(.13 * m, 1.52, 1.18), A(.17 * m, 1.55, .90), A(.13 * m, 1.62, .58), A(.05 * m, 1.72, .30)]); t = np.linspace(0, 4, 25); P = np.stack([np.interp(t, range(5), P[:, k]) for k in range(3)], 1); P = gaussian_filter1d(P, 1.6, axis=0, mode="nearest"); th = np.linspace(0, 1, 25)
        def rw(V, th=th): W = np.zeros((len(V), len(BONES))); a = np.repeat(th, 4); W[:, 4] = np.clip(1 - a * 2.2, 0, 1); W[:, 1] = np.clip(a * 2.2 - 1.0, 0, 1); W[:, 2] = np.clip(1 - W[:, 4] - W[:, 1], 0, 1); return W / W.sum(1, keepdims=True)
        band(P, .008, "leather", rw, .003)
        x = .39 * m; band([A(.33 * m, 1.30, .02), A(.375 * m, 1.16, .05), A(x, 1.09, .09), A(x, 1.035, .10)], .014, "leather", "body")
        a = np.linspace(0, 2 * np.pi, 17); band(np.stack([x + np.cos(a) * .062, .965 + np.sin(a) * .068, np.full(17, .10)], 1), .012, "steel", "body", .004)
    g = Glb(); g.skeleton(BONES, PAR, J, {}); P = []
    m = {}
    for p in pr: m.setdefault(p["mat"], []).append(p)
    for k, ps in m.items():
        o, T = 0, []
        for p in ps: T.append(p["tri"] + o); o += len(p["v"])
        P.append(dict(mat=k, tri=np.vstack(T), **{a: np.vstack([p[a] for p in ps]) for a in ("v", "n", "uv", "col", "w")}))
    g.mesh("horse", P); g.save(OUT); print({q["mat"]: len(q["tri"]) for q in P}, "back height", [round(top_y(z), 3) for z in (.35, .0, -.1, -.5)])


if __name__ == "__main__": main()
