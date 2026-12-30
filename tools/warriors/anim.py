"""Builds assets/warriors/moves.glb: library clips retargeted to the warriors, plus fighting moves posed with IK.
Model space: +Y up, +Z forward, +X is the fighter's LEFT. Angles in degrees; positive yaw turns left."""
import json, os, sys
import numpy as np
import mh
from glb import Glb, quat, unquat

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + "/../../assets/warriors/moves.glb"
K = json.load(open(HERE + "/skeleton.json")); BONES = K["bones"]; PAR = K["parent"]
HEAD = {b: np.array(v) for b, v in K["head"].items()}; TAIL = {b: np.array(v) for b, v in K["tail"].items()}; ROT = {b: np.array(r) for b, r in K["rot"].items()}
FPS = 30
unit = lambda v: np.asarray(v, float) / max(np.linalg.norm(v), 1e-9)
rot = lambda ax, deg: mh.rodrigues(ax, np.radians(deg)) if abs(deg) > 1e-6 else np.eye(3)
X, Y, Z = np.eye(3)


def align(a, b):
    a, b = unit(a), unit(b); ax = np.cross(a, b); s = np.linalg.norm(ax)
    if s < 1e-7: return np.eye(3)
    return mh.rodrigues(ax, np.arctan2(s, a @ b))


# --- library clips -----------------------------------------------------------

class Source:
    """A glTF with a humanoid skeleton and clips."""
    CT = {5126: "<f4", 5123: "<u2", 5125: "<u4"}; W = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}

    def __init__(self, path, names):
        self.j = json.load(open(path)); self.bin = [open(os.path.join(os.path.dirname(path), b["uri"]), "rb").read() for b in self.j["buffers"]]
        self.n = self.j["nodes"]; self.par = {c: i for i, n in enumerate(self.n) for c in n.get("children", [])}
        by = {n["name"]: i for i, n in enumerate(self.n)}; self.map = {t: by[s] for t, s in names.items()}
        self.clips = {a["name"].split("|")[-1]: a for a in self.j["animations"]}
        self.rest = self.world({}, 0)

    def acc(self, i):
        a = self.j["accessors"][i]; v = self.j["bufferViews"][a["bufferView"]]; w = self.W[a["type"]]
        return np.frombuffer(self.bin[v["buffer"]], self.CT[a["componentType"]], a["count"] * w, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], w)

    def world(self, tr, t):
        G = {}
        def g(i):
            if i in G: return G[i]
            n = self.n[i]; T = np.array(n.get("translation", [0, 0, 0]), float); R = np.array(n.get("rotation", [0, 0, 0, 1]), float)
            for (k, p), (ti, v) in tr.items():
                pass
            if (i, "translation") in tr: ti, v = tr[(i, "translation")]; T = np.array([np.interp(t, ti, v[:, k]) for k in range(3)])
            if (i, "rotation") in tr:
                ti, v = tr[(i, "rotation")]; k = np.clip(np.searchsorted(ti, t) - 1, 0, len(ti) - 1); k2 = min(k + 1, len(ti) - 1); f = 0 if k2 == k else np.clip((t - ti[k]) / (ti[k2] - ti[k]), 0, 1)
                a, b = v[k], v[k2]; b = -b if a @ b < 0 else b; R = a * (1 - f) + b * f
            s = np.array(n.get("scale", [1, 1, 1]), float)
            P = g(self.par[i]) if i in self.par else (np.zeros(3), np.eye(3), np.ones(3))
            G[i] = (P[0] + P[1] @ (P[2] * T), P[1] @ unquat(R), P[2] * s); return G[i]
        return {b: g(i) for b, i in self.map.items()}

    def clip(self, name, t0=0, t1=None, speed=1.):
        a = self.clips[name]; tr = {}
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]; tr[(c["target"]["node"], c["target"]["path"])] = (self.acc(s["input"])[:, 0], self.acc(s["output"]))
        end = max(x[0][-1] for x in tr.values()); t1 = end if t1 is None else t1; n = max(2, int(round((t1 - t0) / speed * FPS)) + 1); fr = []
        leg = (HEAD["pelvis"][1] - HEAD["foot_l"][1]) / (self.rest["pelvis"][0][1] - self.rest["foot_l"][0][1])
        kids = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "head", "clavicle_l": "upperarm_l", "clavicle_r": "upperarm_r", **{f"{a}_{s}": f"{b}_{s}" for s in "lr" for a, b in (("upperarm", "lowerarm"), ("lowerarm", "hand"), ("thigh", "calf"), ("calf", "foot"), ("foot", "ball"))}}
        A = {}
        for b in BONES:
            if b in kids and not b.startswith(("foot", "pelvis", "spine", "neck")): A[b] = align(HEAD[kids[b]] - HEAD[b], self.rest[kids[b]][0] - self.rest[b][0])
            else: A[b] = np.eye(3)
        for s in "lr": A["hand_" + s] = A["lowerarm_" + s]
        for i in range(n):
            w = self.world(tr, t0 + (t1 - t0) * i / (n - 1)); G = {}
            for b in BONES:
                if b in self.map and b != "Root": G[b] = w[b][1] @ self.rest[b][1].T @ A[b]
            d = (w["pelvis"][0] - self.rest["pelvis"][0]) * leg
            fr.append((G, HEAD["pelvis"] + d))
        return np.arange(n) / FPS, fr


