"""Builds assets/arms/*.glb. Grip at the origin, blade along +Y, edge along +X. Shields face +Z."""
import json, os, sys
import numpy as np
import bpy
from PIL import Image, ImageDraw, ImageFilter
import mh
from glb import Glb
from build import norms, tris, noise, nrm, img

OUT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../../assets/arms"); TEX = mh.SRC + "/tex/"


class Arm:
    def __init__(self): self.p = []

    def add(self, mat, v, F, smooth=30, uv=None, col=(1, 1, 1)):
        """Auto-smooth: corners share a normal only when their faces meet at less than `smooth` degrees."""
        v = np.asarray(v, float); t = tris(F); fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); ok = np.linalg.norm(fn, axis=1) > 1e-12; t, fn = t[ok], fn[ok]; un = fn / np.linalg.norm(fn, axis=1, keepdims=True)
        w = {tuple(np.round(p, 5)): i for i, p in reversed(list(enumerate(v)))}; key = [w[tuple(np.round(p, 5))] for p in v]
        at = {}
        for i, f in enumerate(t):
            for k in f: at.setdefault(key[k], []).append(i)
        V, N, U, T = [], [], [], []; c = np.cos(np.radians(smooth))
        for i, f in enumerate(t):
            ax = np.argmax(abs(un[i]))
            for k in f:
                n = sum((fn[j] for j in at[key[k]] if un[j] @ un[i] > c), np.zeros(3)); N.append(n / np.linalg.norm(n)); V.append(v[k])
                U.append(uv[k] if uv is not None else ((v[k][2] if ax == 0 else v[k][0]), -(v[k][1] if ax != 1 else v[k][2])))
            T.append([len(V) - 3, len(V) - 2, len(V) - 1])
        self.p.append(dict(mat=mat, v=np.array(V), n=np.array(N), uv=np.array(U), tri=np.array(T), col=np.tile([*col, 1.], (len(V), 1)))); return self

    def loft(self, mat, rings, cap=True, **k):
        """rings: list of equal-length closed loops (each n x 3), counter-clockwise seen from +Y."""
        n = len(rings[0]); v = np.vstack(rings); F = [[r * n + i, (r + 1) * n + i, (r + 1) * n + (i + 1) % n, r * n + (i + 1) % n] for r in range(len(rings) - 1) for i in range(n)]
        if cap: F += [[0, i, i + 1] for i in range(1, n - 1)]; o = (len(rings) - 1) * n; F += [[o, o + i + 1, o + i] for i in range(1, n - 1)]
        return self.add(mat, v, F, **k)

    def tube(self, mat, prof, sx=1., sz=1., n=14, at=(0, 0, 0), **k):
        a = np.linspace(0, 2 * np.pi, n, endpoint=False); return self.loft(mat, [np.stack([np.cos(a) * r * sx, np.full(n, y), np.sin(a) * r * sz], 1)[::1] + at for r, y in prof], **k)

    def bar(self, mat, prof, ax=0, n=10, at=(0, 0, 0), flat=1., **k):
        """A tube along X (or Z)."""
        a = np.linspace(0, 2 * np.pi, n, endpoint=False); R = []
        for q in prof:
            r, x = q[:2]; dy = q[2] if len(q) > 2 else 0; y, z = np.cos(a) * r, np.sin(a) * r * flat; R.append(np.stack([np.full(n, x), y + dy, z] if ax == 0 else [z, y + dy, np.full(n, x)], 1) + at)
        return self.loft(mat, R, **k)

    def blade(self, L, w0, w1, t0, t1, point=.10, y0=.0, fuller=.62, curve=0., single=False, n=26, x0=0.):
        """Diamond section with a hollow fuller running up the middle."""
        R = []
        for y in np.concatenate([np.linspace(0, 1 - point, n), 1 - point + point * np.sin(np.linspace(0, np.pi / 2, 9)[1:])]):
            k = max(0, (y - (1 - point)) / point); w = (w0 + (w1 - w0) * y) * np.sqrt(max(0, 1 - k ** 2)) / 2 + .0006; t = (t0 + (t1 - t0) * y) / 2 * (1 - .75 * k)
            f = .55 if y < fuller else .55 + .45 * min(1, (y - fuller) / .05); c = curve * y * y + x0; g = w * .22
            if single: S = [(w, 0), (w * .2, t), (-w * .86, t), (-w, t * .6), (-w, -t * .6), (-w * .86, -t), (w * .2, -t)]
            else: S = [(w, 0), (w * .42, t * .92), (g, t * f), (-g, t * f), (-w * .42, t * .92), (-w, 0), (-w * .42, -t * .92), (-g, -t * f), (g, -t * f), (w * .42, -t * .92)]
            R.append(np.array([(x + c, y0 + y * L, -z) for x, z in S]))
        return self.loft("blade", R, smooth=22)

    def save(self, name):
        g = Glb(); m = {}
        for p in self.p: m.setdefault(p["mat"], []).append(p)
        P = []
        for k, ps in m.items():
            o, T = 0, []
            for p in ps: T.append(p["tri"] + o); o += len(p["v"])
            P.append(dict(mat=k, tri=np.vstack(T), **{a: np.vstack([p[a] for p in ps]) for a in ("v", "n", "uv", "col")}))
        g.mesh(name, P); g.save(f"{OUT}/{name}.glb"); v = np.vstack([p["v"] for p in self.p]); print(name, sum(len(p["tri"]) for p in self.p), "tris", v.min(0).round(2), v.max(0).round(2), list(m))


