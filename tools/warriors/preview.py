"""preview.render(out, [(v, faces, colour)], ...) : quick cycles render of raw meshes."""
import bpy, math, numpy as np
def render(out, items, views=(0, 90, 180), res=(1500, 900), centre=(0, .95, 0), size=2.1, samples=10, smooth=True):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; mats = {}
    n = len(views)
    for vi, a in enumerate(views):
        for v, f, c in items:
            m = bpy.data.meshes.new("m"); c0, s0 = math.cos(math.radians(a)), math.sin(math.radians(a)); p = np.asarray(v) - centre
            x = p[:, 0] * c0 + p[:, 2] * s0; z = -p[:, 0] * s0 + p[:, 2] * c0
            q = np.stack([x + (vi - (n - 1) / 2) * size * res[0] / res[1] / n, -z, p[:, 1]], 1)
            m.from_pydata(q.tolist(), [], [list(map(int, t)) for t in f])
            if smooth: m.shade_smooth()
            k = tuple(c)
            if k not in mats:
                mt = bpy.data.materials.new("x"); mt.use_nodes = True; b = mt.node_tree.nodes["Principled BSDF"]
                b.inputs["Base Color"].default_value = (*k[:3], 1); b.inputs["Roughness"].default_value = k[3] if len(k) > 3 else .7; b.inputs["Metallic"].default_value = k[4] if len(k) > 4 else 0
                mats[k] = mt
            m.materials.append(mats[k]); sc.collection.objects.link(bpy.data.objects.new("o", m))
    sc.render.engine = "CYCLES"; sc.cycles.samples = samples; sc.cycles.use_denoising = False
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .68, 1)
    l = bpy.data.lights.new("s", "SUN"); l.energy = 3.5; lo = bpy.data.objects.new("s", l); lo.rotation_euler = (.8, .1, -.7); sc.collection.objects.link(lo)
    c = bpy.data.cameras.new("c"); c.type = "ORTHO"; c.ortho_scale = size * max(res) / res[1] if res[0] > res[1] else size; co = bpy.data.objects.new("c", c)
    co.location = (0, -10, 0); co.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(co); sc.camera = co
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.filepath = out; bpy.ops.render.render(write_still=True)