# --- posing -------------------------------------------------------------------

def two_bone(root, goal, pole, a, b, c, rr):
    """Bones a (at root) and b reach c to goal, bending towards pole. rr: parent rotation is folded in by caller."""
    la = np.linalg.norm(HEAD[b] - HEAD[a]); lb = np.linalg.norm(HEAD[c] - HEAD[b]); d = goal - root; L = np.linalg.norm(d); m = la + lb
    if L > m * .995: goal = root + d / L * m * .995; d = goal - root; L = m * .995
    L = max(L, abs(la - lb) + .02); u = unit(d); p = pole - u * (pole @ u); p = unit(p); ca = np.clip((la * la + L * L - lb * lb) / (2 * la * L), -1, 1)
    mid = root + u * la * ca + p * la * np.sqrt(1 - ca * ca)
    def fr(d, n): d = unit(d); n = unit(n - d * (n @ d)); return np.stack([d, n, np.cross(d, n)], 1)
    ra, rb = HEAD[b] - HEAD[a], HEAD[c] - HEAD[b]; n0 = np.cross(ra, rb); n1 = np.cross(mid - root, goal - mid)
    return fr(mid - root, n1) @ fr(ra, n0).T, fr(goal - mid, n1) @ fr(rb, n0).T, mid, goal


DEF = dict(pel=(0, 0, 0), py=0, pp=0, pr=0, sy=0, sp=0, sr=0, hy=0, hp=0, rl=None, rr=None, bend=62,   # rl/rr: that hand follows the chest, measured from this twist
           rh=(-.30, 1.12, .36), rb=(.05, .75, .66), re=(0, -.5, .8),      # right hand: place, blade direction, edge (knuckle) direction
           lh=(.24, 1.18, .34), lg=(0, 1, 0), lk=(-1, 0, .25), hilt=None,   # left hand: place, grip axis, knuckles; hilt = distance below the right hand
           rp=(-.7, -1, -.5), lp=(.8, -1, -.35),                             # elbow poles
           lf=(.15, 0, .20, 12, 0), rf=(-.16, 0, -.16, -32, 0), lkp=(.25, 0, 1), rkp=(-.35, 0, 1))  # feet: x, lift, z, yaw, pitch; knee poles

WRIST = []; BEND = 62


