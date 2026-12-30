"""Builds assets/ground/pine_{a,b}.glb: conifers with drooping, ragged boughs, one metre tall at scale 1."""
import os
import numpy as np
from glb import Glb
from build import tris
OUT = os.path.dirname(os.path.abspath(__file__)) + "/../../assets/ground/"


def pine(name, seed, whorls, width, bare):
    r = np.random.default_rng(seed); P = {"bark": [[], [], [], []], "needles": [[], [], [], []]}
    def add(m, v, n, c, F): o = sum(len(x) for x in P[m][0]); P[m][0].append(np.array(v, float)); P[m][1].append(np.array(n, float)); P[m][2].append(np.array(c, float)); P[m][3].append(tris(F) + o)
    a = np.linspace(0, 2 * np.pi, 9); R = [(.030, -.03), (.024, .03), (.018, .4), (.003, .98)]; v = [(np.cos(t) * q, y, np.sin(t) * q) for q, y in R for t in a]; n = [(np.cos(t), .1, np.sin(t)) for _ in R for t in a]; add("bark", v, n, np.ones((len(v), 3)), [[i * 9 + k, (i + 1) * 9 + k, (i + 1) * 9 + k + 1, i * 9 + k + 1] for i in range(3) for k in range(8)])
    for w in range(whorls):
        t = w / (whorls - 1); y = bare + (1 - bare) * t ** .92 * .97; L = width * (1 - t) ** .8 + .025; k = int(round(9 - 4 * t))
        for b in range(k):
            an = 2 * np.pi * (b + r.uniform(-.25, .25)) / k + w * 1.3; l = L * r.uniform(.78, 1.15); d = np.array([np.cos(an), 0, np.sin(an)]); s = np.array([-d[2], 0, d[0]]); rise = .15 - .55 * (1 - t); V, N, C, F = [], [], [], []
            m = 6
            for i in range(m + 1):         # spine of the bough, with needle sprays hanging either side
                u = i / m; c = d * l * u + np.array([0, y + l * (rise * u - .38 * u * u + .22 * u ** 3), 0]); hw = l * .42 * np.sin(np.pi * min(1, u * .82 + .16)) * r.uniform(.8, 1.15); sh = .42 + .7 * u
                V += [c - s * hw - d * hw * .15 + (0, -hw * .55, 0), c + (0, .006, 0), c + s * hw - d * hw * .15 + (0, -hw * .55, 0)]; up = d * .55 + np.array([0, .9, 0]); N += [up - s * .5, up, up + s * .5]; g = r.uniform(.85, 1.15); C += [[sh * g * 1.1] * 3, [sh * g * .75] * 3, [sh * g * 1.1] * 3]
            for i in range(m):
                o = i * 3; F += [[o + 1, o + 4, o + 3], [o + 1, o + 3 + 2, o + 4]]        # solid heart
                for q, sd in ((0, -1), (2, 1)):  # ragged edge: notched triangles
                    tip = V[o + q] + d * l * .05 + s * sd * l * r.uniform(.02, .07) + np.array([0, -l * r.uniform(.02, .07), 0]); V.append(tip); N.append(N[o + q]); C.append([C[o + q][0] * 1.12] * 3); F += [[o + 1, o + 4, len(V) - 1]]
            F += [f[::-1] for f in F]; add("needles", V, N, C, F)
    g = Glb(); g.mesh(name, [dict(mat=m, v=np.vstack(p[0]), n=(lambda x: x / np.linalg.norm(x, axis=1, keepdims=True))(np.vstack(p[1])), uv=np.vstack(p[0])[:, :2] * 8, col=np.hstack([np.vstack(p[2]), np.ones((sum(map(len, p[2])), 1))]), tri=np.vstack(p[3])) for m, p in P.items()]); g.save(OUT + name + ".glb"); print(name, sum(len(np.vstack(p[3])) for p in P.values()))


pine("pine_a", 3, 17, .26, .12); pine("pine_b", 8, 13, .34, .08)
