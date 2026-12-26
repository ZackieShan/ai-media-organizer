"""inspect.py : run inside Blender. Imports a GLB (path after --) and prints its size, triangles and textures."""
import bpy, sys
path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
tris = 0
lo = [1e9] * 3; hi = [-1e9] * 3
for o in bpy.context.scene.objects:
    if o.type != "MESH":
        continue
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
    for v in o.data.vertices:
        w = o.matrix_world @ v.co
        for i in range(3):
            lo[i] = min(lo[i], w[i]); hi[i] = max(hi[i], w[i])
    print("OBJ", o.name[:40], "mats", [m.name[:30] for m in o.data.materials if m])
print("TRIS", tris, "SIZE x %.3f y %.3f z %.3f" % tuple(hi[i] - lo[i] for i in range(3)), "LOW z %.3f" % lo[2])
for im in bpy.data.images:
    print("IMG", im.name[:40], tuple(im.size))