def pose(p):
    G = {}; pel = HEAD["pelvis"] + np.array(p["pel"]); G["pelvis"] = rot(Y, p["py"]) @ rot(X, p["pp"]) @ rot(Z, p["pr"]); pos = {"pelvis": pel}
    def at(b): pos[b] = pos[PAR[b]] + G[PAR[b]] @ (HEAD[b] - HEAD[PAR[b]]); return pos[b]
    for i, b in enumerate(("spine_01", "spine_02", "spine_03")): G[b] = G[PAR[b]] @ rot(Y, p["sy"] / 3) @ rot(X, p["sp"] / 3) @ rot(Z, p["sr"] / 3); at(b)
    look = rot(Y, p["hy"]) @ rot(X, p["hp"]); r = G["spine_03"]
    from scipy.spatial.transform import Rotation as Q, Slerp
    s = Slerp([0, 1], Q.from_matrix(np.stack([r, look]))); G["neck_01"] = s(.45).as_matrix(); at("neck_01"); G["head"] = s(.92).as_matrix(); at("head")
    grip = None
    for sd in "rl":
        cl, ua, la, ha, sl = [f"{n}_{sd}" for n in ("clavicle", "upperarm", "lowerarm", "hand", "handslot")]
        at(cl)
        if sd == "r": c, y, k = np.array(p["rh"], float), unit(p["rb"]), np.array(p["re"], float)
        elif p["hilt"] is not None: c, y, k = grip[0] - grip[1] * p["hilt"], grip[1], grip[2]
        else: c, y, k = np.array(p["lh"], float), unit(p["lg"]), np.array(p["lk"], float)
        r0 = p["r" + sd]
        if r0 is not None: Q_ = rot(Y, (p["sy"] + p["py"] - r0) * .8); c, y, k = Q_ @ c, Q_ @ y, Q_ @ k
        k = unit(k - y * (k @ y)); x = k if sd == "r" else -k; S = np.stack([x, y, np.cross(x, y)], 1); H = S @ ROT[sl].T; grip = (c, y, k) if sd == "r" else grip
        off = HEAD[sl] - HEAD[ha]; goal = c - H @ off
        d0 = G["spine_03"] @ (HEAD[ua] - HEAD[cl]); w = goal - pos[cl]; e = unit(d0) * .75 + unit(w) * .25 + Y * .12 * max(0, unit(w)[1]); G[cl] = align(d0, e) @ G["spine_03"]
        at(ua); pole = G["spine_03"] @ unit(p["rp"] if sd == "r" else p["lp"]); hilt = sd == "l" and p["hilt"] is not None; hd = unit(TAIL[ha] - HEAD[ha]); fd = unit(TAIL[la] - HEAD[la])
        for it in range(5 if hilt else 3):       # settle hand, wrist and arm together
            A, B, mid, g2 = two_bone(pos[ua], goal, pole, ua, la, ha, None); f = B @ fd
            if hilt:                             # the second hand turns freely round the hilt: line the knuckles up with the forearm
                k = unit(k * .4 + unit(f - y * (f @ y)) * .6); k = unit(k - y * (k @ y)); H = np.stack([-k, y, np.cross(-k, y)], 1) @ ROT[sl].T
            h = H @ hd; an = np.degrees(np.arccos(np.clip(f @ h, -1, 1)))
            lim = BEND if sd == "l" else p["bend"]
            if an > lim: H = rot(unit(np.cross(h, f)), an - lim) @ H
            goal = c - H @ off
        A, B, mid, goal = two_bone(pos[ua], goal, pole, ua, la, ha, None); G[ua] = A; at(la)
        # share the wrist's twist with the forearm
        f = unit(goal - mid); rel = H @ B.T; q = quat(rel); tw = 2 * np.arctan2(np.dot(q[:3], f), q[3]); tw = np.degrees((tw + np.pi) % (2 * np.pi) - np.pi)
        B = rot(f, tw * .6) @ B; G[la] = B; G[ha] = H; at(ha); WRIST.append(np.degrees(np.arccos(np.clip((B @ fd) @ (H @ hd), -1, 1))))
        if sd == "r": S = H @ ROT[sl]; grip = (pos[ha] + H @ off, S[:, 1], S[:, 0])
        G[sl] = H
    for sd in "lr":
        th, ca, fo, ba = [f"{n}_{sd}" for n in ("thigh", "calf", "foot", "ball")]; f = p[sd + "f"]; F = rot(Y, f[3]) @ rot(X, f[4]); at(th)
        goal = np.array([f[0], HEAD[fo][1] + f[1], f[2]]); 
        A, B, mid, goal = two_bone(pos[th], goal, np.array(p[sd + "kp"], float), th, ca, fo, None); G[th] = A; at(ca); G[ca] = B; at(fo); G[fo] = F; at(ba); G[ba] = F @ rot(X, -min(0, 0) + max(0, f[4]) * -.6)
    return G, pel


def clip(keys, base=None, loop=False, fps=40):
    """keys: [(time, {changes})]; every key builds on the one before."""
    cur = {**DEF, **(base or {})}; T, P = [], []
    for t, ch in keys: cur = {**cur, **ch}; T.append(t); P.append(cur)
    if loop: P[-1] = P[0]
    names = list(DEF); vec = lambda p, n: None if p[n] is None else np.atleast_1d(np.array(p[n], float))
    from scipy.interpolate import PchipInterpolator
    n = int(round(T[-1] * fps)) + 1; ts = np.linspace(0, T[-1], n); val = {}
    for k in names:
        if P[0][k] is None: val[k] = [None] * n; continue
        a = np.stack([vec(p, k) for p in P]); val[k] = PchipInterpolator(T, a)(ts) if len(T) > 1 else np.repeat(a, n, 0)
    fr = []
    for i in range(n):
        p = {k: (None if val[k][i] is None else (float(val[k][i][0]) if np.ndim(DEF[k]) == 0 and DEF[k] is not None or k in ("hilt", "rl", "rr") else val[k][i])) for k in names}; fr.append(pose(p))
    if len(fr) > 8:
        from scipy.ndimage import gaussian_filter1d
        for b in fr[0][0]:
            q = quat(np.stack([f[0][b] for f in fr]))
            for i in range(1, n):
                if q[i] @ q[i - 1] < 0: q[i] = -q[i]
            q = gaussian_filter1d(q, 1.0, axis=0, mode="wrap" if loop else "nearest"); R = unquat(q / np.linalg.norm(q, axis=1, keepdims=True))
            for i in range(n): fr[i][0][b] = R[i]
    return ts, fr


