"""Makes the paint map of a one-piece generated car: which parts of its picture are
paintwork (red channel), which are bright metal (green) and which are tyre rubber (blue).

  blender -b --python paint_mask.py -- <fitted car .glb> <colour map .jpg> <out .png>

The colour map alone cannot say: body, hubcaps and bumpers are all white in it. So the
model says where each triangle is (in a wheel, on a bumper, or neither) and the picture
says what colour it is there.
"""
import sys
import bpy
import numpy as np

src, color_path, dst = sys.argv[sys.argv.index("--") + 1:][:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
obj = next(o for o in bpy.data.objects if o.type == "MESH")
mesh = obj.data
world = obj.matrix_world
points = np.array([world @ v.co for v in mesh.vertices])
low, high = points.min(axis=0), points.max(axis=0)
# The car lies along whichever of x and y is longer. Up is z.
long_axis = 0 if (high[0] - low[0]) > (high[1] - low[1]) else 1
side_axis = 1 - long_axis
length = high[long_axis] - low[long_axis]
height = high[2] - low[2]
# Where the tyres touch the ground says where the axles are.
touching = points[points[:, 2] < low[2] + 0.03 * height]
middle = (low[long_axis] + high[long_axis]) * 0.5
axles = [touching[touching[:, long_axis] < middle][:, long_axis].mean(), touching[touching[:, long_axis] >= middle][:, long_axis].mean()]
wheel_top = touching[:, 2].max()
radius = 0.085 * length
half_width = (high[side_axis] - low[side_axis]) * 0.5
side_middle = (low[side_axis] + high[side_axis]) * 0.5
print("PAINT axles", [round(float(a), 2) for a in axles], "radius", round(radius, 2), "length", round(float(length), 2))

color = bpy.data.images.load(color_path)
w, h = color.size
pixels = np.empty(w * h * 4, dtype=np.float32)
color.pixels.foreach_get(pixels)
pixels = pixels.reshape(h, w, 4)
zone = np.zeros((h, w), dtype=np.uint8)
uvs = mesh.uv_layers.active.data
mesh.calc_loop_triangles()
for tri in mesh.loop_triangles:
    centre = np.mean([points[i] for i in tri.vertices], axis=0)
    up = centre[2] - low[2]
    out = abs(centre[side_axis] - side_middle) / half_width
    which = 0
    for axle in axles:
        reach = np.hypot(centre[long_axis] - axle, up - radius)
        if reach < radius * 1.08 and out > 0.6:
            # The hub in the middle, or the tyre and the arch round it.
            which = 1 if reach < radius * 0.62 else 3
    ends = abs(centre[long_axis] - middle) / (length * 0.5)
    if which == 0 and ends > 0.93 and 0.2 * height < up < 0.42 * height:
        which = 2
    if which == 0:
        continue
    uv = np.array([[uvs[l].uv[0] * w, uvs[l].uv[1] * h] for l in tri.loops])
    x0, y0 = np.floor(uv.min(axis=0)).astype(int) - 1
    x1, y1 = np.ceil(uv.max(axis=0)).astype(int) + 1
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
    if x1 < x0 or y1 < y0:
        continue
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    a, b, c = uv
    det = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(det) < 1e-9:
        continue
    l1 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / det
    l2 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / det
    inside = (l1 >= -0.6 / max(abs(det) ** 0.5, 1.0)) & (l2 >= -0.6 / max(abs(det) ** 0.5, 1.0)) & (l1 + l2 <= 1.0 + 0.6 / max(abs(det) ** 0.5, 1.0))
    zone[y0:y1 + 1, x0:x1 + 1][inside] = which

rgb = pixels[:, :, :3]
bright = rgb.mean(axis=2)
spread = rgb.max(axis=2) - rgb.min(axis=2)
pale = (bright > 0.55) & (spread < 0.16)
out = np.zeros((h, w, 4), dtype=np.float32)
out[:, :, 3] = 1.0
out[:, :, 0] = (pale & ((zone == 0) | (zone == 3))).astype(np.float32)
out[:, :, 1] = ((bright > 0.42) & (spread < 0.16) & ((zone == 1) | (zone == 2))).astype(np.float32)
out[:, :, 2] = (((zone == 1) | (zone == 3)) & (bright <= 0.42)).astype(np.float32)
print("PAINT share paint %.3f metal %.3f rubber %.3f" % (out[:, :, 0].mean(), out[:, :, 1].mean(), out[:, :, 2].mean()))
image = bpy.data.images.new("paint", w, h)
image.pixels.foreach_set(out.ravel())
image.filepath_raw = dst
image.file_format = "PNG"
image.save()
