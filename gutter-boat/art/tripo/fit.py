"""fit.py : run inside Blender.
blender -b --python fit.py -- <in.glb> <out.glb> key=value ...
  fit=z:0.64      scale so the size along that axis (x, y, z, or xy for the longer of x and y) is this many metres
  yaw=90          turn about the up axis first, in degrees
  low=0           where the lowest point ends up (a number), or low=centre to centre it top to bottom
  tex=1024        longest side of every texture
  tris=8000       cut down to about this many triangles if it has more
  name=stone      name for the material
Blender axes: z is up, and -y is the game's +z.
"""
import bpy, sys, math
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, dst = args[0], args[1]
opt = dict(a.split("=", 1) for a in args[2:])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.scene.objects:
    o.select_set(o.type == "MESH")
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
# Free it from any parent, keeping where it is.
world = obj.matrix_world.copy()
obj.parent = None
obj.matrix_world = world
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

def box():
    lo = Vector((1e9, 1e9, 1e9)); hi = Vector((-1e9, -1e9, -1e9))
    for v in obj.data.vertices:
        for i in range(3):
            lo[i] = min(lo[i], v.co[i]); hi[i] = max(hi[i], v.co[i])
    return lo, hi

yaw = math.radians(float(opt.get("yaw", "0")))
if yaw != 0.0:
    obj.data.transform(Matrix.Rotation(yaw, 4, "Z"))
lo, hi = box()
size = hi - lo
axis, want = opt.get("fit", "z:1").split(":")
have = {"x": size.x, "y": size.y, "z": size.z, "xy": max(size.x, size.y)}[axis]
obj.data.transform(Matrix.Scale(float(want) / have, 4))
lo, hi = box()
low = opt.get("low", "0")
down = (lo.z + hi.z) * 0.5 if low == "centre" else lo.z - float(low)
obj.data.transform(Matrix.Translation(Vector((-(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, -down))))
obj.data.update()

want_tris = int(opt.get("tris", "0"))
obj.data.calc_loop_triangles()
have_tris = len(obj.data.loop_triangles)
if want_tris and have_tris > want_tris * 1.1:
    cut = obj.modifiers.new("cut", "DECIMATE")
    cut.ratio = want_tris / have_tris
    bpy.ops.object.modifier_apply(modifier="cut")

tex = int(opt.get("tex", "1024"))
for image in bpy.data.images:
    if image.size[0] > tex or image.size[1] > tex:
        k = tex / max(image.size)
        image.scale(max(1, int(image.size[0] * k)), max(1, int(image.size[1] * k)))
# Plain names for the maps, so the files the game engine unpacks are called <model>_color.jpg and so on.
for image in bpy.data.images:
    kind = image.name.split("_")[0].lower()
    image.name = {"color": "color", "normalgl": "normal", "orm": "orm"}.get(kind, kind)
for index, material in enumerate(obj.data.materials):
    if material:
        material.name = opt.get("name", "model") + ("" if index == 0 else "_%d" % index)
obj.name = opt.get("name", "model")
obj.data.name = obj.name
for o in list(bpy.context.scene.objects):
    if o != obj:
        bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88, export_yup=True, export_apply=True, export_animations=False)
lo, hi = box()
obj.data.calc_loop_triangles()
print("FIT %s: x %.4f y %.4f z %.4f, low %.4f, %d triangles" % (obj.name, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, lo.z, len(obj.data.loop_triangles)))