# --- fighting moves: the blow lands at 0.40 s ------------------------------------

SH = dict(lh=(.20, 1.22, .36), lg=(0, 1, .05), lk=(-1, 0, .30))                 # shield side leading
ONE = dict(**SH, rl=-14, sy=-14, sp=4, rh=(-.34, 1.18, .28), rb=(.10, .80, .58), re=(.0, -.55, .8))
TWO = dict(hilt=.17, sy=-18, sp=5, rh=(-.16, 1.08, .34), rb=(.12, .80, .55), re=(0, -.5, .8), lp=(.8, -1, -.2))
LAN = dict(bend=95, **SH, rl=-22, sy=-22, sp=5, rh=(-.32, 1.10, .16), rb=(.05, .16, 1), re=(0, -1, .1), rp=(-.6, -.6, -1))
FIST = dict(sy=-22, sp=8, rh=(-.13, 1.42, .30), rb=(.35, .8, -.25), re=(.2, .4, .9), lh=(.14, 1.46, .42), lg=(-.35, .8, -.25), lk=(-.2, .4, .9), pel=(0, -.05, .0))
LOW = dict(pel=(0, -.05, 0))
STEP = dict(pel=(0, -.10, .16), lf=(.15, 0, .46, 8, 0), rf=(-.18, 0, -.20, -38, 22))


def swing(base, pre, wind, hit, thru, end=.95, legs=True):
    s = STEP if legs else {}
    return [(0, {}), (.16, pre), (.27, wind), (.40, {**s, **hit}), (.52, thru), (end, {**DEF, **base, **LOW})]