def grip(a, y0, y1, r=.0135, wire=True):
    n = 18; a.tube("wrap", [(r * (1.0 + .10 * np.sin(np.pi * k / n) + (.05 if k % 2 else 0)), y0 + (y1 - y0) * k / n) for k in range(n + 1)], 1.15, .85, 12, smooth=50)
    for y in (y0, y1): a.tube("brass", [(r * 1.22, y - .004), (r * 1.3, y), (r * 1.22, y + .004)], 1.15, .9)


def pommel(a, y, r=.026, t=.012, brass=False):
    a.bar("brass" if brass else "steel", [(.004, -t), (r * .7, -t), (r, -t * .5), (r, t * .5), (r * .7, t), (.004, t)], 2, 20, (0, y, 0))


def sword():
    a = Arm(); a.blade(.84, .052, .030, .0065, .0035, .09, .066); grip(a, -.052, .046)
    a.bar("steel", [(.010, -.105, .006), (.008, -.10, .004), (.0065, -.05), (.0085, 0), (.0065, .05), (.008, .10, .004), (.010, .105, .006)], at=(0, .056, 0)); pommel(a, -.078); a.save("sword")


def falchion():
    a = Arm(); R = []
    for y in np.linspace(0, 1, 30):   # broad, clipped tip
        w = .036 + .030 * np.sin(min(1, y * 1.12) * np.pi / 2) ** 2; back = -.018 + .012 * y; edge = back + w * (1 if y < .80 else np.sqrt(max(.0004, 1 - ((y - .80) / .20) ** 2))); back = back if y < .86 else back + (y - .86) * .09; t = .0032 - .0014 * y; edge = max(edge, back + .001)
        m = back + (edge - back) * .5; R.append(np.array([(x, .060 + y * .70, -z) for x, z in ((edge, 0), (m, t), (back, t), (back, -t), (m, -t))]))
    a.loft("blade", R, smooth=25); grip(a, -.05, .042); a.bar("steel", [(.008, -.07, -.01), (.006, -.05), (.008, 0), (.006, .06), (.009, .085, .01)], at=(0, .052, 0)); pommel(a, -.074, .023, .012, True); a.save("falchion")


def greatsword():
    a = Arm(); a.blade(1.14, .056, .030, .0075, .004, .07, .078, .55); grip(a, -.285, .056, .0145)
    a.bar("steel", [(.013, -.150, .0), (.008, -.142), (.0075, -.07), (.010, 0), (.0075, .07), (.008, .142), (.013, .150)], at=(0, .068, 0)); pommel(a, -.318, .030, .015)
    for s in (-1, 1): a.loft("blade", [np.array([(s * .028, .20, .003), (s * .060, .235, 0), (s * .028, .25, .0), (s * .028, .20, -.003)][::s])[:, :], np.array([(s * .027, .205, .002), (s * .058, .236, 0), (s * .027, .247, .0), (s * .027, .205, -.002)][::s])], cap=True)
    a.save("greatsword")


