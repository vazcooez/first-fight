"""MakeHuman base mesh in numpy: load, shape, rig, fit clothes. Y up, facing +Z, metres."""
import gzip, json, os
import numpy as np

SRC = os.environ.get("WARRIOR_SRC", os.path.join(os.path.dirname(os.path.abspath(__file__)), "src"))
DATA = SRC + "/mpfb2/src/mpfb/data"
FINGERS = ["thumb", "index", "middle", "ring", "pinky"]


def load_obj(path):
    v, vt, faces, fuv, fgrp, groups, g = [], [], [], [], [], [], -1
    for l in open(path, encoding="utf8", errors="replace"):
        p = l.split()
        if not p: continue
        if p[0] == "v": v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt": vt.append([float(x) for x in p[1:3]])
        elif p[0] in ("g", "o"): groups.append(p[1] if len(p) > 1 else ""); g += 1
        elif p[0] == "f":
            c = [q.split("/") for q in p[1:]]
            faces.append([int(q[0]) - 1 for q in c])
            fuv.append([int(q[1]) - 1 if len(q) > 1 and q[1] else 0 for q in c])
            fgrp.append(g)
    return dict(v=np.array(v), vt=np.array(vt) if vt else np.zeros((1, 2)), f=faces, ft=fuv, fg=fgrp, groups=groups)


def target(name):
    idx, d = [], []
    for l in gzip.open(f"{DATA}/targets/{name}.target.gz", "rt"):
        p = l.split()
        if len(p) == 4 and p[0][0] != "#":
            idx.append(int(p[0])); d.append([float(x) for x in p[1:]])
    return np.array(idx, int), np.array(d, float).reshape(-1, 3)


def rodrigues(axis, a):
    axis = np.asarray(axis, float); axis = axis / np.linalg.norm(axis)
    K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K


