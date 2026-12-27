"""fit_frog.py : lays the generated frog flat facing the game's -z, and gives it bones so its back legs can move.
  blender -b --python fit_frog.py -- <folder of downloads> <output folder>
The joints were measured off the model by eye (metres before scaling). Every point of the skin goes with the
bones it is nearest to, for how thick each limb is, so knees and hips bend softly.
"""
import bpy, sys, math, os
import numpy as np
from mathutils import Matrix, Vector
src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
# spread() is fit_small.py's, which runs its table when it is run and not when it is read from here.
SOURCE = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "fit_small.py")).read()
exec(SOURCE[SOURCE.index("def spread"):SOURCE.index("def pictures")])
SCALE = 0.178  # the body comes out 8.5 cm long
# After turning: x to its right, y forward (the game's -z), z up.
MIDDLE = 0.018
JOINTS = {"L": [(-0.045, 0.095, 0.105), (-0.140, -0.012, 0.105), (-0.112, -0.190, 0.200), (-0.205, -0.400, 0.150)],
          "R": [(0.080, 0.095, 0.105), (0.170, -0.014, 0.105), (0.142, -0.190, 0.215), (0.240, -0.400, 0.150)]}
ARMS = {"L": [(-0.072, 0.285, 0.015), (-0.190, 0.350, -0.220)], "R": [(0.108, 0.285, 0.015), (0.236, 0.350, -0.220)]}
THICK = [0.040, 0.034, 0.034]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(src, "frog", "frog.glb"))
obj = next(o for o in bpy.data.objects if o.type == "MESH")
world = obj.matrix_world.copy(); obj.parent = None; obj.matrix_world = world
for o in list(bpy.data.objects):
    if o != obj:
        bpy.data.objects.remove(o)
bpy.context.view_layer.objects.active = obj; obj.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
obj.data.transform(Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Rotation(math.radians(-90), 4, "Z"))
spread(obj)
for image in bpy.data.images:
    kind = image.name.split("_")[0].lower()
    image.name = {"color": "color", "normalgl": "normal", "orm": "orm"}.get(kind, kind)

p = np.array([v.co[:] for v in obj.data.vertices])


def far(a, b):
    a, b = np.array(a), np.array(b)
    t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)[:, None]
    return np.linalg.norm(p - (a + t * (b - a)), axis=1)


bones = {"body": np.minimum(far((MIDDLE, 0.42, 0.06), (MIDDLE, 0.12, 0.09)) / 0.105, far((MIDDLE, 0.12, 0.13), (MIDDLE, 0.045, 0.15)) / 0.040)}
for side, j in JOINTS.items():
    other = (p[:, 0] < MIDDLE) if side == "R" else (p[:, 0] > MIDDLE)
    for k, part in enumerate(("thigh", "shin", "foot")):
        bones[part + "_" + side] = far(j[k], j[k + 1]) / THICK[k] + other * 50.0
for side, (a, b) in ARMS.items():
    other = (p[:, 0] < MIDDLE) if side == "R" else (p[:, 0] > MIDDLE)
    bones["arm_" + side] = far(a, b) / 0.045 + other * 50.0
names = list(bones)
arms = [i for i, n in enumerate(names) if n.startswith("arm")]
legs = [i for i, n in enumerate(names) if i and i not in arms]
d = np.stack([bones[n] for n in names], 1)
w = np.exp(-(d - d.min(1, keepdims=True)) * 5.0)
# Arms and head never go with the legs, nor toes with the body.
w[np.ix_(p[:, 1] > 0.16, legs)] = 0.0
w[np.ix_(p[:, 1] < 0.16, arms)] = 0.0
w[p[:, 1] < -0.02, 0] = 0.0
w /= w.sum(1, keepdims=True)

shift = Vector((-MIDDLE, -0.1, 0.0))
fit = Matrix.Scale(SCALE, 4) @ Matrix.Translation(shift)
obj.data.transform(fit)
arm = bpy.data.armatures.new("frog_bones"); rig = bpy.data.objects.new("frog_bones", arm)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT")


def bone(name, a, b, parent=None):
    e = arm.edit_bones.new(name); e.head = fit @ Vector(a); e.tail = fit @ Vector(b); e.parent = parent
    return e


body = bone("body", (MIDDLE, 0.1, 0.1), (MIDDLE, 0.4, 0.1))
for side, j in JOINTS.items():
    up = body
    for k, part in enumerate(("thigh", "shin", "foot")):
        up = bone(part + "_" + side, j[k], j[k + 1], up)
    tip = Vector(j[3]); bone("toe_" + side, tip, tip + Vector((0, -0.05, 0)), up)
for side, (a, b) in ARMS.items():
    bone("arm_" + side, a, b, body); bone("hand_" + side, b, Vector(b) + Vector((0, 0.05, 0)), arm.edit_bones["arm_" + side])
bpy.ops.object.mode_set(mode="OBJECT")
for i, n in enumerate(names):
    g = obj.vertex_groups.new(name=n)
    for v in np.nonzero(w[:, i] > 0.02)[0]:
        g.add([int(v)], float(w[v, i]), "REPLACE")
obj.parent = rig
obj.modifiers.new("bones", "ARMATURE").object = rig
obj.name = obj.data.name = "frog"; obj.data.materials[0].name = "frog"
bpy.ops.export_scene.gltf(filepath=os.path.join(dst, "frog.glb"), export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88, export_yup=True, export_animations=False, export_skins=True)
q = np.array([v.co[:] for v in obj.data.vertices])
print("FROG", q.min(0).round(4), q.max(0).round(4))
