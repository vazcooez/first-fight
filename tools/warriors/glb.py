"""Small glTF writer: skinned meshes and animations on a skeleton whose rest rotations are all identity
(except helper slots), so a bone's pose rotation is simply parent^-1 * global."""
import json, struct
import numpy as np


class Glb:
    def __init__(self):
        self.b = bytearray(); self.j = dict(asset={"version": "2.0", "generator": "banner-clash"}, scene=0, scenes=[{"nodes": []}], nodes=[], meshes=[], accessors=[], bufferViews=[], buffers=[], materials=[])

    def acc(self, a, ty, ct, target=None, mm=False):
        while len(self.b) % 4: self.b.append(0)
        off = len(self.b); raw = a.tobytes(); self.b += raw
        v = dict(buffer=0, byteOffset=off, byteLength=len(raw))
        if target: v["target"] = target
        self.j["bufferViews"].append(v)
        d = dict(bufferView=len(self.j["bufferViews"]) - 1, componentType=ct, count=len(a), type=ty)
        if mm:
            m = a.reshape(len(a), -1); d["min"] = m.min(0).tolist(); d["max"] = m.max(0).tolist()
        self.j["accessors"].append(d)
        return len(self.j["accessors"]) - 1

    def skeleton(self, bones, parent, head, rot):
        """rot: {bone: 3x3} for bones with a rest orientation."""
        N = self.j["nodes"]; self.idx = {}
        for b in bones: self.idx[b] = len(N); N.append(dict(name=b, children=[]))
        for b in bones:
            p = parent.get(b); n = N[self.idx[b]]
            t = head[b] - (head[p] if p else 0)
            if p and p in rot: t = rot[p].T @ t
            n["translation"] = [float(x) for x in t]
            if b in rot: n["rotation"] = [float(x) for x in quat(rot[b])]
            if p: N[self.idx[p]]["children"].append(self.idx[b])
        for b in bones:
            if not N[self.idx[b]]["children"]: del N[self.idx[b]]["children"]
        ib = []
        for b in bones:
            m = np.eye(4); R = rot.get(b, np.eye(3)); m[:3, :3] = R.T; m[:3, 3] = -R.T @ head[b]; ib.append(m.T)
        self.j["skins"] = [dict(joints=[self.idx[b] for b in bones], inverseBindMatrices=self.acc(np.array(ib, "<f4"), "MAT4", 5126), skeleton=self.idx[bones[0]])]
        self.arm = len(N); N.append(dict(name="Rig", children=[self.idx[bones[0]]])); self.j["scenes"][0]["nodes"] = [self.arm]

    def mesh(self, name, prims):
        """prims: list of dicts mat,v,n,uv,uv2,col,w(top4 idx,val),tri"""
        P = []
        for p in prims:
            m = next((i for i, x in enumerate(self.j["materials"]) if x["name"] == p["mat"]), None)
            if m is None: m = len(self.j["materials"]); self.j["materials"].append(dict(name=p["mat"]))
            a = dict(POSITION=self.acc(p["v"].astype("<f4"), "VEC3", 5126, 34962, True), NORMAL=self.acc(p["n"].astype("<f4"), "VEC3", 5126, 34962),
                     TEXCOORD_0=self.acc(p["uv"].astype("<f4"), "VEC2", 5126, 34962))
            if p.get("uv2") is not None: a["TEXCOORD_1"] = self.acc(p["uv2"].astype("<f4"), "VEC2", 5126, 34962)
            if p.get("tan") is not None: a["TANGENT"] = self.acc(p["tan"].astype("<f4"), "VEC4", 5126, 34962)
            if p.get("col") is not None: a["COLOR_0"] = self.acc(p["col"].astype("<f4"), "VEC4", 5126, 34962)
            if p.get("w") is not None:
                k = np.argsort(-p["w"], 1)[:, :4]; w = np.take_along_axis(p["w"], k, 1); w = w / w.sum(1, keepdims=True); k = np.where(w > 0, k, 0)
                a["JOINTS_0"] = self.acc(k.astype("<u2"), "VEC4", 5123, 34962); a["WEIGHTS_0"] = self.acc(w.astype("<f4"), "VEC4", 5126, 34962)
            P.append(dict(attributes=a, indices=self.acc(p["tri"].astype("<u4").reshape(-1), "SCALAR", 5125, 34963), material=m))
        self.j["meshes"].append(dict(name=name, primitives=P))
        n = dict(name=name, mesh=len(self.j["meshes"]) - 1)
        if "skins" in self.j: n["skin"] = 0
        self.j["nodes"].append(n)
        if "skins" in self.j: self.j["nodes"][self.arm]["children"].append(len(self.j["nodes"]) - 1)
        else: self.j["scenes"][0]["nodes"].append(len(self.j["nodes"]) - 1)

    def anim(self, name, times, rots, pos):
        """rots {bone: (T,4) xyzw}, pos {bone: (T,3)}"""
        t = self.acc(np.array(times, "<f4"), "SCALAR", 5126, mm=True); S, C = [], []
        for path, d, ty in (("rotation", rots, "VEC4"), ("translation", pos, "VEC3")):
            for b, a in d.items():
                S.append(dict(input=t, output=self.acc(np.asarray(a, "<f4"), ty, 5126), interpolation="LINEAR"))
                C.append(dict(sampler=len(S) - 1, target=dict(node=self.idx[b], path=path)))
        self.j.setdefault("animations", []).append(dict(name=name, samplers=S, channels=C))

    def save(self, path):
        self.j["buffers"] = [dict(byteLength=len(self.b))]
        if not self.j["materials"]: del self.j["materials"]
        if not self.j["meshes"]: del self.j["meshes"]
        js = json.dumps(self.j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4); b = bytes(self.b) + b"\0" * (-len(self.b) % 4)
        open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(b)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(b), b"BIN\0") + b)


def quat(R):
    """3x3 (or Nx3x3) to xyzw."""
    R = np.asarray(R); one = R.ndim == 2; R = R.reshape(-1, 3, 3); m = R
    K = np.empty((len(R), 4, 4)); x = m[:, 0, 0]; y = m[:, 1, 1]; z = m[:, 2, 2]
    K[:, 0] = np.stack([x - y - z, m[:, 0, 1] + m[:, 1, 0], m[:, 0, 2] + m[:, 2, 0], m[:, 2, 1] - m[:, 1, 2]], 1)
    K[:, 1] = np.stack([m[:, 0, 1] + m[:, 1, 0], y - x - z, m[:, 1, 2] + m[:, 2, 1], m[:, 0, 2] - m[:, 2, 0]], 1)
    K[:, 2] = np.stack([m[:, 0, 2] + m[:, 2, 0], m[:, 1, 2] + m[:, 2, 1], z - x - y, m[:, 1, 0] - m[:, 0, 1]], 1)
    K[:, 3] = np.stack([m[:, 2, 1] - m[:, 1, 2], m[:, 0, 2] - m[:, 2, 0], m[:, 1, 0] - m[:, 0, 1], x + y + z], 1)
    q = np.linalg.eigh(K / 3)[1][:, :, 3]; q *= np.where(q[:, 3:] < 0, -1, 1)
    return q[0] if one else q


def unquat(q):
    q = np.asarray(q, float); x, y, z, w = np.moveaxis(q / np.linalg.norm(q, axis=-1, keepdims=True), -1, 0)
    return np.stack([np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1), np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
                     np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)
