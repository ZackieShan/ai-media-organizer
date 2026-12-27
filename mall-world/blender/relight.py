"""Bake the light of a few floors again, without building the whole world.

The sand of the beach is a plane at height 0 that runs under everything north of it. Where a floor is at height 0 as
well (the airport, the hospital, the office) the bake saw the sand lying on top of it and left it black.
build_mall.py now lowers the sand for its bake; this does the same to the saved blender/mall.blend, bakes only the
floors listed here and puts them into the lightmaps that are already there.

    python3 blender/relight.py [--res 4096] [--samples 40]
"""
import os, sys, time
import bpy
import bmesh
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets")
sys.path.insert(0, HERE)


def arg(name, default):
    return int(sys.argv[sys.argv.index(name) + 1]) if name in sys.argv else default


RES, SAMPLES = arg("--res", 4096), arg("--samples", 40)
FLOORS = {"D": [("airport__baked", "carpet_airport"), ("hosp__baked", "floor_vct_green"), ("hosp__baked", "carpet_airport")],
          "F": [("office__baked", "office_carpet")]}

import lib                                  # noqa: E402  (this starts from an empty scene: open the file after it)
bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "mall.blend"))
lib.scene = scene = bpy.data.scenes[0]
bpy.context.window.scene = scene
lib.SAMPLES = SAMPLES
lib.setup_cycles()
bpy.data.objects["sea__unlit"].location.z -= 0.06


def floor_of(name, mat):
    """The faces of one material as an object of their own."""
    o = bpy.data.objects[name]
    new = o.copy()
    new.data = o.data.copy()
    bpy.context.scene.collection.objects.link(new)
    for ob, keep in ((new, True), (o, False)):
        ks = {i for i, m in enumerate(ob.data.materials) if m and m.name == mat}
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.normal_update()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.material_index in ks and f.normal.z > 0.5) != keep], context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
    print(name, mat, len(new.data.polygons), "faces", flush=True)
    return new


for atlas, floors in FLOORS.items():
    t0 = time.time()
    objs = [floor_of(*f) for f in floors]
    img = bpy.data.images.new("relight_" + atlas, RES, RES, float_buffer=True, alpha=False)
    for m in {m for o in objs for m in o.data.materials if m}:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = img
        m.node_tree.nodes.active = n
    mask = np.zeros((RES, RES), bool)
    for o in objs:
        o.hide_render = False
        lm = o.data.uv_layers["lm"]
        o.data.uv_layers.active = lm
        for p in o.data.polygons:
            uv = np.array([lm.data[i].uv for i in p.loop_indices]) * RES
            (u0, v0), (u1, v1) = np.floor(uv.min(0)).astype(int) - 2, np.ceil(uv.max(0)).astype(int) + 2
            mask[max(0, v0):v1, max(0, u0):u1] = True
    lib._edit(objs)
    scene.render.bake.use_clear = True
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, margin=16)
    px = np.empty(RES * RES * 4, np.float32)
    img.pixels.foreach_get(px)
    rgb = lib.denoise(np.minimum(px.reshape(RES, RES, 4)[..., :3], 16.0))
    new = lib.srgb(rgb / lib.LM_RANGE)
    path = os.path.join(OUT, "lightmap_%s.webp" % atlas)
    old = np.asarray(Image.open(path).convert("RGB"))[::-1].astype(np.float32) / 255
    if RES != old.shape[0]:
        k = old.shape[0] // RES
        new, mask = new.repeat(k, 0).repeat(k, 1), mask.repeat(k, 0).repeat(k, 1)
    lit = mask & (old.max(2) > 0.1)
    print("atlas %s: %.0f s, %.1f%% of it; where it was lit before: old %.3f new %.3f" % (atlas, time.time() - t0, mask.mean() * 100, old[lit].mean(), new[lit].mean()))
    enc = np.where(mask[..., None], new, old)
    lib.save_webp(enc, path, 94)
    lib.save_webp(enc.reshape(enc.shape[0] // 2, 2, enc.shape[1] // 2, 2, 3).mean(axis=(1, 3)), path.replace(".webp", "_2k.webp"), 94)
