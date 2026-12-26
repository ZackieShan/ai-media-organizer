# Builds every prop the game shows that is not the street, the water or a
# boat part, and writes each one to art/models/props/<name>.glb.
#
#   blender -b --python art/blender/build_props.py -- art/models/props
#
# Everything is real size, in metres. Blender is Z up; the exporter turns
# that into Godot's Y up, so Blender (x, y, z) arrives as Godot (x, z, -y).
# A thing that faces down the street in Godot (-Z) faces +Y here.
#
# Material names are what the game looks surfaces up by (Props.paint in
# scenery/props.gd), so "paint", "petal", "glass_lit" and the like are part
# of the contract with the scripts. Colours here are the defaults.

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "art/models/props"
TAU = math.tau


# ---------------------------------------------------------------- helpers

def linear(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


def screen(v):
    """The opposite of linear(), for one number."""
    return 12.92 * v if v <= 0.0031308 else 1.055 * v ** (1.0 / 2.4) - 0.055


def mat(name, color, rough=0.6, metal=0.0, emit=0.0, vertex=False, two_sided=False):
    """A plain painted surface. With `vertex`, the colour comes from the mesh."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not two_sided
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*linear(color), 1.0)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    if emit > 0.0:
        shader.inputs["Emission Color"].default_value = (*linear(color), 1.0)
        shader.inputs["Emission Strength"].default_value = emit
    if vertex:
        shader.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
        paint = m.node_tree.nodes.new("ShaderNodeVertexColor")
        paint.name = "Color Attribute"
        paint.layer_name = "Col"
        m.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
    return m


def finish(name, bm, mats, smooth=True, angle=40.0, recalc=True):
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    shade(mesh, smooth, angle)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def shade(mesh, smooth=True, angle=40.0):
    for face in mesh.polygons:
        face.use_smooth = smooth
    mesh.use_auto_smooth = True
    mesh.auto_smooth_angle = math.radians(angle)


def bake(obj, smooth=True, angle=40.0):
    """Makes the object's modifiers part of its mesh."""
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    obj.modifiers.clear()
    obj.data = mesh
    shade(mesh, smooth, angle)
    return obj


def join(name, objs):
    """One mesh out of several, keeping every material once."""
    bm = bmesh.new()
    mats = []
    for obj in objs:
        remap = []
        for m in obj.data.materials:
            if m not in mats:
                mats.append(m)
            remap.append(mats.index(m))
        part = bmesh.new()
        part.from_mesh(obj.data)
        part.transform(obj.matrix_world)
        for face in part.faces:
            face.material_index = remap[face.material_index] if remap else 0
        scratch = bpy.data.meshes.new("scratch")
        part.to_mesh(scratch)
        part.free()
        bm.from_mesh(scratch)
        # from_mesh appends; material indices already point into `mats`.
        bpy.data.meshes.remove(scratch)
        bpy.data.objects.remove(obj)
    return finish(name, bm, mats, recalc=False)


def paint(obj, colour_of):
    """Vertex colours from a function of (position, normal), on the surfaces
    whose material takes its colour from the mesh. The rest are left white."""
    mesh = obj.data
    layer = mesh.color_attributes.get("Col") or mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    takes = [m.node_tree.nodes.get("Color Attribute") is not None for m in mesh.materials]
    for face in mesh.polygons:
        for index in face.loop_indices:
            vertex = mesh.vertices[mesh.loops[index].vertex_index]
            c = colour_of(vertex.co, vertex.normal) if takes[face.material_index] else (1.0, 1.0, 1.0)
            layer.data[index].color_srgb = (c[0], c[1], c[2], 1.0)
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    mesh.color_attributes.active_color_index = mesh.color_attributes.find("Col")


def lathe(bm, profile, seg=32, mat_index=0, axis="Z", wrap=False, at=Vector((0, 0, 0)), turn=None):
    """Spins (radius, height[, material]) pairs around an axis."""
    rings = []
    for point in profile:
        r, h = point[0], point[1]
        ring = []
        count = 1 if r < 1e-7 else seg
        for step in range(count):
            a = TAU * step / seg
            p = Vector((r * math.cos(a), r * math.sin(a), h))
            if axis == "X":
                p = Vector((h, r * math.cos(a), r * math.sin(a)))
            elif axis == "Y":
                p = Vector((r * math.sin(a), h, r * math.cos(a)))
            if turn is not None:
                p = turn @ p
            ring.append(bm.verts.new(p + at))
        rings.append(ring)
    made = []
    spans = len(rings) if wrap else len(rings) - 1
    for i in range(spans):
        a, b = rings[i], rings[(i + 1) % len(rings)]
        index = profile[i][2] if len(profile[i]) > 2 else mat_index
        for j in range(seg):
            k = (j + 1) % seg
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                face = bm.faces.new((a[0], b[k], b[j]))
            elif len(b) == 1:
                face = bm.faces.new((a[j], a[k], b[0]))
            else:
                face = bm.faces.new((a[j], a[k], b[k], b[j]))
            face.material_index = index
            made.append(face)
    return rings, made


def ball(bm, centre, radii, mat_index=0, seg=24, rings=12, turn=None):
    made = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    shape = Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    if turn is not None:
        shape = turn.to_4x4() @ shape
    shape = Matrix.Translation(centre) @ shape
    bmesh.ops.transform(bm, matrix=shape, verts=made["verts"])
    for v in made["verts"]:
        for face in v.link_faces:
            face.material_index = mat_index


def box(bm, low, high, mat_index=0):
    made = bmesh.ops.create_cube(bm, size=1.0)
    low, high = Vector(low), Vector(high)
    size = high - low
    shape = Matrix.Translation((low + high) * 0.5) @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    bmesh.ops.transform(bm, matrix=shape, verts=made["verts"])
    faces = set()
    for v in made["verts"]:
        faces.update(v.link_faces)
    for face in faces:
        face.material_index = mat_index
    return made["verts"]


def tube(bm, points, radii, sides=10, mat_index=0, caps=True):
    """A round pipe along a list of points."""
    rings = []
    for i, p in enumerate(points):
        p = Vector(p)
        ahead = Vector(points[min(i + 1, len(points) - 1)]) - Vector(points[max(i - 1, 0)])
        ahead.normalize()
        side = ahead.cross(Vector((0, 1, 0)))
        if side.length < 1e-4:
            side = ahead.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(ahead)
        r = radii[i] if isinstance(radii, (list, tuple)) else radii
        rings.append([bm.verts.new(p + (side * math.cos(TAU * s / sides) + up * math.sin(TAU * s / sides)) * r)
                      for s in range(sides)])
    for i in range(len(rings) - 1):
        for s in range(sides):
            t = (s + 1) % sides
            bm.faces.new((rings[i][t], rings[i][s], rings[i + 1][s], rings[i + 1][t])).material_index = mat_index
    if caps:
        bm.faces.new(rings[0]).material_index = mat_index
        bm.faces.new(rings[-1][::-1]).material_index = mat_index


def blob(name, bm, voxel, mats, smooth=8, keep=0.5):
    """Melts overlapping lumps into one skin, the way clay would."""
    obj = finish(name, bm, mats)
    remesh = obj.modifiers.new("remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    remesh.use_smooth_shade = True
    soft = obj.modifiers.new("smooth", "SMOOTH")
    soft.factor = 0.6
    soft.iterations = smooth
    if keep < 1.0:
        fewer = obj.modifiers.new("fewer", "DECIMATE")
        fewer.ratio = keep
    return bake(obj, angle=180.0)


def spline(points, x):
    """Catmull-Rom through (x, y) points with rising x."""
    if x <= points[0][0]:
        return points[0][1]
    if x >= points[-1][0]:
        return points[-1][1]
    i = max(j for j in range(len(points) - 1) if points[j][0] <= x)
    p0 = points[max(i - 1, 0)]
    p1, p2 = points[i], points[i + 1]
    p3 = points[min(i + 2, len(points) - 1)]
    t = (x - p1[0]) / (p2[0] - p1[0])
    m1 = (p2[1] - p0[1]) / max(p2[0] - p0[0], 1e-6) * (p2[0] - p1[0])
    m2 = (p3[1] - p1[1]) / max(p3[0] - p1[0], 1e-6) * (p2[0] - p1[0])
    t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * p1[1] + (t3 - 2 * t2 + t) * m1 + (-2 * t3 + 3 * t2) * p2[1] + (t3 - t2) * m2


def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def export(obj, name=None):
    name = name or obj.name
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
        export_colors=True, export_yup=True,
    )
    print("wrote %s: %d faces" % (name, len(obj.data.polygons)))
    # Each prop starts with a clean slate, so two can both have a "paint".
    used = list(obj.data.materials)
    bpy.data.objects.remove(obj)
    for m in used:
        bpy.data.materials.remove(m)
    global HOUSE_MATS
    HOUSE_MATS = None


# ------------------------------------------------------------------- junk

def soda_can():
    bm = bmesh.new()
    PAINT, METAL, LABEL = 0, 1, 2
    profile = [
        (0.0, -0.0545, METAL), (0.012, -0.0540, METAL), (0.021, -0.0565, METAL), (0.0245, -0.061, METAL),
        (0.027, -0.061, METAL), (0.0305, -0.055, METAL), (0.033, -0.047, PAINT), (0.033, -0.012, LABEL),
        (0.033, 0.014, PAINT), (0.033, 0.040, METAL), (0.0315, 0.049, METAL), (0.028, 0.0565, METAL),
        (0.0268, 0.0605, METAL), (0.0255, 0.061, METAL), (0.0246, 0.0575, METAL), (0.0, 0.0575, METAL),
    ]
    lathe(bm, profile, seg=40)
    # A ring pull lying on the lid.
    ball(bm, Vector((0.006, 0.0, 0.0583)), (0.011, 0.007, 0.0008), METAL, seg=12, rings=6)
    # Someone stepped on it, a little.
    dent = Vector((0.033, 0.0, 0.006))
    for v in bm.verts:
        near = (v.co - dent).length / 0.03
        if near < 1.0:
            v.co.x -= 0.008 * (1.0 - near * near) ** 2
    return finish("soda_can", bm, [
        mat("paint", (0.1, 0.5, 0.47), rough=0.3, metal=0.6),
        mat("metal", (0.72, 0.73, 0.74), rough=0.3, metal=0.9),
        mat("label", (0.9, 0.9, 0.86), rough=0.35, metal=0.4),
    ])


def paper_cup():
    bm = bmesh.new()
    PAINT, PAPER = 0, 1
    profile = [
        (0.0, -0.0415, PAPER), (0.0262, -0.0415, PAPER), (0.0266, -0.0475, PAPER), (0.028, -0.0475, PAINT),
        (0.0318, -0.022, PAPER), (0.0327, -0.016, PAINT), (0.0381, 0.02, PAPER), (0.0414, 0.0445, PAPER),
        (0.0432, 0.0452, PAPER), (0.044, 0.0468, PAPER), (0.0432, 0.0484, PAPER), (0.0416, 0.0482, PAPER),
        (0.0404, 0.045, PAPER), (0.0268, -0.038, PAPER), (0.0, -0.038, PAPER),
    ]
    lathe(bm, profile, seg=40)
    # Soft from the wet: no longer quite round.
    for v in bm.verts:
        lift = (v.co.z + 0.0475) / 0.095
        v.co.y *= 1.0 - 0.1 * lift
        v.co.x *= 1.0 + 0.04 * lift
    return finish("paper_cup", bm, [
        mat("paint", (0.75, 0.2, 0.17), rough=0.75),
        mat("paper", (0.86, 0.84, 0.78), rough=0.85),
    ])


def rubber_ball():
    bm = bmesh.new()
    made = bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=30, radius=1.0)
    for face in bm.faces:
        z = face.calc_center_median().z
        face.material_index = 1 if abs(z) < 0.16 else 0
    # A moulding groove either side of the stripe.
    for v in made["verts"]:
        if 0.13 < abs(v.co.z) < 0.2:
            v.co *= 0.988
    return finish("rubber_ball", bm, [
        mat("paint", (0.75, 0.1, 0.08), rough=0.4),
        mat("stripe", (0.9, 0.88, 0.8), rough=0.45),
    ], angle=60.0)