def axe():
    a = Arm(); a.tube("wood", [(.0165, -.50), (.0175, -.48), (.0155, -.1), (.0145, .4), (.0155, .80)], .85, 1.1, 14, smooth=60)
    a.tube("wrap", [(.0185, -.12), (.0185, .10)], .85, 1.1); a.tube("steel", [(.022, .635), (.024, .64), (.024, .775), (.022, .78)], 1, 1, 16); a.tube("steel", [(.017, -.515), (.019, -.50), (.0185, -.47)], .9, 1.1)
    R = []     # bearded head: thick at the eye, thin sweeping edge
    for k in np.linspace(0, 1, 14):
        x = .018 + k * .150; up = .035 + .055 * k ** 2.2; dn = .040 + .135 * k ** 1.6; t = .014 * (1 - k) ** .8 + .0007; y = .708
        prof = [(y + up, 0), (y + up * .5, t), (y - dn * .5, t), (y - dn, 0), (y - dn * .5, -t), (y + up * .5, -t)]
        bow = lambda yy: .018 * k ** 3 * (1 - ((yy - y + .02) / .11) ** 2); R.append(np.array([(x + bow(q), q, z) for q, z in prof]))
    a.loft("blade", R, smooth=30); a.loft("steel", [np.array([(-.018 - k * .05, .708 + s * (.026 - .010 * k), z * (.012 - .004 * k)) for s, z in ((1, 1), (1, -1), (-1, -1), (-1, 1))]) for k in (0, 1)][::1]); a.save("axe")


def lance():
    a = Arm(); a.tube("wood", [(.018, -.62), (.024, -.60), (.027, -.40), (.030, -.14), (.021, -.10), (.021, .10), (.034, .18), (.028, .9), (.022, 1.7), (.017, 2.45)], n=14, smooth=60)
    a.tube("wrap", [(.0235, -.09), (.0235, .09)]); a.tube("steel", [(.030, .10), (.060, .13), (.095, .19), (.100, .20), (.092, .195), (.040, .16)], n=22, smooth=40, cap=False)
    a.tube("steel", [(.0185, 2.36), (.0195, 2.38), (.016, 2.52), (.012, 2.56)]); a.blade(.24, .046, .036, .012, .006, .55, 2.54, .0)
    for s in range(7):       # painted spiral band
        pass
    v, F = [], []
    for k in range(9):       # pennon, waving
        x = .02 + k * .055; h = .10 * (1 - .75 * k / 8); z = .020 * np.sin(k * .9); v += [(x, 2.30 + h * .5 - .10, z), (x, 2.30 - h * .5 - .10, z)]
    for k in range(8): o = k * 2; F += [[o, o + 1, o + 3, o + 2], [o + 2, o + 3, o + 1, o]]
    a.add("team", v, F, 80); a.save("lance")


def bow():
    """Longbow: the string side is +X, the target side -X. The game draws the string."""
    a = Arm(); n = 12; t = np.linspace(0, 2 * np.pi, n, endpoint=False); R = []
    for u in np.linspace(-1, 1, 45):
        r = .0165 * (1 - .66 * abs(u) ** 1.7); R.append(np.stack([.17 * abs(u) ** 1.9 + np.cos(t) * r * 1.05, np.full(n, .82 * u), np.sin(t) * r], 1))
    a.loft("wood", R, smooth=60); a.tube("wrap", [(.0185, -.075), (.0195, 0), (.0185, .075)], 1.05, 1.)
    for s_ in (-1, 1): a.tube("leather", [(.0085, y) for y in sorted((s_ * .795, s_ * .825))] + [], at=(.163, 0, 0))
    a.save("bow")


def shaft(a, x=0., z=0., y=0., turn=0.):
    """One arrow along +Y with the nock at the bottom."""
    at = (x, y, z); a.tube("wood", [(.0050, 0), (.0043, .02), (.0043, .74)], n=7, at=at, smooth=60); a.tube("steel", [(.0055, .725), (.0060, .745), (.0105, .752), (.0085, .775), (.0004, .815)], 1., .55, 8, at=at)
    for k in range(3):
        q = turn + k * 2 * np.pi / 3; d = np.array([np.cos(q), 0, np.sin(q)]); o = np.array(at); v = [o + d * r + (0, h, 0) for r, h in ((.004, .025), (.020, .030), (.019, .085), (.004, .135))]; a.add("fletch", v, [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]], 80)


