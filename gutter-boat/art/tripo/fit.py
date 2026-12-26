"""fit.py : run inside Blender.
blender -b --python fit.py -- <in.glb> <out.glb> key=value ...
  fit=z:0.64      scale so the size along that axis (x, y, z, or xy for the longer of x and y) is this many metres
  yaw=90          turn about the up axis first, in degrees
  low=0           where the lowest point ends up (a number), or low=centre to centre it top to bottom
  tex=1024        longest side of every texture
  tris=8000       cut down to about this many triangles if it has more
  name=stone      name for the material
  foot=1          put the origin under the middle of the lowest part (a post's base) and not the middle of the whole
  reach=2.2       after that, stretch along x so the far end is this far from the origin (a lamp's arm)
  wide=0.65       then squeeze it across (the game's z) by this much
  bleach=1        turn signal red in the colour map to plain off-white (a flag that came out with lettering on it)
  glow=1          make a glow map from the warm bright parts of the colour map (lit windows) and wire it in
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
mid_x = (lo.x + hi.x) * 0.5
mid_y = (lo.y + hi.y) * 0.5
if opt.get("foot", "0") == "1":
    base = [v.co for v in obj.data.vertices if v.co.z < lo.z + (hi.z - lo.z) * 0.02]
    mid_x = (min(c.x for c in base) + max(c.x for c in base)) * 0.5
    mid_y = (min(c.y for c in base) + max(c.y for c in base)) * 0.5
obj.data.transform(Matrix.Translation(Vector((-mid_x, -mid_y, -down))))
if "reach" in opt:
    lo, hi = box()
    obj.data.transform(Matrix.Diagonal(Vector((float(opt["reach"]) / hi.x, 1.0, 1.0, 1.0))))
if "wide" in opt:
    obj.data.transform(Matrix.Diagonal(Vector((1.0, float(opt["wide"]), 1.0, 1.0))))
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
if opt.get("bleach", "0") == "1":
    # Signal red (a flag with lettering on it) becomes plain off-white cloth. Brick is left alone.
    import numpy
    colour = next(i for i in bpy.data.images if i.name == "color")
    w, h = colour.size
    px = numpy.empty(w * h * 4, dtype=numpy.float32)
    colour.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    red = numpy.clip((px[:, 0] - 0.55) * 8.0, 0.0, 1.0) * numpy.clip((0.4 - px[:, 1]) * 10.0, 0.0, 1.0) * numpy.clip((px[:, 0] - px[:, 1] - 0.33) * 10.0, 0.0, 1.0)
    for channel, cloth in enumerate((0.9, 0.88, 0.84)):
        px[:, channel] = px[:, channel] * (1.0 - red) + cloth * red
    colour.pixels.foreach_set(px.ravel())
    colour.pack()
    print("BLEACH share of the map: %.2f%%" % (100.0 * float((red > 0.5).mean())))
if opt.get("glow", "0") == "1":
    # Lit windows: where the colour map is bright, warm and strongly coloured, it shines by itself.
    import numpy
    colour = next(i for i in bpy.data.images if i.name == "color")
    w, h = colour.size
    px = numpy.empty(w * h * 4, dtype=numpy.float32)
    colour.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    r, g, b = px[:, 0], px[:, 1], px[:, 2]
    # Lamp-lit orange and yellow, and not brick, a red flag or a brown door.
    warm = numpy.clip((r - 0.6) * 8.0, 0.0, 1.0) * numpy.clip((r - b - 0.18) * 10.0, 0.0, 1.0) * numpy.clip((g - 0.42) * 10.0, 0.0, 1.0) * numpy.clip((0.3 - (r - g)) * 12.0, 0.0, 1.0)
    out = numpy.zeros_like(px)
    out[:, 0] = r * warm; out[:, 1] = g * warm; out[:, 2] = b * warm; out[:, 3] = 1.0
    glow = bpy.data.images.new("glow", w, h)
    glow.pixels.foreach_set(out.ravel())
    glow.pack()
    # The colour map keeps dark glass there, so the windows are dark when the glow is off.
    for channel, glass in enumerate((0.10, 0.13, 0.16)):
        px[:, channel] = px[:, channel] * (1.0 - warm) + glass * warm
    colour.pixels.foreach_set(px.ravel())
    colour.pack()
    print("GLOW share of the map that shines: %.2f%%" % (100.0 * float((warm > 0.5).mean())))
    material = obj.data.materials[0]
    tree = material.node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = glow
    tree.links.new(node.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 1.0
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