def rubber_duck():
    bm = bmesh.new()
    ball(bm, Vector((0, 0, 0)), (0.036, 0.048, 0.027))
    ball(bm, Vector((0, 0.004, 0.012)), (0.03, 0.036, 0.02))
    ball(bm, Vector((0, 0.03, 0.038)), (0.022, 0.022, 0.021))
    ball(bm, Vector((0, 0.022, 0.022)), (0.016, 0.016, 0.016))  # neck
    ball(bm, Vector((0, -0.044, 0.016)), (0.016, 0.02, 0.011), turn=Matrix.Rotation(math.radians(-35), 3, "X"))
    for side in (-1.0, 1.0):
        ball(bm, Vector((side * 0.031, -0.006, 0.008)), (0.009, 0.028, 0.015),
             turn=Matrix.Rotation(math.radians(-12), 3, "X"))
    body = blob("duck_body", bm, 0.0016, [mat("yellow", (0.93, 0.72, 0.08), rough=0.3)], smooth=6, keep=0.22)

    bm = bmesh.new()
    ball(bm, Vector((0, 0.053, 0.035)), (0.011, 0.012, 0.0045), 0, seg=16, rings=8)
    ball(bm, Vector((0, 0.051, 0.0315)), (0.009, 0.009, 0.003), 0, seg=16, rings=8)
    for side in (-1.0, 1.0):
        ball(bm, Vector((side * 0.0155, 0.0435, 0.0455)), (0.0042, 0.0042, 0.0042), 1, seg=12, rings=8)
        ball(bm, Vector((side * 0.0172, 0.0458, 0.0468)), (0.0016, 0.0016, 0.0016), 2, seg=8, rings=6)
    face = finish("duck_face", bm, [
        mat("beak", (0.9, 0.36, 0.06), rough=0.35),
        mat("eye", (0.02, 0.02, 0.02), rough=0.15),
        mat("glint", (0.95, 0.95, 0.95), rough=0.2),
    ])
    return join("rubber_duck", [body, face])


def frog():
    bm = bmesh.new()
    lean = Matrix.Rotation(math.radians(18), 3, "X")
    ball(bm, Vector((0, -0.004, 0.019)), (0.024, 0.033, 0.017), turn=lean)
    ball(bm, Vector((0, 0.022, 0.028)), (0.021, 0.019, 0.012), turn=lean)       # head
    ball(bm, Vector((0, 0.034, 0.025)), (0.014, 0.01, 0.007))                    # snout
    ball(bm, Vector((0, 0.012, 0.014)), (0.019, 0.02, 0.011))                    # throat
    for side in (-1.0, 1.0):
        ball(bm, Vector((side * 0.0125, 0.021, 0.038)), (0.0075, 0.0085, 0.007))      # brow
        # The back legs are separate pieces (frog_thigh, frog_shin,
        # frog_foot) so that the game can fold and kick them.
        ball(bm, Vector((side * 0.019, 0.02, 0.014)), (0.0055, 0.0065, 0.012),         # arm
             turn=Matrix.Rotation(math.radians(side * 22), 3, "Y"))
        ball(bm, Vector((side * 0.024, 0.027, 0.0028)), (0.007, 0.009, 0.0026),        # hand
             turn=Matrix.Rotation(math.radians(side * -30), 3, "Z"))
    skin = blob("frog_skin", bm, 0.0011, [mat("skin", (1, 1, 1), rough=0.22, vertex=True)], smooth=5, keep=0.2)

    green, dark, belly = (0.24, 0.33, 0.1), (0.1, 0.15, 0.05), (0.74, 0.72, 0.5)

    def frog_colour(p, n):
        blotch = noise.fractal(p * 130.0, 1.0, 2.0, 2) * 0.5 + 0.5
        top = mix(green, dark, smoothstep(0.5, 0.72, blotch) * 0.85)
        top = mix(top, (0.36, 0.42, 0.14), smoothstep(0.0, 1.0, n.z) * 0.3)
        under = smoothstep(0.1, -0.45, n.z) * smoothstep(0.03, 0.012, p.z + abs(p.x) * 0.25)
        return mix(top, belly, under)

    bm = bmesh.new()
    for side in (-1.0, 1.0):
        at = Vector((side * 0.0152, 0.0228, 0.0392))
        ball(bm, at, (0.0058, 0.0058, 0.0058), 0, seg=14, rings=10)
        ball(bm, at + Vector((side * 0.0028, 0.0012, 0.0006)), (0.0036, 0.0046, 0.0034), 1, seg=10, rings=8)
    eyes = finish("frog_eyes", bm, [
        mat("eye_gold", (0.78, 0.6, 0.12), rough=0.12),
        mat("eye_black", (0.01, 0.01, 0.01), rough=0.08),
    ])
    whole = join("frog", [skin, eyes])
    paint(whole, frog_colour)
    return whole


def frog_leg(name, length, thick, webbed=False):
    """One joint of a frog's back leg, lying along +Y from the joint it
    turns on. The foot is long toes with a web between them."""
    bm = bmesh.new()
    if webbed:
        ball(bm, Vector((0, length * 0.45, 0)), (thick * 0.55, length * 0.5, 0.0022))
        for spread in (-0.42, -0.14, 0.14, 0.42):
            tip = Vector((math.sin(spread) * length * 0.62, math.cos(spread) * length * 0.62, 0))
            ball(bm, tip, (0.0019, length * 0.42, 0.0019), turn=Matrix.Rotation(-spread, 3, "Z"))
            ball(bm, tip * 1.62, (0.0027, 0.0027, 0.0022))
        # The web.
        ball(bm, Vector((0, length * 0.62, 0)), (thick * 1.25, length * 0.3, 0.0011))
    else:
        ball(bm, Vector((0, length * 0.5, 0)), (thick * 0.8, length * 0.5 + thick * 0.5, thick * 0.8))
        ball(bm, Vector((0, length * 0.3, 0)), (thick, length * 0.3, thick * 0.95))
    skin = blob(name, bm, 0.0009, [mat("skin", (1, 1, 1), rough=0.22, vertex=True)], smooth=4, keep=0.25)
    green, dark, belly = (0.24, 0.33, 0.1), (0.1, 0.15, 0.05), (0.74, 0.72, 0.5)

    def leg_colour(p, n):
        # Frogs' back legs are barred with dark bands.
        band = smoothstep(0.35, 0.65, math.sin(p.y * 520.0) * 0.5 + 0.5)
        top = mix(green, dark, band * 0.7)
        return mix(top, belly, smoothstep(0.0, -0.6, n.z) * (0.6 if webbed else 1.0))

    paint(skin, leg_colour)
    return skin