def moves():
    C = {}
    def breathe(b, d=.012):
        b = {**DEF, **LOW, **b}; up = lambda v: (v[0], v[1] + d, v[2]); return clip([(0, b), (1.1, dict(rh=up(b["rh"]), lh=up(b["lh"]), sp=b["sp"] - 1.6, pel=(b["pel"][0], b["pel"][1] - .006, b["pel"][2]))), (2.4, b)], loop=True)
    C["Stance1H"] = breathe(ONE); C["Stance2H"] = breathe(TWO); C["StanceFist"] = breathe(FIST); C["StanceLance"] = breathe(LAN)
    C["Low1H"] = breathe(dict(ONE, rl=None, lh=(.36, .90, .16), lg=(.25, 1, .15), lk=(-.35, 0, 1), rh=(-.36, 1.24, .40)))   # shield low, for first person
    # bow in the left hand; the game blends from the stance to the full draw
    BOW = dict(sy=-34, sp=4, lh=(.26, 1.08, .40), lg=(-.45, .9, .1), lk=(-.35, -.35, 1), rh=(-.10, 1.10, .34), rb=(.5, .6, .3), re=(.3, -.2, 1))
    AIM = dict(sy=-72, sp=2, lh=(.03, 1.50, .70), lg=(-.10, 1, 0), lk=(0, 0, 1), lp=(1, -.7, 0), rh=(-.075, 1.535, .05), rb=(.35, 1, 0), re=(.05, 0, 1), rp=(-1, .25, -1.1), lf=(.12, 0, .30, 24, 0), rf=(-.12, 0, -.26, -72, 0))
    C["StanceBow"] = breathe(BOW); C["AimBow"] = breathe(AIM, .003)
    C["LooseBow"] = clip([(0, AIM), (.08, dict(rh=(-.20, 1.52, -.12), lh=(.05, 1.47, .72))), (.22, {}), (.50, {**DEF, **BOW, **LOW})], AIM)
    # sword, one hand
    C["OneRight"] = clip(swing(ONE, dict(rh=(-.44, 1.42, .04), rb=(-.35, .9, -.1), re=(.2, .1, 1), sy=-45),
        dict(rh=(-.50, 1.50, -.16), rb=(-.55, .45, -.75), re=(.6, .3, -.3), sy=-62, sp=2),
        dict(rh=(-.10, 1.28, .66), rb=(-.12, .06, 1), re=(1, -.1, .1), sy=8, sp=10),
        dict(rh=(.34, 1.08, .46), rb=(.92, -.18, .30), re=(.3, -.1, -.95), sy=48, sp=12)), ONE)
    C["OneLeft"] = clip(swing(ONE, dict(rh=(-.02, 1.38, .36), rb=(.5, .8, .1), re=(-.2, .1, 1), sy=20),
        dict(rh=(.20, 1.44, .22), rb=(.72, .45, -.55), re=(-.6, .3, -.5), sy=48, sp=2, rp=(-.6, -1, .4)),
        dict(rh=(-.12, 1.28, .68), rb=(.10, .05, 1), re=(-1, -.05, .1), sy=2, sp=9),
        dict(rh=(-.58, 1.14, .30), rb=(-.92, -.08, .25), re=(-.3, 0, -.95), sy=-50, sp=8, rp=(-.4, -1, -.5))), ONE)
    C["OneOver"] = clip(swing(ONE, dict(rh=(-.32, 1.66, .10), rb=(-.05, .95, -.2), re=(0, .2, 1), sy=-28, sp=-4),
        dict(rh=(-.20, 1.92, -.02), rb=(.05, .15, -1), re=(0, 1, .15), sy=-24, sp=-12, rp=(-.8, .1, .5)),
        dict(rh=(-.06, 1.36, .66), rb=(.0, .22, 1), re=(0, -1, .22), sy=14, sp=20, rp=(-.7, -1, -.3)),
        dict(rh=(.06, .94, .56), rb=(.10, -.62, .78), re=(0, -.8, -.6), sy=26, sp=30)), ONE)
    C["OneStab"] = clip(swing(dict(ONE, bend=95), dict(rh=(-.36, 1.28, .08), rb=(.06, .1, 1), re=(0, -1, .1), sy=-38),
        dict(rh=(-.36, 1.34, -.14), rb=(.08, .02, 1), re=(0, -1, 0), sy=-56, sp=2, rp=(-.5, -.4, -1)),
        dict(rh=(-.02, 1.40, .84), rb=(.0, .02, 1), re=(0, -1, 0), sy=36, sp=12, pel=(0, -.13, .24), lf=(.15, 0, .60, 6, 0)),
        dict(rh=(-.04, 1.36, .78), sy=32)), dict(ONE, bend=95))
    # two hands
    C["TwoRight"] = clip(swing(TWO, dict(rh=(-.34, 1.30, .14), rb=(-.4, .9, 0), re=(.2, .1, 1), sy=-50),
        dict(rh=(-.40, 1.42, -.06), rb=(-.6, .5, -.65), re=(.6, .4, -.3), sy=-72, sp=0),
        dict(rh=(-.02, 1.20, .60), rb=(-.10, .05, 1), re=(1, -.1, .1), sy=10, sp=12),
        dict(rh=(.34, 1.08, .34), rb=(.92, -.05, .05), re=(.1, 0, -1), sy=62, sp=12, lp=(.6, -.6, -1))), TWO)
    C["TwoLeft"] = clip(swing(TWO, dict(rh=(.06, 1.32, .34), rb=(.5, .85, 0), re=(-.2, .1, 1), sy=28, lp=(.8, -.8, -.4)),
        dict(rh=(.26, 1.42, .16), rb=(.72, .5, -.5), re=(-.6, .4, -.4), sy=60, sp=0, rp=(-.5, -1, .3)),
        dict(rh=(-.04, 1.20, .62), rb=(.10, .05, 1), re=(-1, -.1, .1), sy=-4, sp=12),
        dict(rh=(-.44, 1.10, .26), rb=(-.92, .0, .10), re=(-.1, 0, -1), sy=-60, sp=10, rp=(-.6, -.8, -.6))), TWO)
    C["TwoOver"] = clip(swing(TWO, dict(rh=(-.14, 1.62, .20), rb=(-.05, .95, -.2), re=(0, .2, 1), sy=-20, sp=-6),
        dict(rh=(-.05, 1.90, .02), rb=(0, .05, -1), re=(0, 1, .05), sy=-12, sp=-16, rp=(-1, .2, .6), lp=(1, .2, .6)),
        dict(rh=(-.03, 1.28, .62), rb=(0, .18, 1), re=(0, -1, .18), sy=4, sp=24, rp=(-.8, -.8, -.2), lp=(.8, -.8, -.2)),
        dict(rh=(.02, .82, .52), rb=(.04, -.55, .82), re=(0, -.82, -.55), sy=8, sp=38)), TWO)
    C["TwoStab"] = clip(swing(dict(TWO, bend=95), dict(rh=(-.28, 1.24, .12), rb=(.08, .15, 1), re=(0, -1, .1), sy=-46),
        dict(rh=(-.32, 1.30, -.04), rb=(.10, .05, 1), re=(0, -1, 0), sy=-64),
        dict(rh=(-.04, 1.22, .66), rb=(0, -.03, 1), re=(0, -1, 0), rp=(-1, .15, -.5), sy=26, sp=14, pel=(0, -.13, .24), lf=(.15, 0, .60, 6, 0)),
        dict(rh=(-.05, 1.20, .60), sy=20)), dict(TWO, bend=95))
    # lance
    C["LanceStab"] = clip(swing(LAN, dict(rh=(-.36, 1.14, .02), rb=(.05, .10, 1), sy=-40), dict(rh=(-.38, 1.18, -.20), rb=(.06, .06, 1), sy=-60, sp=0),
        dict(rh=(-.14, 1.26, .70), rb=(.0, -.02, 1), re=(0, -1, 0), rp=(-1, .2, -.5), sy=34, sp=14, pel=(0, -.13, .24), lf=(.15, 0, .60, 6, 0)), dict(rh=(-.16, 1.24, .62), sy=28)), LAN)
    C["Couch"] = clip([(0, dict(rh=(-.27, 1.20, .20), rb=(.12, .02, 1), re=(0, -1, 0), sy=-10, sp=12, rp=(-1, -.1, -.8))), (.5, {})], LAN)
    # guards
    C["BlockShield"] = clip([(0, dict(rl=None, lh=(.10, 1.34, .44), lg=(0, 1, .10), lk=(-1, 0, .10), sy=-8, sp=10, rh=(-.36, 1.16, .14), rb=(-.1, .9, .4))), (.5, {})], ONE)
    C["Block1H"] = clip([(0, dict(rh=(-.26, 1.30, .48), rb=(.82, .58, .10), re=(0, .1, 1), sy=0, sp=6)), (.5, {})], ONE)
    C["Block2H"] = clip([(0, dict(rh=(-.24, 1.26, .46), rb=(.72, .70, .10), re=(0, .1, 1), sy=0, sp=6)), (.5, {})], TWO)
    C["BlockFist"] = clip([(0, dict(rh=(-.08, 1.55, .26), rb=(.12, 1, .05), re=(0, 0, 1), lh=(.08, 1.56, .28), lg=(-.12, 1, .05), lk=(0, 0, 1), sy=-6, sp=18)), (.5, {})], FIST)
    C["Bash"] = clip(swing(dict(ONE, rl=None), dict(lh=(.22, 1.28, .20), sy=22), dict(lh=(.24, 1.30, .10), sy=36), dict(lh=(.04, 1.36, .70), lg=(0, 1, .1), lk=(-1, 0, .1), sy=-26, sp=16, rh=(-.36, 1.10, .0)), dict(lh=(.06, 1.34, .62), sy=-22), .85), dict(ONE, rl=None))
    # fists
    st = dict(pel=(0, -.09, .14), lf=(.15, 0, .42, 8, 0), rf=(-.18, 0, -.18, -40, 24)); P = lambda pre, hit, thru: [(0, {}), (.27, pre), (.40, {**st, **hit}), (.50, thru), (.85, {**DEF, **FIST})]
    C["Jab"] = clip(P(dict(lh=(.16, 1.44, .22), sy=6), dict(lh=(.02, 1.50, .82), lg=(-1, .1, 0), lk=(0, 0, 1), lp=(1, -.4, 0), sy=-44, sp=10), dict(lh=(.03, 1.49, .74))), FIST)
    C["Cross"] = clip(P(dict(rh=(-.18, 1.40, .10), sy=-48), dict(rh=(-.02, 1.50, .86), rb=(1, .1, 0), re=(0, 0, 1), rp=(-1, -.4, 0), sy=46, sp=14), dict(rh=(-.03, 1.48, .76), sy=40)), FIST)
    C["HookL"] = clip(P(dict(lh=(.42, 1.40, .14), sy=34, lg=(-.2, .9, 0), lk=(-.2, 0, 1), lp=(1, -.1, -.6)), dict(lh=(-.04, 1.52, .56), lg=(0, 1, 0), lk=(-1, 0, .1), lp=(1, .1, 0), sy=-40, sp=8), dict(lh=(-.26, 1.48, .36), sy=-60)), FIST)
    C["HookR"] = clip(P(dict(rh=(-.46, 1.38, .02), sy=-58, rb=(.2, .9, 0), re=(.2, 0, 1), rp=(-1, -.1, -.6)), dict(rh=(.04, 1.52, .58), rb=(0, 1, 0), re=(1, 0, .1), rp=(-1, .1, 0), sy=38, sp=8), dict(rh=(.28, 1.46, .36), sy=60)), FIST)
    C["Upper"] = clip(P(dict(rh=(-.22, .96, .20), rb=(1, .2, -.2), re=(0, -.2, 1), sy=-46, sp=20, pel=(0, -.17, .05)), dict(rh=(-.02, 1.58, .56), rb=(1, 0, 0), re=(0, 1, .2), rp=(-.4, -1, .2), sy=36, sp=-4, pel=(0, -.03, .14)), dict(rh=(0, 1.74, .42), sy=44)), FIST)
    # feet and legs
    up = dict(rh=(-.26, 1.30, .22), lh=(.28, 1.32, .24)); g = lambda *k: [(0, {})] + list(k)
    F = dict(FIST, rr=-22, rl=-22, rf=(-.16, 0, -.18, -32, 0))
    C["KickFront"] = clip(g((.24, dict(rf=(-.10, .62, .24, 0, 10), rkp=(-.1, .3, 1), pel=(.06, -.03, .02), sp=-4, pp=-8)), (.40, dict(rf=(-.04, .96, .88, 0, -42), pel=(.05, .0, .10), pp=-24, sp=-6, sy=-10, **up)), (.50, dict(rf=(-.05, .90, .80, 0, -30))), (.66, dict(rf=(-.12, .45, .24, -8, 10), pp=-6)), (.90, {**DEF, **F})), F)
    C["KickLow"] = clip(g((.26, dict(rf=(-.40, .18, -.22, -40, 30), py=-22, sy=-20, pel=(.06, -.09, .02))), (.40, dict(rf=(.02, .34, .78, 62, 20), rkp=(-1, .1, .4), py=52, sy=14, pr=8, pel=(.09, -.08, .10))), (.50, dict(rf=(.32, .34, .62, 80, 20), py=70)), (.68, dict(rf=(-.02, .18, .30, 20, 10), py=22)), (.92, {**DEF, **F})), F)
    C["KickRound"] = clip(g((.25, dict(rf=(-.52, .66, .02, -20, 30), rkp=(-1, .4, .5), py=-6, sy=-20, pr=-12, pel=(.07, .0, .02), lf=(.13, 0, .16, 40, 0))), (.40, dict(rf=(-.02, 1.28, .80, 70, 45), rkp=(-1, .5, .2), py=66, pr=-32, sy=-24, sr=-6, pel=(.10, .02, .08), lf=(.12, 0, .14, 95, 0), lkp=(.9, 0, .5))), (.50, dict(rf=(.40, 1.18, .60, 95, 45), py=96)), (.70, dict(rf=(.06, .45, .30, 50, 20), py=50, pr=-8, lf=(.14, 0, .18, 40, 0))), (.98, {**DEF, **F})), F)
    C["Knee"] = clip(g((.24, dict(rf=(-.16, .10, -.30, -20, 35), sy=-18, rh=(-.14, 1.52, .56), lh=(.14, 1.54, .58), pel=(.02, -.08, .06))), (.40, dict(rf=(-.05, .60, .36, 0, 40), rkp=(0, .9, 1), pel=(.03, .05, .26), pp=-20, sp=26, rh=(-.12, 1.22, .50), lh=(.12, 1.24, .52))), (.50, dict(rf=(-.05, .58, .34, 0, 40))), (.85, {**DEF, **F})), F)
    C["Sweep"] = clip(g((.24, dict(pel=(.04, -.46, .0), rf=(-.44, .02, -.10, -50, 0), py=-50, sp=22, sy=-20, lkp=(.5, 0, 1), rh=(-.20, .98, .34), lh=(.22, .98, .40))), (.40, dict(rf=(.02, .04, .90, 60, 0), rkp=(0, 1, .2), py=40, pel=(.05, -.52, -.02), sp=26, sy=10, lf=(.13, 0, .10, 50, 25))), (.52, dict(rf=(.74, .04, .42, 120, 0), py=110)), (.74, dict(rf=(.20, .04, -.10, 60, 0), py=60, pel=(.02, -.34, 0))), (1.05, {**DEF, **F})), F)
    C["KickFly"] = clip(g((.22, dict(pel=(0, .16, .05), lf=(.14, .52, .30, 0, 20), rf=(-.12, .30, -.20, 0, 40), lkp=(.1, .4, 1), sp=4)), (.40, dict(pel=(0, .28, .16), rf=(-.03, 1.20, .98, 0, -30), rkp=(0, .4, 1), lf=(.12, .56, -.02, 0, 50), pp=-22, sp=8, sy=-20, rh=(-.42, 1.62, .02), lh=(.34, 1.50, .30))), (.52, dict(rf=(-.03, 1.14, .92, 0, -20))), (.70, dict(pel=(0, .04, .08), rf=(-.10, .30, .40, 0, 0), lf=(.14, .10, .0, 0, 10), pp=-6)), (1.0, {**DEF, **F})), F)
    C["Stomp"] = clip(g((.26, dict(rf=(-.08, .60, .34, 0, 10), rkp=(-.2, .5, 1), pel=(.06, 0, .02), sp=6)), (.40, dict(rf=(-.04, .02, .50, 0, 0), pel=(.02, -.12, .16), sp=26)), (.55, {}), (.90, {**DEF, **F})), F)
    # riding
    seat = dict(pel=(0, 0, 0), lf=(.36, .40, .16, 14, -8), rf=(-.36, .40, .16, -14, -8), lkp=(1, 0, 1.1), rkp=(-1, 0, 1.1), lh=(.07, 1.16, .34), lg=(-.6, .8, 0), lk=(-.2, 0, 1), rh=(-.28, 1.08, .26), rb=(-.1, .85, .4), sp=4, sy=0)
    C["Ride"] = clip([(0, seat), (.6, dict(sp=7)), (1.2, seat)], loop=True)
    return C