def arrows():
    a = Arm(); shaft(a); a.save("arrow")
    a = Arm(); r = np.random.default_rng(4)
    for x, z in [(0, 0)] + [(.030 * np.cos(q), .030 * np.sin(q)) for q in np.arange(6) * np.pi / 3]: shaft(a, x, z, -.40 + r.uniform(-.02, .02), r.uniform(0, 2))
    for y in (-.16, .16): a.tube("leather", [(.030, y - .018), (.038, y - .014), (.038, y + .014), (.030, y + .018)], n=16, smooth=50)
    a.save("arrows")


def potion():
    a = Arm(); a.tube("glass", [(.004, -.105), (.040, -.105), (.062, -.085), (.070, -.045), (.062, -.005), (.034, .030), (.021, .048), (.020, .085), (.027, .090), (.027, .100), (.018, .102)], n=22, smooth=60)
    a.tube("wood", [(.017, .095), (.019, .130), (.017, .134)], n=12); a.tube("wrap", [(.0235, .052), (.0245, .060), (.0235, .068)], n=14); a.save("potion")


def rim(a, mat, pts, r=.008, n=8):
    """Tube around a closed outline of points."""
    m = len(pts); V = []; c = pts.mean(0)
    for i in range(m):
        t = pts[(i + 1) % m] - pts[i - 1]; t /= np.linalg.norm(t); o = pts[i] - c; o -= t * (o @ t); o /= np.linalg.norm(o); b = np.cross(t, o)
        for k in range(n): q = 2 * np.pi * k / n; V.append(pts[i] + (o * np.cos(q) + b * np.sin(q)) * r)
    F = [[i * n + k, ((i + 1) % m) * n + k, ((i + 1) % m) * n + (k + 1) % n, i * n + (k + 1) % n] for i in range(m) for k in range(n)]; a.add(mat, V, F, 60)


def board(a, outline, depth, W, H, rings=9, thick=.012, y0=0.):
    """Curved shield board. outline(angle) -> (x, y); depth(x, y) -> z. UV covers W x H for the painted face."""
    n = 64; V, F, U = [], [], []
    for s in (0, 1):
        for r in range(rings + 1):
            for k in range(n):
                x, y = outline(2 * np.pi * k / n); q = r / rings; x *= q; y = y0 + (y - y0) * q; V.append((x, y, depth(x, y) - s * thick)); U.append((.5 + x / W, .5 - (y - y0) / H))
    m = (rings + 1) * n
    for r in range(rings):
        for k in range(n):
            f = [r * n + k, (r + 1) * n + k, (r + 1) * n + (k + 1) % n, r * n + (k + 1) % n]; F.append(f); F.append([i + m for i in f[::-1]])
    V, U = np.array(V), np.array(U); a.add("shield_face", V, [f for f in F if f[0] < m], 70, U); a.add("wood", V, [f for f in F if f[0] >= m], 70)
    e = np.array([V[rings * n + k] - (0, 0, thick / 2) for k in range(n)]); return e


def straps(a, z):
    for y in (-.03, .0): pass
    a.bar("leather", [(.012, -.06), (.012, .06)], at=(0, 0, z + .0), flat=.5) if 0 else None
    a.tube("wrap", [(.012, -.07), (.013, 0), (.012, .07)], at=(0, 0, 0)); a.boxish = 0


ROUND = lambda R: (lambda t: (np.cos(t) * R, np.sin(t) * R))


def boss(a, z, r=.075, h=.06, spike=0.):
    P = [(r * 1.35, 0), (r * 1.35, .003), (r, .006), (r * .92, h * .5), (r * .6, h * .85), (r * .25, h), (.002, h * 1.02)]
    if spike: P = P[:-2] + [(r * .30, h * .95), (r * .22, h * 1.1), (.001, h + spike)]
    n = 24; t = np.linspace(0, 2 * np.pi, n, endpoint=False); a.loft("steel", [np.stack([np.cos(t) * q, np.sin(t) * q, np.full(n, z + y)], 1) for q, y in P], cap=False, smooth=40)
    for k in range(8):
        c = np.array([np.cos(k * np.pi / 4), np.sin(k * np.pi / 4)]) * r * 1.2; a.loft("steel", [np.stack([np.cos(t[::4]) * q + c[0], np.sin(t[::4]) * q + c[1], np.full(6, z + y)], 1) for q, y in ((.007, .002), (.006, .007), (.001, .009))], cap=False)