# ------------------------------------------------------------------ rocks

def rock(name, seed, detail=4, shape=(1.15, 0.9, 0.75), chips=5):
    """A stone: a lump worn by water, then broken on a few faces."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1.0)
    shift = Vector((seed * 7.3, seed * 1.9, seed * 4.1))
    for v in bm.verts:
        d = v.co.normalized()
        lump = noise.fractal(d * 0.9 + shift, 1.0, 2.0, 3) * 0.3
        grain = noise.fractal(d * 5.0 + shift, 0.9, 2.0, 3) * 0.035
        v.co = d * (1.0 + lump + grain)
    for _ in range(chips):
        normal = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1))).normalized()
        cut = rng.uniform(0.72, 0.95)
        for v in bm.verts:
            over = v.co.dot(normal) - cut
            if over > 0.0:
                v.co -= normal * over * 0.92
    for v in bm.verts:
        v.co = Vector((v.co.x * shape[0], v.co.y * shape[1], max(v.co.z * shape[2], -0.52)))
    obj = finish(name, bm, [mat("stone", (1, 1, 1), rough=0.82, vertex=True)], angle=35.0)

    tone = rng.choice([(0.34, 0.33, 0.31), (0.42, 0.4, 0.36), (0.28, 0.29, 0.3), (0.4, 0.34, 0.29)])

    def stone_colour(p, n):
        cloud = noise.fractal(p * 1.7 + shift, 1.0, 2.0, 3) * 0.5 + 0.5
        fleck = noise.noise(p * 23.0 + shift)
        c = mix(tone, (tone[0] * 1.5, tone[1] * 1.45, tone[2] * 1.4), cloud * 0.6)
        c = mix(c, (0.12, 0.12, 0.12), smoothstep(0.35, 0.6, fleck) * 0.6)
        c = mix(c, (0.8, 0.78, 0.72), smoothstep(0.5, 0.75, -fleck) * 0.5)
        # Damp and dirt gather low down, moss on the sheltered top.
        c = mix(c, (0.1, 0.09, 0.08), smoothstep(-0.1, -0.5, p.z) * 0.6)
        return mix(c, (0.2, 0.26, 0.1), smoothstep(0.55, 0.8, cloud) * smoothstep(0.3, 0.9, n.z) * 0.5)

    paint(obj, stone_colour)
    return obj


# ------------------------------------------------------------------ wheels

def tyre_profile():
    """Half the cross-section of a tyre as (across, radius), on a unit wheel one unit wide."""
    half = [(0.0, 1.0)]
    for groove in (0.08, 0.24):
        half += [(groove - 0.03, 1.0), (groove - 0.02, 0.95), (groove + 0.02, 0.95), (groove + 0.03, 1.0)]
    half += [
        (0.37, 0.995), (0.43, 0.975), (0.475, 0.93), (0.497, 0.86), (0.5, 0.79), (0.488, 0.71),
        (0.455, 0.655), (0.42, 0.63), (0.38, 0.625), (0.36, 0.64),
    ]
    return half


def wheel(name, rim_colour, rim_rough, rim_metal, spokes=5, worn=0.0, seed=0, rim=True):
    """A car wheel, axle along X, radius 1 and width 1: scale it to size."""
    RUBBER, RIM, DARK = 0, 1, 2
    seg = 120
    half = tyre_profile()
    outline = [(-x, r) for x, r in reversed(half[1:])] + half
    bm = bmesh.new()
    if not rim:
        # A bare tyre: carry on round the inside of the carcass and close it.
        inside = [(0.4, 0.74), (0.43, 0.85), (0.37, 0.925), (0.0, 0.94)]
        outline += inside + [(-x, r) for x, r in reversed(inside[:-1])]
    rings, _ = lathe(bm, [(r, x, RUBBER) for x, r in outline], seg=seg, axis="X", wrap=not rim)
    # Tread blocks: slots across the outer ribs, staggered on the inner ones.
    for ring, (x, r) in zip(rings, outline):
        if r < 0.999 or abs(x) > 0.36:
            continue
        for step, v in enumerate(ring):
            phase = step if abs(x) > 0.2 else step + 2
            if phase % 4 == 0:
                centre = Vector((v.co.x, 0.0, 0.0))
                v.co = centre + (v.co - centre) * 0.955
    # The rim: a dished disc on each face with windows between the spokes.
    bead = 0.635
    for face_side in ((-1.0, 1.0) if rim else ()):
        disc = [(bead, 0.37), (bead - 0.02, 0.33), (0.6, 0.3), (0.52, 0.27), (0.24, 0.3), (0.2, 0.33),
                (0.12, 0.34), (0.1, 0.36), (0.0, 0.36)]
        disc_rings, faces = lathe(bm, [(r, face_side * x, RIM) for r, x in disc], seg=seg, axis="X")
        if face_side < 0.0:
            bmesh.ops.reverse_faces(bm, faces=faces)
        if spokes > 0:
            period = seg // spokes
            for ring, (r, x) in zip(disc_rings, disc):
                if not 0.23 < r < 0.56 or len(ring) == 1:
                    continue
                for step, v in enumerate(ring):
                    if 2 <= step % period <= period - 3:
                        v.co.x -= face_side * 0.09
            for face in faces:
                c = face.calc_center_median()
                radius = math.hypot(c.y, c.z)
                step = int((math.atan2(c.z, c.y) % TAU) / TAU * seg)
                if 0.24 < radius < 0.56 and 2 <= step % period <= period - 4:
                    face.material_index = DARK
    if rim:
        lathe(bm, [(bead, -0.37, RIM), (bead, 0.37, RIM)], seg=seg, axis="X")
    obj = finish(name, bm, [
        mat("rubber", (1, 1, 1), rough=0.85, vertex=True),
        mat("rim", rim_colour, rough=rim_rough, metal=rim_metal),
        mat("wheel_dark", (0.03, 0.03, 0.035), rough=0.7),
    ], angle=50.0, recalc=False)

    def rubber_colour(p, n):
        radius = math.hypot(p.y, p.z)
        c = (0.035, 0.035, 0.038)
        dust = noise.fractal(Vector((p.x * 3.0, p.y * 2.0, p.z * 2.0)) + Vector((seed, 0, 0)), 1.0, 2.0, 3) * 0.5 + 0.5
        c = mix(c, (0.2, 0.19, 0.17), smoothstep(0.985, 0.95, radius) * smoothstep(0.9, 0.95, radius) * 0.7)
        return mix(c, (0.24, 0.22, 0.19), dust * (0.12 + worn * 0.5))

    paint(obj, rubber_colour)
    return obj


# -------------------------------------------------------------------- car

def car_body():
    PAINT, GLASS, TRIM, LAMP, TAIL = 0, 1, 2, 3, 4
    top_line = [
        (-1.95, 0.78), (-1.9, 0.99), (-1.7, 1.3), (-1.35, 1.43), (-0.6, 1.47), (0.1, 1.45),
        (0.45, 1.36), (1.02, 0.97), (1.5, 0.9), (1.82, 0.8), (1.95, 0.66),
    ]
    belt_line = [(-1.95, 0.8), (-1.5, 0.92), (0.0, 0.9), (1.0, 0.88), (1.95, 0.8)]

    def station(y):
        top = spline(top_line, y)
        bottom = 0.2 + 0.12 * smoothstep(1.65, 1.95, abs(y))
        w = 0.85 - 0.2 * smoothstep(1.55, 1.95, abs(y)) ** 2
        crown = 0.035
        belt = min(spline(belt_line, y), top - 0.07)
        edge = top - crown
        tumble = min(0.2, (edge - belt) * 0.42)
        half = [
            (0.0, bottom), (w * 0.55, bottom), (w - 0.07, bottom), (w - 0.012, bottom + 0.07),
            (w, bottom + 0.22), (w, bottom + 0.42), (w - 0.012, belt - 0.05), (w - 0.035, belt),
        ]
        for k in (0.08, 0.3, 0.5, 0.7, 0.92):
            half.append((w - 0.035 - tumble * (0.25 * (k > 0.05) + 0.75 * k), belt + k * (edge - belt)))
        roof = w - 0.035 - tumble - 0.03
        half += [(roof, edge + crown * 0.55), (roof * 0.62, top - 0.006), (roof * 0.3, top), (0.0, top)]
        return half

    ys = [-1.95 + 3.9 * i / 90 for i in range(91)]
    bm = bmesh.new()
    rings = []
    shapes = []
    for y in ys:
        half = station(y)
        loop = half + [(-x, z) for x, z in reversed(half[1:-1])]
        rings.append([bm.verts.new((x, y, z)) for x, z in loop])
        shapes.append(half)
    count = len(rings[0])
    half_count = len(shapes[0])

    def what(i, j, centre):
        x, y, z = abs(centre.x), centre.y, centre.z
        k = j if j < half_count - 1 else count - 1 - j
        half = shapes[i]
        belt, edge = half[7][1], half[12][1]
        cabin = edge - belt > 0.33
        if z < 0.37 or k <= 2:
            return TRIM
        if 8 <= k <= 11 and cabin and -1.52 < y < 0.36:
            if -1.2 < y < -1.1 or -0.37 < y < -0.29:
                return TRIM
            return GLASS
        if k >= 13 and 0.5 < y < 0.96:
            return GLASS
        if k >= 13 and -1.86 < y < -1.72:
            return GLASS
        return PAINT

    for i in range(len(rings) - 1):
        for j in range(count):
            k = (j + 1) % count
            face = bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            face.material_index = what(i, j, face.calc_center_median())
    # Round the nose and the tail off and close them.
    for ring, toward, paint_index in ((rings[0], -1.0, PAINT), (rings[-1], 1.0, PAINT)):
        middle = sum((v.co for v in ring), Vector()) / count
        last = ring
        for inset, out in ((0.9, 0.03), (0.62, 0.045)):
            nxt = [bm.verts.new(middle + (v.co - middle) * inset + Vector((0, toward * out, 0))) for v in ring]
            for j in range(count):
                k = (j + 1) % count
                face = bm.faces.new((last[j], last[k], nxt[k], nxt[j]))
                low = face.calc_center_median().z < 0.4
                face.material_index = TRIM if low else paint_index
            last = nxt
        hub = bm.verts.new(sum((v.co for v in last), Vector()) / count + Vector((0, toward * 0.008, 0)))
        for j in range(count):
            k = (j + 1) % count
            bm.faces.new((last[j], last[k], hub)).material_index = paint_index
    mats = [
        mat("paint", (0.45, 0.08, 0.07), rough=0.25, metal=0.3),
        mat("glass", (0.05, 0.07, 0.08), rough=0.05, metal=0.6),
        mat("trim", (0.04, 0.04, 0.045), rough=0.6),
        mat("lamp", (1.0, 0.96, 0.8), rough=0.2, emit=2.0),
        mat("tail", (0.6, 0.04, 0.03), rough=0.25, emit=0.4),
    ]
    body = finish("car_body", bm, mats)
    soft = body.modifiers.new("soft", "SUBSURF")
    soft.levels = 1
    bake(body)

    # Wheel arches cut in from each side.
    cut = bmesh.new()
    for y in (-1.25, 1.25):
        for side in (-1.0, 1.0):
            lathe(cut, [(0.0, 0.0), (0.39, 0.0), (0.39, 0.42), (0.0, 0.42)], seg=40, mat_index=TRIM, axis="X",
                  at=Vector((side * 0.52 if side > 0 else -0.94, y, 0.31)))
    cutter = finish("cutter", cut, mats)
    carve = body.modifiers.new("arches", "BOOLEAN")
    carve.operation = "DIFFERENCE"
    carve.solver = "EXACT"
    carve.object = cutter
    bake(body, angle=35.0)
    bpy.data.objects.remove(cutter)

    # Door mirrors.
    bm = bmesh.new()
    for side in (-1.0, 1.0):
        ball(bm, Vector((side * 0.9, 0.5, 0.98)), (0.07, 0.045, 0.05), 0, seg=12, rings=8)
        tube(bm, [(side * 0.8, 0.52, 0.95), (side * 0.88, 0.5, 0.97)], 0.02, sides=6, mat_index=1)
    # Lamps set into the corners, a grille and the number plates.
    for side in (-1.0, 1.0):
        ball(bm, Vector((side * 0.56, 1.845, 0.7)), (0.2, 0.11, 0.07), 2, seg=20, rings=10,
             turn=Matrix.Rotation(math.radians(side * -14), 3, "Z"))
        ball(bm, Vector((side * 0.5, -1.915, 0.68)), (0.15, 0.075, 0.06), 3, seg=20, rings=10,
             turn=Matrix.Rotation(math.radians(side * 12), 3, "Z"))
    ball(bm, Vector((0.0, 1.9, 0.5)), (0.5, 0.08, 0.075), 1, seg=20, rings=10)
    box(bm, (-0.22, 1.975, 0.36), (0.22, 1.99, 0.46), 4)
    box(bm, (-0.22, -1.985, 0.55), (0.22, -1.97, 0.65), 4)
    mirrors = finish("mirrors", bm, [mats[PAINT], mats[TRIM], mats[LAMP], mats[TAIL],
                                     mat("plate", (0.85, 0.85, 0.8), rough=0.5)])
    return join("car_body", [body, mirrors])


# ----------------------------------------------------------------- street

def hydrant():
    RED, CAP = 0, 1
    bm = bmesh.new()
    barrel = [
        (0.0, 0.0), (0.118, 0.0), (0.118, 0.022), (0.092, 0.026), (0.08, 0.04), (0.078, 0.115),
        (0.104, 0.118), (0.104, 0.142), (0.086, 0.146), (0.084, 0.3), (0.088, 0.44), (0.106, 0.444),
        (0.106, 0.468), (0.094, 0.474), (0.088, 0.51), (0.07, 0.552), (0.044, 0.578), (0.03, 0.586),
        (0.03, 0.596), (0.0, 0.596),
    ]
    lathe(bm, barrel, seg=36, mat_index=RED)
    lathe(bm, [(0.0, 0.59), (0.021, 0.59), (0.019, 0.64), (0.0, 0.64)], seg=5, mat_index=CAP)
    # Bolts round the flanges.
    for height, radius, count in ((0.022, 0.104, 8), (0.142, 0.094, 6), (0.468, 0.097, 6)):
        for step in range(count):
            a = TAU * (step + 0.5) / count
            lathe(bm, [(0.0, 0.0), (0.009, 0.0), (0.009, 0.009), (0.0, 0.009)], seg=6, mat_index=RED,
                  at=Vector((radius * math.cos(a), radius * math.sin(a), height)))

    def nozzle(direction, reach, radius):
        turn = Vector((1, 0, 0)).rotation_difference(Vector(direction)).to_matrix()
        r = radius
        shape = [
            (r * 0.95, 0.06), (r * 0.95, reach - 0.035), (r * 1.2, reach - 0.035), (r * 1.2, reach - 0.008),
            (r * 1.05, reach), (r * 0.5, reach + 0.002), (0.0, reach + 0.002),
        ]
        lathe(bm, [(a, b, RED if i < 1 else CAP) for i, (a, b) in enumerate(shape)], seg=8 if False else 24,
              axis="X", turn=turn, at=Vector((0, 0, 0.42)))
        lathe(bm, [(0.0, reach), (r * 0.42, reach), (r * 0.36, reach + 0.022), (0.0, reach + 0.022)], seg=5,
              mat_index=CAP, axis="X", turn=turn, at=Vector((0, 0, 0.42)))

    nozzle((1, 0, 0), 0.142, 0.05)
    nozzle((0, 1, 0), 0.128, 0.036)
    nozzle((0, -1, 0), 0.128, 0.036)
    return finish("hydrant", bm, [
        mat("red", (0.48, 0.06, 0.04), rough=0.5),
        mat("cap", (0.6, 0.58, 0.52), rough=0.45, metal=0.5),
    ], angle=30.0)


def lamp_post():
    STEEL, LENS = 0, 1
    bm = bmesh.new()
    box(bm, (-0.16, -0.16, 0.0), (0.16, 0.16, 0.025), STEEL)
    for x in (-0.12, 0.12):
        for y in (-0.12, 0.12):
            lathe(bm, [(0.0, 0.025), (0.018, 0.025), (0.018, 0.045), (0.0, 0.045)], seg=6, mat_index=STEEL,
                  at=Vector((x, y, 0.0)))
    pole = [(0.0, 0.02), (0.1, 0.02), (0.1, 0.9), (0.085, 0.96), (0.075, 1.0), (0.045, 5.55), (0.04, 5.6), (0.0, 5.6)]
    lathe(bm, pole, seg=16, mat_index=STEEL)
    box(bm, (-0.05, -0.104, 0.35), (0.05, -0.096, 0.7), STEEL)   # the access door
    # The arm sweeps up and out over the gutter.
    points, radii = [], []
    for step in range(15):
        t = step / 14.0
        a, b, c = Vector((0.0, 0.0, 5.25)), Vector((0.25, 0.0, 6.15)), Vector((1.92, 0.0, 5.98))
        points.append(a * (1 - t) ** 2 + b * 2 * t * (1 - t) + c * t * t)
        radii.append(0.036 - 0.008 * t)
    tube(bm, points, radii, sides=10, mat_index=STEEL)
    # A cobra-head lantern with its glass underneath.
    ball(bm, Vector((2.2, 0.0, 5.975)), (0.34, 0.125, 0.06), STEEL, seg=20, rings=10)
    ball(bm, Vector((2.26, 0.0, 5.94)), (0.2, 0.095, 0.045), LENS, seg=16, rings=8)
    return finish("lamp_post", bm, [
        mat("steel", (0.3, 0.33, 0.32), rough=0.55, metal=0.6),
        mat("lens", (0.85, 0.86, 0.8), rough=0.2),
    ])


def leaf_blade(bm, base, direction, length, width, lean, mat_index, droop=0.25):
    """A long leaf from `base`, growing out along `direction` and up."""
    direction = Vector(direction).normalized()
    side = Vector((0, 0, 1)).cross(direction).normalized()
    rows = []
    steps = 6
    for step in range(steps + 1):
        t = step / steps
        out = math.sin(lean) * t - droop * t * t
        up = math.cos(lean) * t
        mid = Vector(base) + (direction * out + Vector((0, 0, 1)) * up) * length
        half = width * 0.5 * math.sin(math.pi * (0.08 + 0.92 * t) ** 0.8) * (1.0 - 0.3 * t)
        fold = Vector((0, 0, 1)) * half * 0.35
        rows.append((bm.verts.new(mid - side * half + fold), bm.verts.new(mid), bm.verts.new(mid + side * half + fold)))
    for a, b in zip(rows, rows[1:]):
        bm.faces.new((a[0], a[1], b[1], b[0])).material_index = mat_index
        bm.faces.new((a[1], a[2], b[2], b[1])).material_index = mat_index


def daisy():
    GREEN, PETAL, HEART = 0, 1, 2
    bm = bmesh.new()
    stem = [Vector((0.006 * math.sin(t * 2.2), 0.004 * t, 0.2 * t)) for t in [i / 8 for i in range(9)]]
    tube(bm, stem, [0.0022 - 0.0008 * i / 8 for i in range(9)], sides=6, mat_index=GREEN, caps=False)
    for turn, low in ((0.3, 0.02), (2.5, 0.05), (4.4, 0.03)):
        leaf_blade(bm, (0, 0, low), (math.cos(turn), math.sin(turn), 0), 0.09, 0.022, 0.7, GREEN)
    head = stem[-1]
    tilt = Matrix.Rotation(math.radians(20), 3, "X")
    for step in range(14):
        a = TAU * step / 14
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-math.sin(a), math.cos(a), 0))
        rows = []
        for t in (0.0, 0.35, 0.7, 1.0):
            half = 0.0048 * math.sin(math.pi * (0.2 + 0.75 * t))
            lift = 0.004 * t - 0.007 * t * t + (0.0012 if step % 2 else 0.0)
            mid = out * (0.006 + 0.026 * t) + Vector((0, 0, lift))
            rows.append((bm.verts.new(head + tilt @ (mid - side * half)), bm.verts.new(head + tilt @ (mid + side * half))))
        for p, q in zip(rows, rows[1:]):
            bm.faces.new((p[0], p[1], q[1], q[0])).material_index = PETAL
    lathe(bm, [(0.0085, 0.0), (0.0075, 0.0035), (0.004, 0.0055), (0.0, 0.006)], seg=12, mat_index=HEART,
          turn=tilt, at=head)
    lathe(bm, [(0.0, -0.004), (0.006, -0.002), (0.0085, 0.0)], seg=12, mat_index=GREEN, turn=tilt, at=head)
    return finish("daisy", bm, flower_mats(), recalc=False)


def tulip():
    GREEN, PETAL = 0, 1
    bm = bmesh.new()
    stem = [Vector((0.004 * math.sin(t * 2.0), 0.0, 0.2 * t)) for t in [i / 8 for i in range(9)]]
    tube(bm, stem, 0.0028, sides=6, mat_index=GREEN, caps=False)
    for turn in (0.6, 3.5):
        leaf_blade(bm, (0, 0, 0.005), (math.cos(turn), math.sin(turn), 0), 0.17, 0.03, 0.42, GREEN, droop=0.12)
    head = stem[-1]
    for step in range(6):
        a = TAU * step / 6 + (0.5 if step % 2 else 0.0) * 0.0
        inner = step % 2 == 1
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-math.sin(a), math.cos(a), 0))
        rows = []
        for i in range(7):
            t = i / 6
            radius = (0.017 if not inner else 0.0145) * math.sin(math.pi * (0.12 + 0.6 * t)) + 0.002
            half = 0.014 * math.sin(math.pi * (0.1 + 0.86 * t) ** 0.9)
            mid = head + out * radius + Vector((0, 0, 0.05 * t - 0.002))
            wrap = out * (-half * half * 22.0)
            rows.append((bm.verts.new(mid - side * half + wrap), bm.verts.new(mid), bm.verts.new(mid + side * half + wrap)))
        for p, q in zip(rows, rows[1:]):
            bm.faces.new((p[0], p[1], q[1], q[0])).material_index = PETAL
            bm.faces.new((p[1], p[2], q[2], q[1])).material_index = PETAL
    return finish("tulip", bm, flower_mats()[:2], recalc=False)


def flower_mats():
    return [
        mat("green", (0.16, 0.33, 0.1), rough=0.6, two_sided=True),
        mat("petal", (0.95, 0.95, 0.92), rough=0.7, two_sided=True),
        mat("heart", (0.85, 0.62, 0.08), rough=0.9),
    ]


def grass_tuft():
    bm = bmesh.new()
    rng = random.Random(4)
    for blade in range(16):
        a = rng.uniform(0, TAU)
        base = (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0.0)
        leaf_blade(bm, base, (math.cos(a), math.sin(a), 0), rng.uniform(0.05, 0.11), 0.006,
                   rng.uniform(0.15, 0.7), 0, droop=rng.uniform(0.1, 0.5))
    return finish("grass_tuft", bm, [mat("grass", (0.17, 0.3, 0.09), rough=0.75, two_sided=True)], recalc=False)


# ----------------------------------------------------------------- houses

HOUSE_MATS = None
WALL, TRIM_W, ROOF, GLASS_H, GLASS_LIT, DOOR, STONE = range(7)


def house_mats():
    global HOUSE_MATS
    if HOUSE_MATS is None:
        HOUSE_MATS = [
            mat("paint", (0.68, 0.66, 0.6), rough=0.85, two_sided=True),
            mat("trim", (0.82, 0.82, 0.78), rough=0.7),
            mat("roof", (0.17, 0.16, 0.17), rough=0.9),
            mat("glass", (0.08, 0.1, 0.12), rough=0.1, metal=0.5),
            mat("glass_lit", (1.0, 0.82, 0.5), rough=0.3, emit=1.5),
            mat("door", (0.25, 0.12, 0.09), rough=0.5),
            mat("stone", (0.4, 0.39, 0.37), rough=0.9),
        ]
    return HOUSE_MATS


def siding(bm, x0, x1, y, z0, z1, facing):
    """Clapboards on a wall in the XZ plane: each board leans out at its foot."""
    board = 0.16
    z = z0
    while z < z1 - 1e-4:
        top = min(z + board, z1)
        a = bm.verts.new((x0, y + facing * 0.022, z))
        b = bm.verts.new((x1, y + facing * 0.022, z))
        c = bm.verts.new((x1, y, top))
        d = bm.verts.new((x0, y, top))
        bm.faces.new((a, b, c, d) if facing < 0 else (b, a, d, c)).material_index = WALL
        if z > z0:
            e = bm.verts.new((x0, y, z))
            f = bm.verts.new((x1, y, z))
            bm.faces.new((e, f, b, a) if facing < 0 else (f, e, a, b)).material_index = WALL
        z = top


def window(bm, x, z, w, h, y, facing, lit=False):
    """A sash window on a wall in the XZ plane that faces `facing` along Y."""
    out = facing
    f = 0.07
    box(bm, (x - w / 2 - f, y + out * 0.0 - 0.0, z - f), (x + w / 2 + f, y + out * 0.05, z + h + f), TRIM_W)
    box(bm, (x - w / 2, y + out * 0.05, z), (x + w / 2, y + out * 0.056, z + h), GLASS_LIT if lit else GLASS_H)
    box(bm, (x - w / 2, y + out * 0.05, z + h / 2 - 0.02), (x + w / 2, y + out * 0.066, z + h / 2 + 0.02), TRIM_W)
    box(bm, (x - 0.015, y + out * 0.05, z), (x + 0.015, y + out * 0.064, z + h), TRIM_W)
    box(bm, (x - w / 2 - f - 0.03, y, z - f - 0.04), (x + w / 2 + f + 0.03, y + out * 0.09, z - f), TRIM_W)


def side_window(bm, y, z, w, h, x, facing, lit=False):
    f = 0.07
    box(bm, (x, y - w / 2 - f, z - f), (x + facing * 0.05, y + w / 2 + f, z + h + f), TRIM_W)
    box(bm, (x + facing * 0.05, y - w / 2, z), (x + facing * 0.056, y + w / 2, z + h), GLASS_LIT if lit else GLASS_H)
    box(bm, (x + facing * 0.05, y - w / 2, z + h / 2 - 0.02), (x + facing * 0.066, y + w / 2, z + h / 2 + 0.02), TRIM_W)


def door(bm, x, z, y, facing):
    out = facing
    box(bm, (x - 0.55, y, z), (x + 0.55, y + out * 0.05, z + 2.15), TRIM_W)
    box(bm, (x - 0.45, y + out * 0.05, z), (x + 0.45, y + out * 0.07, z + 2.05), DOOR)
    box(bm, (x - 0.3, y + out * 0.07, z + 1.35), (x + 0.3, y + out * 0.078, z + 1.85), GLASS_H)
    ball(bm, Vector((x + 0.36, y + out * 0.1, z + 1.0)), (0.03, 0.03, 0.03), TRIM_W, seg=8, rings=6)


def gable_roof(bm, x0, x1, y0, y1, z, rise, along="X", over=0.35, thick=0.09):
    """A pitched roof over a box, its ridge along X or along Y, with eaves."""
    if along == "X":
        mid = (y0 + y1) / 2
        run = (y1 - y0) / 2 + over
        slope = rise / ((y1 - y0) / 2)
        low = z - over * slope
        pts = [(y0 - over, low), (mid, z + rise), (y1 + over, low)]
        top = [(p[0], p[1] + thick) for p in pts]
        for x_from, x_to in ((x0 - over, x1 + over),):
            a = [bm.verts.new((x_from, p[0], p[1])) for p in pts + top[::-1]]
            b = [bm.verts.new((x_to, p[0], p[1])) for p in pts + top[::-1]]
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new((a[i], a[j], b[j], b[i])).material_index = ROOF if i >= 3 else TRIM_W
            bm.faces.new(a).material_index = TRIM_W
            bm.faces.new(b[::-1]).material_index = TRIM_W
        # The triangles of wall under the ridge at each end.
        for x in (x0, x1):
            bm.faces.new((bm.verts.new((x, y0, z)), bm.verts.new((x, y1, z)), bm.verts.new((x, mid, z + rise)))
                         ).material_index = WALL
    else:
        mid = (x0 + x1) / 2
        slope = rise / ((x1 - x0) / 2)
        low = z - over * slope
        pts = [(x0 - over, low), (mid, z + rise), (x1 + over, low)]
        top = [(p[0], p[1] + thick) for p in pts]
        a = [bm.verts.new((p[0], y0 - over, p[1])) for p in pts + top[::-1]]
        b = [bm.verts.new((p[0], y1 + over, p[1])) for p in pts + top[::-1]]
        n = len(a)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i])).material_index = ROOF if i >= 3 else TRIM_W
        bm.faces.new(a).material_index = TRIM_W
        bm.faces.new(b[::-1]).material_index = TRIM_W
        for y in (y0, y1):
            bm.faces.new((bm.verts.new((x0, y, z)), bm.verts.new((x1, y, z)), bm.verts.new((mid, y, z + rise)))
                         ).material_index = WALL


def walls(bm, x0, x1, y0, y1, z0, z1):
    """Four clapboard walls, corner boards and a footing."""
    siding(bm, x0, x1, y0, z0, z1, -1.0)
    siding(bm, x0, x1, y1, z0, z1, 1.0)
    box(bm, (x0, y0 + 0.03, z0), (x1, y1 - 0.03, z1), WALL)
    for x in (x0, x1):
        for y in (y0, y1):
            box(bm, (x - 0.07, y - 0.07, z0), (x + 0.07, y + 0.07, z1), TRIM_W)
    box(bm, (x0 - 0.05, y0 - 0.05, z0 - 0.6), (x1 + 0.05, y1 + 0.05, z0), STONE)


def steps(bm, x, y, z, count=3, facing=-1.0):
    for step in range(count):
        box(bm, (x - 0.8, y + facing * 0.3 * (step + 1), z - 0.6),
            (x + 0.8, y + facing * 0.3 * step, z - 0.18 * step), STONE)


def house_bungalow():
    bm = bmesh.new()
    f = 0.4   # the floor stands this far above the ground
    walls(bm, -3.5, 3.5, -2.5, 2.5, f, f + 2.7)
    gable_roof(bm, -3.5, 3.5, -2.5, 2.5, f + 2.7, 1.5, "X")
    door(bm, -0.4, f, -2.5, -1.0)
    window(bm, -2.3, f + 0.9, 1.3, 1.3, -2.5, -1.0, lit=True)
    window(bm, 1.9, f + 0.9, 1.6, 1.3, -2.5, -1.0)
    side_window(bm, 0.0, f + 0.9, 1.1, 1.3, -3.5, -1.0)
    side_window(bm, 0.0, f + 0.9, 1.1, 1.3, 3.5, 1.0, lit=True)
    # A porch: a deck, two posts and its own little roof.
    box(bm, (-1.6, -4.0, f - 0.6), (0.8, -2.5, f), STONE)
    for x in (-1.5, 0.7):
        box(bm, (x - 0.06, -3.95, f), (x + 0.06, -3.83, f + 2.3), TRIM_W)
    gable_roof(bm, -1.6, 0.8, -4.0, -2.4, f + 2.3, 0.6, "Y", over=0.15)
    steps(bm, -0.4, -4.0, f)
    box(bm, (2.2, 0.2, f + 3.0), (2.8, 0.8, f + 4.9), STONE)
    return finish("house_a", bm, house_mats(), smooth=False)


def house_tall():
    bm = bmesh.new()
    f = 0.4
    walls(bm, -3.0, 3.0, -2.75, 2.75, f, f + 5.2)
    gable_roof(bm, -3.0, 3.0, -2.75, 2.75, f + 5.2, 2.0, "Y")
    door(bm, 1.5, f, -2.75, -1.0)
    window(bm, -1.2, f + 0.9, 1.7, 1.4, -2.75, -1.0)
    window(bm, -1.5, f + 3.4, 1.1, 1.3, -2.75, -1.0, lit=True)
    window(bm, 1.5, f + 3.4, 1.1, 1.3, -2.75, -1.0)
    window(bm, 0.0, f + 5.5, 0.7, 0.8, -2.75, -1.0)
    for level, lit in ((0.9, False), (3.4, True)):
        side_window(bm, -0.8, f + level, 1.0, 1.3, -3.0, -1.0, lit=lit)
        side_window(bm, 0.8, f + level, 1.0, 1.3, 3.0, 1.0)
    # A lean-to roof over the door.
    box(bm, (0.5, -3.9, f - 0.6), (2.5, -2.75, f), STONE)
    for x in (0.6, 2.4):
        box(bm, (x - 0.05, -3.85, f), (x + 0.05, -3.75, f + 2.3), TRIM_W)
    box(bm, (0.4, -4.0, f + 2.3), (2.6, -2.75, f + 2.42), ROOF)
    steps(bm, 1.5, -3.9, f)
    box(bm, (-2.6, 0.5, f + 5.4), (-2.0, 1.1, f + 7.6), STONE)
    return finish("house_b", bm, house_mats(), smooth=False)


def house_garage():
    bm = bmesh.new()
    f = 0.3
    walls(bm, -3.75, 1.2, -2.5, 2.5, f, f + 3.1)
    gable_roof(bm, -3.75, 1.2, -2.5, 2.5, f + 3.1, 1.9, "X")
    door(bm, 0.2, f, -2.5, -1.0)
    window(bm, -2.2, f + 0.9, 1.8, 1.3, -2.5, -1.0, lit=True)
    side_window(bm, 0.0, f + 0.9, 1.1, 1.3, -3.75, -1.0)
    # A dormer in the roof.
    box(bm, (-2.9, -2.3, f + 3.3), (-1.5, -0.6, f + 4.5), WALL)
    window(bm, -2.2, f + 3.5, 0.9, 0.8, -2.3, -1.0)
    gable_roof(bm, -2.9, -1.5, -2.3, -0.6, f + 4.5, 0.5, "Y", over=0.15)
    # The garage on the side, set a little lower.
    walls(bm, 1.2, 4.4, -2.2, 2.3, f - 0.3, f + 2.5)
    gable_roof(bm, 1.2, 4.4, -2.2, 2.3, f + 2.5, 1.0, "X", over=0.25)
    box(bm, (1.55, -2.26, f - 0.3), (4.05, -2.2, f + 1.95), TRIM_W)
    for row in range(4):
        box(bm, (1.65, -2.29, f - 0.25 + row * 0.54), (3.95, -2.26, f + 0.23 + row * 0.54), TRIM_W)
    steps(bm, 0.2, -2.5, f, count=2)
    box(bm, (-3.3, -0.3, f + 3.6), (-2.7, 0.3, f + 5.6), STONE)
    return finish("house_c", bm, house_mats(), smooth=False)


# ----------------------------------------------------------------- clouds

def cloud(name, seed, reach=(1.0, 0.7), heaps=5, tall=0.6, ragged=0.0):
    """A heap cloud about two units across with its flat base at z = 0: a
    bed of big soft lumps, towers of smaller ones piled on it, all melted
    into one skin and then puckered like a cauliflower. The game scales it
    up to the size of a house or a city block.

    Its colour is not a colour but how much daylight reaches each spot: red
    is how high up the cloud it is, green how open to the sky (deep creases
    between the billows are dark), blue how far out from the middle."""
    rng = random.Random(seed)
    bm = bmesh.new()
    lumps = []
    # The bed.
    for _ in range(heaps * 3):
        angle = rng.uniform(0.0, TAU)
        out = math.sqrt(rng.uniform(0.0, 1.0))
        size = rng.uniform(0.22, 0.36) * (1.0 - 0.35 * out)
        lumps.append((Vector((math.cos(angle) * out * reach[0], math.sin(angle) * out * reach[1], size * 0.55)), size))
    # The towers: each a stack of lumps that shrink and wander as they climb.
    for _ in range(heaps):
        angle = rng.uniform(0.0, TAU)
        out = math.sqrt(rng.uniform(0.0, 1.0)) * 0.65
        at = Vector((math.cos(angle) * out * reach[0], math.sin(angle) * out * reach[1], 0.22))
        size = rng.uniform(0.26, 0.38)
        height = tall * rng.uniform(0.55, 1.0)
        while at.z < height:
            lumps.append((at.copy(), size))
            for _ in range(3):
                side = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.6))).normalized()
                lumps.append((at + side * size * 0.75, size * rng.uniform(0.45, 0.7)))
            at += Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), size * rng.uniform(0.5, 0.75)))
            size *= rng.uniform(0.78, 0.95)
    for centre, size in lumps:
        ball(bm, centre, (size, size, size * 0.9), seg=12, rings=8)
    obj = blob(name, bm, 0.045, [mat("cloud", (1, 1, 1), rough=1.0, vertex=True)], smooth=3, keep=1.0)

    # Billows on the billows, and a base worn flat by the air it sits on.
    shift = Vector((seed * 3.1, seed * 5.7, seed * 1.3))
    mesh = obj.data
    top = max(v.co.z for v in mesh.vertices)
    for v in mesh.vertices:
        d = v.normal.copy()
        puff = noise.fractal(v.co * 3.2 + shift, 1.0, 2.0, 3) * 0.07
        # Rounded cells, like a cauliflower.
        knob = (0.5 - noise.voronoi(v.co * 5.0 + shift, distance_metric="DISTANCE", exponent=2.5)[0][0]) * 0.09
        wisp = noise.fractal(v.co * 9.0 + shift, 1.0, 2.0, 2) * 0.05 * ragged
        v.co += d * (puff + knob + wisp)
        if v.co.z < 0.1:
            v.co.z = 0.1 - (0.1 - v.co.z) * 0.25
    mesh.update()
    low = min(v.co.z for v in mesh.vertices)
    for v in mesh.vertices:
        v.co.z -= low

    # How open each spot is to the sky: lumps that stand out are lit, the
    # creases between them are not. A cheap stand-in is how much the skin
    # here bulges out past the average of its neighbours.
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bulge = []
    for v in bm.verts:
        ring = [e.other_vert(v).co for e in v.link_edges]
        middle = sum(ring, Vector()) / max(len(ring), 1)
        bulge.append((v.co - middle).dot(v.normal))
    # Spread it over a few rings so it reads as shading, not as grain.
    for _ in range(4):
        spread = list(bulge)
        for v in bm.verts:
            ring = [e.other_vert(v).index for e in v.link_edges]
            spread[v.index] = (bulge[v.index] + sum(bulge[i] for i in ring)) / (1 + len(ring))
        bulge = spread
    scale = max(max(bulge), -min(bulge), 1e-6)
    layer = bm.loops.layers.color.new("Col")
    top = max(v.co.z for v in bm.verts)
    for face in bm.faces:
        for loop in face.loops:
            v = loop.vert
            high = v.co.z / top
            open_sky = min(max(0.5 + 0.9 * bulge[v.index] / scale, 0.0), 1.0)
            out = min(math.hypot(v.co.x / reach[0], v.co.y / reach[1]) / 1.3, 1.0)
            # Stored so that the numbers arrive in the game unchanged: the
            # exporter takes what is here for a colour on a screen.
            loop[layer] = (*(screen(c) for c in (high, open_sky, out)), 1.0)
    bm.to_mesh(mesh)
    bm.free()
    mesh.color_attributes.render_color_index = 0
    mesh.color_attributes.active_color_index = 0
    return obj


# ------------------------------------------------- alleys and parks

def tinted(bm):
    """Gets a mesh ready to be coloured piece by piece as it is built."""
    return bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")


def tint(bm, verts, colour):
    """Colours every face these points belong to."""
    layer = tinted(bm)
    faces = set()
    for v in verts:
        faces.update(v.link_faces)
    for face in faces:
        for loop in face.loops:
            loop[layer] = (colour[0], colour[1], colour[2], 1.0)


def coloured(obj):
    obj.data.color_attributes.render_color_index = 0
    obj.data.color_attributes.active_color_index = 0
    return obj


def brick_wall():
    """Four metres of old brick wall, 2.4 m high, with a coping of stone.
    Every brick is its own piece a little proud of the mortar and its own
    shade of red, with the odd dark one and a stain of damp near the ground."""
    rng = random.Random(4)
    bm = bmesh.new()
    tinted(bm)
    long, high, thick = 4.0, 2.3, 0.22
    tint(bm, box(bm, (0.0, -thick / 2 + 0.006, 0.0), (long, thick / 2 - 0.006, high)), (0.5, 0.48, 0.44))
    brick, course = 0.225, 0.075
    rows = int(high / course)
    for row in range(rows):
        shift = (row % 2) * brick * 0.5
        start = -shift
        while start < long - 0.01:
            a, b = max(start + 0.006, 0.0), min(start + brick - 0.006, long)
            start += brick
            if b - a < 0.03:
                continue
            tone = rng.choice([(0.5, 0.22, 0.16), (0.46, 0.2, 0.15), (0.55, 0.27, 0.19), (0.42, 0.21, 0.17),
                               (0.52, 0.3, 0.22)])
            if rng.random() < 0.08:
                tone = (0.25, 0.16, 0.15)
            # Damp and dirt low down, soot and weather at the top.
            height = (row + 0.5) / rows
            dirty = 1.0 - 0.3 * smoothstep(0.25, 0.0, height) - 0.12 * smoothstep(0.85, 1.0, height)
            tone = tuple(c * dirty * rng.uniform(0.9, 1.08) for c in tone)
            z0, z1 = row * course + 0.005, (row + 1) * course - 0.005
            tint(bm, box(bm, (a, -thick / 2, z0), (b, thick / 2, z1)), tone)
    tint(bm, box(bm, (-0.01, -thick / 2 - 0.03, high), (long + 0.01, thick / 2 + 0.03, high + 0.07)), (0.58, 0.56, 0.5))
    tint(bm, box(bm, (-0.01, -thick / 2 - 0.01, high + 0.07), (long + 0.01, thick / 2 + 0.01, high + 0.1)), (0.52, 0.5, 0.45))
    return coloured(finish("brick_wall", bm, [mat("brick", (1, 1, 1), rough=0.92, vertex=True)], smooth=False))


def board_fence():
    """Two metres of board fence, 1.8 m high: weathered boards of uneven
    height nailed to two rails between posts, one board slipped."""
    rng = random.Random(9)
    bm = bmesh.new()
    tinted(bm)
    long, board = 2.0, 0.142
    count = int(long / board)
    for index in range(count):
        grey = rng.uniform(0.34, 0.5)
        tone = (grey * 1.12, grey * 0.98, grey * 0.8)
        top = 1.8 + rng.uniform(-0.03, 0.03)
        low = 0.04 + rng.uniform(0.0, 0.03)
        lean = 0.012 if index == 9 else 0.0
        verts = box(bm, (index * board + 0.004, -0.011, low), ((index + 1) * board - 0.004, 0.011, top))
        for v in verts:
            if v.co.z > 1.0:
                v.co.x += lean * 3
                # A dog-eared top.
                if abs(v.co.x - (index + 0.5) * board) > 0.03:
                    v.co.z -= 0.035
        tint(bm, verts, tone)
    for height in (0.45, 1.4):
        tint(bm, box(bm, (0.0, 0.011, height), (long, 0.055, height + 0.09)), (0.36, 0.32, 0.26))
    for at in (0.0, long):
        tint(bm, box(bm, (at - 0.05, 0.011, 0.0), (at + 0.05, 0.11, 1.74)), (0.33, 0.29, 0.24))
    return coloured(finish("board_fence", bm, [mat("wood", (1, 1, 1), rough=0.88, vertex=True)], smooth=False))


def wheelie_bin():
    """A wheeled rubbish bin, 1.05 m tall, lid a little open."""
    PAINT, DARK = 0, 1
    bm = bmesh.new()
    body = box(bm, (-0.24, -0.27, 0.06), (0.24, 0.27, 0.98), PAINT)
    for v in body:
        if v.co.z > 0.5:
            v.co.x *= 1.2
            v.co.y *= 1.16
    # A rim round the top, and the lid on it, hinged at the back.
    box(bm, (-0.31, -0.335, 0.94), (0.31, 0.335, 0.985), PAINT)
    lid = box(bm, (-0.32, -0.35, 0.99), (0.32, 0.33, 1.035), PAINT)
    for v in lid:
        v.co.z += (0.33 - v.co.y) * 0.05
    box(bm, (-0.32, -0.37, 0.985), (0.32, -0.345, 1.05), PAINT)
    for side in (-1, 1):
        lathe(bm, [(0.0, 0.0), (0.1, 0.0), (0.1, 0.045), (0.0, 0.045)], seg=16, mat_index=DARK, axis="X",
              at=Vector((side * 0.26 - (0.045 if side > 0 else 0.0), 0.25, 0.1)))
    tube(bm, [(-0.26, 0.25, 0.1), (0.26, 0.25, 0.1)], 0.012, sides=6, mat_index=DARK)
    tube(bm, [(-0.25, 0.34, 0.9), (-0.25, 0.4, 0.98), (0.25, 0.4, 0.98), (0.25, 0.34, 0.9)], 0.014, sides=6,
         mat_index=DARK)
    return finish("wheelie_bin", bm, [
        mat("paint", (0.16, 0.3, 0.2), rough=0.5),
        mat("dark", (0.05, 0.05, 0.055), rough=0.7),
    ], angle=35.0)


def tree(name, seed, tall=7.5, spread=2.6, trunk=0.19):
    """A street or park tree: a trunk that leans a little and forks into
    limbs, and a crown of leaves heaped on the ends of them. The crown is
    darker underneath and inside, lighter where it catches the sky."""
    rng = random.Random(seed)
    bark = bmesh.new()
    fork = tall * rng.uniform(0.3, 0.38)
    lean = Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0.0))
    top = Vector((lean.x, lean.y, fork))
    tube(bark, [(0, 0, -0.1), (lean.x * 0.2, lean.y * 0.2, fork * 0.3), top * 1.0],
         [trunk * 1.35, trunk, trunk * 0.82], sides=10)
    # Roots flaring at the foot.
    for step in range(5):
        a = TAU * (step + rng.uniform(0, 0.5)) / 5
        tube(bark, [(0, 0, 0.35), (math.cos(a) * trunk * 1.2, math.sin(a) * trunk * 1.2, 0.08),
                    (math.cos(a) * trunk * 2.4, math.sin(a) * trunk * 2.4, -0.08)],
             [trunk * 0.5, trunk * 0.45, trunk * 0.2], sides=6)
    ends = []
    limbs = rng.randint(3, 5)
    for step in range(limbs):
        a = TAU * (step + rng.uniform(-0.3, 0.3)) / limbs
        out = spread * rng.uniform(0.35, 0.7)
        rise = (tall - fork) * rng.uniform(0.35, 0.7)
        elbow = top + Vector((math.cos(a) * out * 0.45, math.sin(a) * out * 0.45, rise * 0.55))
        end = top + Vector((math.cos(a) * out, math.sin(a) * out, rise))
        tube(bark, [top - Vector((0, 0, 0.15)), elbow, end], [trunk * 0.6, trunk * 0.42, trunk * 0.18], sides=7)
        ends.append(end)
    trunk_obj = finish(name + "_bark", bark, [mat("bark", (1, 1, 1), rough=0.95, vertex=True)], angle=60.0)

    leaves = bmesh.new()
    heart = top + Vector((0, 0, (tall - fork) * 0.55))
    lumps = [(heart, spread * 0.62)]
    for end in ends:
        lumps.append((end, spread * rng.uniform(0.42, 0.6)))
        for _ in range(2):
            off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.9))).normalized()
            lumps.append((end + off * spread * 0.45, spread * rng.uniform(0.28, 0.42)))
    for _ in range(4):
        off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.2, 1.0))).normalized()
        lumps.append((heart + off * spread * 0.6, spread * rng.uniform(0.3, 0.45)))
    for centre, size in lumps:
        ball(leaves, centre, (size, size, size * 0.85), seg=10, rings=7)
    crown = blob(name + "_crown", leaves, spread * 0.085, [mat("leaves", (1, 1, 1), rough=0.8, vertex=True)],
                 smooth=2, keep=0.7)
    shift = Vector((seed * 2.3, seed * 4.1, seed * 0.7))
    for v in crown.data.vertices:
        clump = noise.fractal(v.co * 1.6 + shift, 1.0, 2.0, 3) * 0.22
        leafy = noise.fractal(v.co * 7.0 + shift, 1.0, 2.0, 2) * 0.07
        v.co += v.normal * (clump + leafy) * (spread / 2.6)
    crown.data.update()
    obj = join(name, [trunk_obj, crown])

    hue = rng.choice([(0.16, 0.36, 0.11), (0.2, 0.4, 0.1), (0.13, 0.31, 0.13)])

    def tree_colour(p, n):
        if p.z < fork + 0.4 or (Vector((p.x, p.y, 0)) - Vector((lean.x, lean.y, 0))).length < trunk * 2.6 and p.z < fork:
            grain = noise.fractal(Vector((p.x * 9.0, p.y * 9.0, p.z * 1.5)) + shift, 1.0, 2.0, 3)
            moss = smoothstep(0.9, 0.0, p.z) * 0.35
            return mix(mix((0.2, 0.16, 0.12), (0.34, 0.29, 0.23), grain * 0.5 + 0.5), (0.22, 0.3, 0.14), moss)
        up = n.z * 0.5 + 0.5
        deep = noise.fractal(p * 2.4 + shift, 1.0, 2.0, 3) * 0.5 + 0.5
        light = 0.45 + 0.65 * up * (0.6 + 0.4 * deep)
        tip = smoothstep(0.55, 0.9, noise.noise(p * 11.0 + shift) * 0.5 + 0.5)
        c = (hue[0] * light, hue[1] * light, hue[2] * light)
        return mix(c, (c[0] * 1.5 + 0.05, c[1] * 1.3 + 0.04, c[2] * 0.8), tip * 0.5)

    paint(obj, tree_colour)
    return obj


def hedge():
    """Three metres of clipped hedge, 1.2 m high: square, but only roughly."""
    rng = random.Random(6)
    bm = bmesh.new()
    for step in range(13):
        x = step * 0.25
        for z in (0.3, 0.72, 1.0):
            size = 0.3 if z < 0.9 else 0.24
            ball(bm, Vector((x + rng.uniform(-0.04, 0.04), rng.uniform(-0.05, 0.05), z)), (0.3, size + 0.08, size),
                 seg=8, rings=6)
    obj = blob("hedge", bm, 0.07, [mat("leaves", (1, 1, 1), rough=0.85, vertex=True)], smooth=2, keep=0.6)
    for v in obj.data.vertices:
        v.co += v.normal * (noise.fractal(v.co * 6.0, 1.0, 2.0, 3) * 0.05)
        v.co.z = max(v.co.z, 0.0)
    obj.data.update()

    def hedge_colour(p, n):
        light = 0.5 + 0.5 * (n.z * 0.5 + 0.5) * (0.6 + 0.4 * smoothstep(0.0, 1.0, p.z))
        fleck = smoothstep(0.5, 0.9, noise.noise(p * 14.0) * 0.5 + 0.5)
        c = (0.12 * light, 0.3 * light, 0.1 * light)
        return mix(c, (c[0] * 1.5 + 0.04, c[1] * 1.35 + 0.03, c[2]), fleck * 0.45)

    paint(obj, hedge_colour)
    return obj


def park_bench():
    """A park bench 1.6 m long: wooden slats on two iron ends."""
    WOOD, IRON = 0, 1
    bm = bmesh.new()
    for index in range(4):
        y = -0.2 + index * 0.115
        box(bm, (-0.8, y, 0.43), (0.8, y + 0.095, 0.465), WOOD)
    for index in range(3):
        z = 0.56 + index * 0.115
        lean = 0.26 + index * 0.028
        box(bm, (-0.8, lean, z), (0.8, lean + 0.03, z + 0.095), WOOD)
    for side in (-0.68, 0.68):
        box(bm, (side - 0.022, -0.2, 0.0), (side + 0.022, -0.15, 0.43), IRON)
        box(bm, (side - 0.022, 0.24, 0.0), (side + 0.022, 0.3, 0.9), IRON)
        box(bm, (side - 0.022, -0.2, 0.39), (side + 0.022, 0.3, 0.43), IRON)
        box(bm, (side - 0.03, -0.22, 0.62), (side + 0.03, 0.28, 0.655), IRON)
        box(bm, (side - 0.022, -0.2, 0.43), (side + 0.022, -0.16, 0.62), IRON)
    return finish("park_bench", bm, [
        mat("wood", (0.42, 0.27, 0.14), rough=0.7),
        mat("iron", (0.07, 0.09, 0.08), rough=0.55, metal=0.6),
    ], smooth=False)


# ------------------------------------------------------------------- main

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    # Every prop by name. Name some after the folder to build only those.
    props = {
        "soda_can": soda_can, "paper_cup": paper_cup, "rubber_ball": rubber_ball,
        "rubber_duck": rubber_duck, "frog": frog,
        "pebble": lambda: rock("pebble", 41, detail=2, shape=(0.5, 0.5, 0.5), chips=2),
        "old_tire": lambda: wheel("old_tire", (0.3, 0.17, 0.1), 0.85, 0.3, spokes=0, worn=1.0, seed=5, rim=False),
        "car_wheel": lambda: wheel("car_wheel", (0.62, 0.63, 0.65), 0.3, 0.85, spokes=5),
        "car_body": car_body, "hydrant": hydrant, "lamp_post": lamp_post,
        "daisy": daisy, "tulip": tulip, "grass_tuft": grass_tuft,
        "house_a": house_bungalow, "house_b": house_tall, "house_c": house_garage,
        # A fair-weather heap, a broad bank, a tower, and low ragged scud.
        "cloud_a": lambda: cloud("cloud_a", 3, reach=(0.9, 0.65), heaps=4, tall=0.75),
        "cloud_b": lambda: cloud("cloud_b", 8, reach=(1.25, 0.7), heaps=7, tall=0.7),
        "cloud_c": lambda: cloud("cloud_c", 14, reach=(0.85, 0.7), heaps=6, tall=1.25),
        "cloud_d": lambda: cloud("cloud_d", 21, reach=(1.3, 0.6), heaps=3, tall=0.45, ragged=1.0),
        # The back alley and the park.
        "frog_thigh": lambda: frog_leg("frog_thigh", 0.03, 0.0105),
        "frog_shin": lambda: frog_leg("frog_shin", 0.032, 0.0062),
        "frog_foot": lambda: frog_leg("frog_foot", 0.03, 0.0075, webbed=True),
        "brick_wall": brick_wall, "board_fence": board_fence, "wheelie_bin": wheelie_bin,
        "tree_a": lambda: tree("tree_a", 2), "tree_b": lambda: tree("tree_b", 7, tall=9.5, spread=3.3, trunk=0.26),
        "tree_c": lambda: tree("tree_c", 13, tall=5.5, spread=2.0, trunk=0.14),
        "hedge": hedge, "park_bench": park_bench,
    }
    for index, seed in enumerate((3, 11, 19, 27)):
        props["rock_%s" % "abcd"[index]] = lambda index=index, seed=seed: rock(
            "rock_%s" % "abcd"[index], seed, chips=3 + index * 2)
    wanted = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
    for name, build in props.items():
        if not wanted or name in wanted:
            export(build(), name)


main()