NAMES2 = {b: b for b in BONES if not b.startswith("handslot") and b not in ("Root", "head")}


def main():
    u1 = Source(mh.SRC + "/ual1/glTF/AnimationLibrary_Godot_Standard.gltf", {"pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002", "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "head": "DEF-head",
        **{f"{a}_{s}": f"DEF-{b}.{s.upper()}" for s in "lr" for a, b in (("clavicle", "shoulder"), ("upperarm", "upper_arm"), ("lowerarm", "forearm"), ("hand", "hand"), ("thigh", "thigh"), ("calf", "shin"), ("foot", "foot"), ("ball", "toe"))}})
    u2 = Source(mh.SRC + "/ual2/ual2.gltf", {**NAMES2, "head": "Head"})
    C = {}
    for n, s, c in (("Idle", u1, "Idle_Loop"), ("Walk", u1, "Walk_Loop"), ("Jog", u1, "Jog_Fwd_Loop"), ("Sprint", u1, "Sprint_Loop"), ("Air", u1, "Jump_Loop"), ("Land", u1, "Jump_Land"), ("Roll", u1, "Roll"), ("Death", u1, "Death01"), ("HitChest", u1, "Hit_Chest"), ("HitHead", u1, "Hit_Head"),
                    ("Knockdown", u2, "Hit_Knockback"), ("GetUp", u2, "LayToIdle"), ("Dash", u2, "Shield_Dash")): C[n] = s.clip(c)
    ts, fr = C["Walk"]; C["WalkBack"] = (ts, fr[::-1])
    ts, fr = C["Death"]; C["Dead"] = (np.array([0, .5]), [fr[-1], fr[-1]])
    C.update(moves())
    g = Glb(); g.skeleton(BONES, PAR, HEAD, ROT); info = {}
    for n, (ts, fr) in C.items():
        rots, last = {}, {}
        for b in BONES:
            if b == "Root" or b.startswith("handslot"): continue
            q = quat(np.stack([(f[0][PAR[b]].T if PAR[b] != "Root" else np.eye(3)) @ f[0][b] for f in fr]))
            for i in range(1, len(q)):
                if q[i] @ q[i - 1] < 0: q[i] = -q[i]
            rots[b] = q
        g.anim(n, ts, rots, {"pelvis": np.stack([f[1] for f in fr])}); info[n] = round(float(ts[-1]), 3)
    g.save(OUT); print(info); print("worst wrist", max(WRIST))


if __name__ == "__main__": main()