def shields():
    z0 = .075
    a = Arm(); d = lambda x, y: z0 - .10 * (x * x + y * y); e = board(a, ROUND(.42), d, .86, .86); rim(a, "leather", e, .010); boss(a, z0); a.bar("wood", [(.012, -.36), (.016, 0), (.012, .36)], at=(0, 0, .032), flat=.6) ; a.tube("wrap", [(.013, -.06), (.013, .06)]); a.save("shield_round")
    a = Arm(); d = lambda x, y: z0 - .55 * (x * x + y * y); e = board(a, ROUND(.30), d, .62, .62); rim(a, "steel", e, .009); boss(a, z0, .07, .055, .12)
    for k in range(8): boss_at = np.array([np.cos(k * np.pi / 4 + .39), np.sin(k * np.pi / 4 + .39)]) * .20; t = np.linspace(0, 2 * np.pi, 8, endpoint=False); a.loft("steel", [np.stack([np.cos(t) * q + boss_at[0], np.sin(t) * q + boss_at[1], np.full(8, d(*boss_at) + y)], 1) for q, y in ((.014, 0), (.011, .008), (.001, .045))], cap=False)
    a.tube("wrap", [(.013, -.06), (.013, .06)]); a.save("shield_spiked")
    def heat(t):      # tall pavise-like heater
        c, s = np.cos(t), np.sin(t); q = 1 / max(abs(c), abs(s) * .98); x, y = c * q, s * q
        if y < -.1: x *= np.sqrt(max(0, 1 - ((-y - .1) / .93) ** 2.4))
        return x * .33, y * .60
    a = Arm(); d = lambda x, y: z0 + .02 - 1.3 * x * x; e = board(a, heat, d, .70, 1.24); rim(a, "steel", e, .010); a.tube("wrap", [(.013, -.06), (.013, .06)])
    for y in (.30, -.05): a.bar("steel", [(.006, -.26), (.006, .26)], at=(0, y, .03), flat=.4) if 0 else None
    a.save("shield_tower")


def shield_paint():
    n = 512
    for t, (f1, f2, ch) in enumerate((((26, 48, 104), (196, 168, 96), (206, 172, 84)), ((122, 22, 20), (214, 204, 178), (226, 214, 184)))):
        for nm in ("round", "spiked", "tower"):
            im = Image.new("RGB", (n, n), f1); d = ImageDraw.Draw(im)
            if nm == "round":
                for q in range(4):
                    if q % 2: d.pieslice((0, 0, n, n), q * 90 + 45, q * 90 + 135, fill=f2)
            elif nm == "spiked": d.ellipse((96, 96, 416, 416), outline=ch, width=26)
            elif t == 0:
                d.rectangle((226, 0, 286, n), fill=ch); d.rectangle((0, 150, n, 190), fill=ch)
            else:
                for k in range(3): y = 60 + k * 130; d.polygon([(256, y), (n, y + 130), (n, y + 185), (256, y + 58), (0, y + 185), (0, y + 130)], fill=ch)
            a = np.asarray(im.filter(ImageFilter.GaussianBlur(1))) / 255.; g = noise(n, (5, 13, 40, 120), 40 + t); X = np.arange(n) / n; pl = 7 if nm == "round" else 5; seam = np.clip(1 - abs((X * pl) % 1 - .5) * 2 * 14 + 13, 0, 1); seam = np.where(abs((X * pl + .5) % 1 - .5) < .012, .35, 1.)
            grain = noise(n, (3, 5), 9)[:, :1] * 0 + np.random.default_rng(5).random((1, n)) * .10 + .93; wood = np.array([.33, .22, .13]); wear = np.clip((g - .60) * 7, 0, 1)[:, :, None]
            a = a * (.72 + .5 * (g - .4))[:, :, None] * grain[:, :, None]; a = (a * (1 - wear) + wood * (.7 + .6 * g[:, :, None]) * wear) * seam[None, :, None]
            r = np.random.default_rng(8 + t); m = Image.new("L", (n, n), 0); q = ImageDraw.Draw(m)
            for _ in range(46): x, y, an, L = r.integers(0, n), r.integers(0, n), r.uniform(0, 3.14), r.exponential(38) + 8; q.line([(x, y), (x + np.cos(an) * L, y + np.sin(an) * L)], fill=int(r.integers(90, 230)), width=int(r.integers(1, 4)))
            s = np.asarray(m)[:, :, None] / 255.; a = a * (1 - s) + np.array([.42, .30, .19]) * s; img(a, f"../arms/shield_{nm}_{['blue', 'red'][t]}.jpg", quality=88)
    g = noise(n, (2, 5), 3); st = np.random.default_rng(1).random((1, n)); st = np.asarray(Image.fromarray((st * 255).astype(np.uint8)).resize((n, n), 0).filter(ImageFilter.GaussianBlur(1))) / 255.; w = .55 + .35 * st + .3 * (g - .5)
    img(np.stack([w * .52, w * .36, w * .22], 2), "../arms/wood.png"); img(nrm(st * .7 + g, 1.8), "../arms/wood_n.png")
    # leather cord wrap
    Y, X = np.mgrid[0:256, 0:256] / 256.; h = abs(np.sin(np.pi * (Y * 8 + X * 2))) ** .5; k = .35 + .6 * h; img(np.stack([k * .20, k * .125, k * .085], 2), "../arms/wrap.png"); img(nrm(h, 3), "../arms/wrap_n.png")