class Human:
    S = 0.106                            # 1.85 m tall
    def __init__(self, targets):
        o = load_obj(DATA + "/3dobjs/base.obj")
        v = o["v"].copy()
        for n, w in targets.items():
            i, d = target(n); v[i] += d * w
        self.dm = v                      # decimetres, as clothes expect
        self.o = o
        W = json.load(open(DATA + "/rigs/standard/weights.game_engine.json"))["weights"]
        self.bones = list(W)
        self.W = np.zeros((len(v), len(self.bones)))
        for k, n in enumerate(self.bones):
            for i, w in W[n]: self.W[i, k] = w
        s = self.W.sum(1, keepdims=True); self.W = np.divide(self.W, s, where=s > 0, out=self.W)
        self.joints = {}
        for f, g in zip(o["f"], o["fg"]):
            n = o["groups"][g]
            if n.startswith("joint-"): self.joints.setdefault(n, set()).update(f)
        rig = json.load(open(DATA + "/rigs/standard/rig.game_engine.json")); rig = rig.get("bones", rig)
        self.parent = {k: b["parent"] for k, b in rig.items()}
        self.scale()
        self.rig = rig
        self.head = {k: self.jp(b["head"]) for k, b in rig.items()}
        self.tail = {k: self.jp(b["tail"]) for k, b in rig.items()}

    def scale(self):
        body = self.dm[: 13380]
        self.off = np.array([0, -body[:, 1].min(), 0])
        self.v = (self.dm + self.off) * self.S

    def jp(self, d):
        if d.get("cube_name"):
            return self.v[list(self.joints[d["cube_name"]])].mean(0)
        if d.get("vertex_index") is not None: return self.v[d["vertex_index"]]
        if d.get("vertex_indices"): return self.v[d["vertex_indices"]].mean(0)
        return np.zeros(3)

    def group(self, name):
        gi = self.o["groups"].index(name)
        k = [i for i, g in enumerate(self.o["fg"]) if g == gi]
        return [self.o["f"][i] for i in k], [self.o["ft"][i] for i in k]

    def fist(self, curl=(68, 88, 50)):
        """Closes both hands around a grip. Returns {side: (centre, grip axis, palm normal)}."""
        v = self.v.copy(); out = {}
        for s in "lr":
            H = self.head; T = self.tail
            across = H[f"index_01_{s}"] - H[f"pinky_01_{s}"]; across /= np.linalg.norm(across)
            fwd = T[f"middle_01_{s}"] - H[f"middle_01_{s}"]; fwd /= np.linalg.norm(fwd)
            palm = np.cross(across, fwd) * (1 if s == "l" else -1)
            hand = H[f"middle_01_{s}"] - H[f"hand_{s}"]
            thumb = T[f"thumb_03_{s}"] - H[f"middle_01_{s}"]
            if palm @ thumb < 0: palm = -palm
            palm /= np.linalg.norm(palm)
            Rg, Hp = {f"hand_{s}": np.eye(3)}, {f"hand_{s}": H[f"hand_{s}"]}
            c0 = H[f"middle_01_{s}"] + palm * 0.030 - fwd * 0.004
            for fn in FINGERS:
                par = f"hand_{s}"
                for k in (1, 2, 3):
                    b = f"{fn}_0{k}_{s}"
                    if fn == "thumb":
                        # aim each thumb bone so it closes over the front of the grip
                        d = T[b] - H[b]; d /= np.linalg.norm(d)
                        hp = Hp[par] + Rg[par] @ (H[b] - H[par])
                        goal = (hp + d * .7 + palm * .45 + fwd * .1, c0 + across * .030 + palm * .030 + fwd * .012, c0 + across * .012 + palm * .012 + fwd * .045)[k - 1]
                        e = goal - hp; e /= np.linalg.norm(e); ax = np.cross(d, e); a = np.degrees(np.arccos(np.clip(d @ e, -1, 1)))
                        Hp[b] = hp; Rg[b] = rodrigues(ax, np.radians(a)); par = b
                        continue
                    else:
                        d = T[b] - H[b]; ax = np.cross(d, palm); a = curl[k - 1] + (6 if fn == "pinky" else 0)
                    R = Rg[par] @ rodrigues(ax, np.radians(a))
                    Hp[b] = Hp[par] + Rg[par] @ (H[b] - H[par]); Rg[b] = R; par = b
            new = np.zeros_like(v); tot = np.zeros(len(v))
            for b, R in Rg.items():
                if b.startswith("hand"): continue
                w = self.W[:, self.bones.index(b)]
                new += w[:, None] * ((v - H[b]) @ R.T + Hp[b]); tot += w
            v = new + (1 - tot)[:, None] * v
            mid = (Hp[f"middle_02_{s}"] + Hp[f"middle_03_{s}"]) / 2
            c = c0 * .6 + (mid + palm * .0 - fwd * .018) * .4
            out[s] = (c, across, palm, fwd)
        self.fisted = v
        return out

    def fold_weights(self):
        """Finger and toe weights go to hand and foot."""
        keep = [b for b in self.bones if b.split("_")[0] not in FINGERS and b != "Root"]
        M = np.zeros((len(self.bones), len(keep)))
        for i, b in enumerate(self.bones):
            t = "hand_" + b[-1] if b.split("_")[0] in FINGERS else ("pelvis" if b == "Root" else b)
            M[i, keep.index(t)] = 1
        return keep, self.W @ M

    def clothes(self, path, W):
        """Fits an .mhclo to this body. Returns verts, weights, faces, uv, face uv."""
        d = os.path.dirname(path); sc = np.ones(3); refs = []; obj = None; on = False
        for l in open(path, encoding="utf8", errors="replace"):
            p = l.split()
            if not p: on = False if refs else on; continue
            if p[0] == "obj_file": obj = p[1]
            elif p[0] in ("x_scale", "y_scale", "z_scale"):
                k = "xyz".index(p[0][0]); a, b = int(p[1]), int(p[2])
                sc[k] = abs(self.dm[a, k] - self.dm[b, k]) / float(p[3])
            elif p[0] == "verts": on = True
            elif on:
                try: float(p[0])
                except ValueError: on = False; continue
                if len(p) == 1: refs.append((int(p[0]),) * 3 + (1., 0., 0., 0., 0., 0.))
                elif len(p) >= 6: refs.append(tuple(int(x) for x in p[:3]) + tuple(float(x) for x in p[3:6]) + (tuple(float(x) for x in p[6:9]) if len(p) >= 9 else (0., 0., 0.)))
        r = np.array(refs); I = r[:, :3].astype(int); B = r[:, 3:6]; O = r[:, 6:9]
        v = (self.dm[I] * B[:, :, None]).sum(1) + O * sc
        w = (W[I] * np.clip(B, 0, None)[:, :, None]).sum(1); w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
        o = load_obj(os.path.join(d, obj))
        assert len(o["v"]) == len(v), (path, len(o["v"]), len(v))
        return dict(v=(v + self.off) * self.S, w=w, f=o["f"], vt=o["vt"], ft=o["ft"])