def poly(name, out, tex, turn, tris_, scale=1., y=0., size=1024, tint=None):
    """Bring in a Poly Haven model, reduced, with one 1k material set."""
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"{TEX}{name}/{name}.gltf"); g = Glb(); prims = []; mats = {}
    obs = [o for o in bpy.data.objects if o.type == "MESH"]; tot = 0
    for o in obs: o.data.calc_loop_triangles(); tot += len(o.data.loop_triangles)
    for o in obs:
        if tot > tris_: m = o.modifiers.new("d", "DECIMATE"); m.ratio = tris_ / tot
        me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles(); M = np.array(o.matrix_world); uvl = me.uv_layers.active.data; ln = [tuple(x.vector) for x in me.corner_normals]
        for t in me.loop_triangles:
            mn = o.material_slots[t.material_index].material.name; q = mats.setdefault(mn, dict(v=[], n=[], uv=[]))
            for l, vi in zip(t.loops, t.vertices): q["v"].append(M[:3, :3] @ np.array(me.vertices[vi].co) + M[:3, 3]); q["n"].append(M[:3, :3] @ np.array(ln[l])); q["uv"].append((uvl[l].uv[0], 1 - uvl[l].uv[1]))
    for k, (mn, q) in enumerate(mats.items()):
        v = np.array(q["v"]) @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]).T; n = np.array(q["n"]) @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]).T; R = mh.rodrigues((0, 1, 0), np.radians(turn)); v = v @ R.T * scale + (0, y, 0); n = n @ R.T; n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        key = np.round(np.hstack([v, n, np.array(q["uv"])]), 4); u, i, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        prims.append(dict(mat=f"ph_{out}" + (str(k) if k else ""), v=v[i], n=n[i], uv=np.array(q["uv"])[i], col=np.ones((len(i), 4)), tri=inv.reshape(-1, 3)))
        base = [f for f in os.listdir(f"{TEX}{name}/textures")]; print("  ", mn, base)
    for f in os.listdir(f"{TEX}{name}/textures"):
        for a in ("diff", "nor_gl", "arm"):
            if f"_{a}_" in f: im = Image.open(f"{TEX}{name}/textures/{f}").convert("RGB").resize((size, size), 1); im.save(f"{OUT}/{f.split('_' + a)[0]}_{a}.jpg".replace(name, out), quality=90)
    g.mesh(out, prims); g.save(f"{OUT}/{out}.glb"); v = np.vstack([p["v"] for p in prims]); print(out, sum(len(p["tri"]) for p in prims), "tris", v.min(0).round(2), v.max(0).round(2), [p["mat"] for p in prims])


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in (sword, falchion, greatsword, axe, lance, bow, arrows, potion, shields, shield_paint): f()
    poly("antique_estoc", "estoc", 0, 0, 4500, .86, 0); poly("antique_katana_01", "katana", 0, 0, 3500, 1.12, .10); poly("ornate_medieval_mace", "mace", 0, 0, 5000, 1.15, 0); poly("ornate_war_hammer", "warhammer", 0, 0, 3500, 1.15, .0); poly("kite_shield", "kite", 0, 0, 4500, .92, .05)
