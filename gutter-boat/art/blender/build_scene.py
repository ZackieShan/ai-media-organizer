"""Builds the gutter in Blender at true size, as a look study and as a model kit.

    blender -b --python build_scene.py -- <style> <picture.png> [--draft] [--save file.blend]
    blender -b --python build_scene.py -- <style> --export <folder>

Styles: diorama (soft, rounded, wet and glossy, shallow focus),
        lowpoly (flat facets, flat colour, everything sharp),
        story   (toon shading with ink outlines).

Everything is in metres. X runs across the street (curb face at 0, road
toward -X, sidewalk toward +X), Y runs downstream, Z is up.
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
STYLE = argv[0] if argv else "diorama"
OUT = argv[1] if len(argv) > 1 and not argv[1].startswith("--") else ""
DRAFT = "--draft" in argv
SAVE = argv[argv.index("--save") + 1] if "--save" in argv else ""
EXPORT = argv[argv.index("--export") + 1] if "--export" in argv else ""
SOFT = STYLE != "lowpoly"

random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---- true sizes ------------------------------------------------------------
CURB_HEIGHT = 0.15
PAN_WIDTH = 0.6
PAN_RISE = 0.05
WATER_DEPTH = 0.035
BOAT_LENGTH = 0.15
BOAT_BEAM = 0.065
BOAT_SIDE = 0.026


def hexc(code, alpha=1.0):
    """sRGB hex colour to Blender's linear colour."""
    code = code.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(code[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], alpha)


def bend(y):
    """The gutter curves gently toward the road as it runs away."""
    t = max(y - 1.5, 0.0)
    return -0.011 * t * t if t < 10.0 else -1.1 - 0.22 * (t - 10.0)


def ground(x):
    """Height of the street at an offset from the curb face."""
    if x <= -PAN_WIDTH:
        return PAN_RISE + 0.008 + 0.03 * (-x - PAN_WIDTH)
    if x <= 0.0:
        return PAN_RISE * (-x / PAN_WIDTH)
    if x <= 0.17:
        return CURB_HEIGHT
    if x <= 1.7:
        return CURB_HEIGHT + 0.002 + (x - 0.176) * 0.012
    return 0.2 + min((x - 1.7) * 0.07, 0.2)


def water_level(y):
    """The leaf dam at 2.1 m backs the water up behind it."""
    def step(a, b, v):
        t = min(max((v - a) / (b - a), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    return WATER_DEPTH + 0.014 * step(0.4, 2.0, y) * (1.0 - step(2.05, 2.4, y))


def place(x, y, z):
    return Vector((x + bend(y), y, z))


# ---- materials -------------------------------------------------------------
MATERIALS = {}


def material(name, color, rough=0.8, metallic=0.0, emit=0.0, bump=0.0, bump_scale=300.0,
        rough_vary=0.0, see_through=0.0):
    if name in MATERIALS:
        return MATERIALS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    col = hexc(color)
    mat.diffuse_color = col
    if STYLE == "story" and not emit and not see_through:
        toon = tree.nodes.new("ShaderNodeBsdfToon")
        toon.inputs["Color"].default_value = col
        toon.inputs["Size"].default_value = 0.62
        toon.inputs["Smooth"].default_value = 0.06
        flat = tree.nodes.new("ShaderNodeBsdfDiffuse")
        flat.inputs["Color"].default_value = col
        mix = tree.nodes.new("ShaderNodeMixShader")
        mix.inputs[0].default_value = 0.35
        tree.links.new(toon.outputs[0], mix.inputs[1])
        tree.links.new(flat.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], out.inputs[0])
    else:
        shader = tree.nodes.new("ShaderNodeBsdfPrincipled")
        shader.inputs["Base Color"].default_value = col
        shader.inputs["Metallic"].default_value = metallic
        shader.inputs["Roughness"].default_value = rough if STYLE == "diorama" else max(rough, 0.45)
        if emit:
            shader.inputs["Emission Color"].default_value = col
            shader.inputs["Emission Strength"].default_value = emit
        if STYLE == "diorama" and (bump or rough_vary):
            coords = tree.nodes.new("ShaderNodeTexCoord")
            if bump:
                grain = tree.nodes.new("ShaderNodeTexNoise")
                grain.inputs["Scale"].default_value = bump_scale
                grain.inputs["Detail"].default_value = 3.0
                tree.links.new(coords.outputs["Object"], grain.inputs["Vector"])
                bumps = tree.nodes.new("ShaderNodeBump")
                bumps.inputs["Strength"].default_value = bump
                bumps.inputs["Distance"].default_value = 0.002
                tree.links.new(grain.outputs["Fac"], bumps.inputs["Height"])
                tree.links.new(bumps.outputs[0], shader.inputs["Normal"])
            if rough_vary:
                patches = tree.nodes.new("ShaderNodeTexNoise")
                patches.inputs["Scale"].default_value = 5.0
                patches.inputs["Detail"].default_value = 4.0
                tree.links.new(coords.outputs["Object"], patches.inputs["Vector"])
                span = tree.nodes.new("ShaderNodeMapRange")
                span.inputs["From Min"].default_value = 0.35
                span.inputs["From Max"].default_value = 0.65
                span.inputs["To Min"].default_value = max(rough - rough_vary, 0.02)
                span.inputs["To Max"].default_value = min(rough + rough_vary, 1.0)
                tree.links.new(patches.outputs["Fac"], span.inputs["Value"])
                tree.links.new(span.outputs[0], shader.inputs["Roughness"])
        last = shader.outputs[0]
        if see_through:
            clear = tree.nodes.new("ShaderNodeBsdfTransparent")
            mix = tree.nodes.new("ShaderNodeMixShader")
            mix.inputs[0].default_value = see_through
            tree.links.new(last, mix.inputs[1])
            tree.links.new(clear.outputs[0], mix.inputs[2])
            last = mix.outputs[0]
        tree.links.new(last, out.inputs[0])
    MATERIALS[name] = mat
    return mat


def water_material():
    mat = bpy.data.materials.new("water")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    shader = tree.nodes.new("ShaderNodeBsdfPrincipled")
    if STYLE == "diorama":
        shader.inputs["Base Color"].default_value = hexc("#9fe3dc")
        shader.inputs["Roughness"].default_value = 0.03
        shader.inputs["IOR"].default_value = 1.33
        shader.inputs["Transmission Weight"].default_value = 0.6
    elif STYLE == "story":
        shader.inputs["Base Color"].default_value = hexc("#58c3cf")
        shader.inputs["Roughness"].default_value = 0.18
    else:
        shader.inputs["Base Color"].default_value = hexc("#3fb3c6")
        shader.inputs["Roughness"].default_value = 0.3
    # Let light through to the bed instead of casting a solid shadow.
    path = tree.nodes.new("ShaderNodeLightPath")
    clear = tree.nodes.new("ShaderNodeBsdfTransparent")
    clear.inputs["Color"].default_value = hexc("#a8e6e0")
    mix = tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(path.outputs["Is Shadow Ray"], mix.inputs[0])
    tree.links.new(shader.outputs[0], mix.inputs[1])
    tree.links.new(clear.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], out.inputs[0])
    return mat


# ---- mesh helpers ----------------------------------------------------------
def make(name, verts, faces, mat, bevel=0.0, solid=0.0, face_up=False, smooth=True, collection=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if face_up and sum(f.normal.z * f.calc_area() for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    (collection or scene.collection).objects.link(obj)
    if SOFT and smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.use_auto_smooth = True
        mesh.auto_smooth_angle = math.radians(38.0)
    if SOFT and bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(30.0)
    if solid:
        mod = obj.modifiers.new("solid", "SOLIDIFY")
        mod.thickness = solid
        mod.offset = 0.0
    return obj


def primitive(kind, **kw):
    """Vertices and faces of a bmesh primitive."""
    bm = bmesh.new()
    if kind == "cone":
        bmesh.ops.create_cone(bm, cap_ends=True, **kw)
    elif kind == "ico":
        bmesh.ops.create_icosphere(bm, **kw)
    elif kind == "cube":
        bmesh.ops.create_cube(bm, **kw)
    verts = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return verts, faces


class Pile:
    """Gathers many small pieces into one mesh."""

    def __init__(self):
        self.verts = []
        self.faces = []

    def add(self, verts, faces, matrix=None):
        base = len(self.verts)
        self.verts.extend((matrix @ Vector(v)) if matrix else Vector(v) for v in verts)
        self.faces.extend(tuple(base + i for i in f) for f in faces)

    def make(self, name, mat, **kw):
        return make(name, self.verts, self.faces, mat, **kw) if self.verts else None


def at(position, rotation=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
    scale = Vector(scale) if not isinstance(scale, (int, float)) else Vector((scale, scale, scale))
    return Matrix.LocRotScale(Vector(position), Euler(rotation), scale)


def extrude(name, profile, y0, y1, mat, step=0.25, closed=True, **kw):
    """Sweeps an (x, z) outline down the street, following the bend."""
    count = max(1, round((y1 - y0) / step))
    k = len(profile)
    verts = []
    faces = []
    for i in range(count + 1):
        y = y0 + (y1 - y0) * i / count
        verts.extend((x + bend(y), y, z) for (x, z) in profile)
    for i in range(count):
        for j in range(k if closed else k - 1):
            a = i * k + j
            b = i * k + (j + 1) % k
            faces.append((a, b, b + k, a + k))
    if closed:
        faces.append(tuple(range(k)))
        faces.append(tuple(count * k + j for j in reversed(range(k))))
    return verts, faces


def tube(points, radius, sides=6):
    verts = []
    faces = []
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side = ahead.cross(Vector((0.0, 0.0, 1.0)))
        side = side.normalized() if side.length > 0.001 else Vector((1.0, 0.0, 0.0))
        up = side.cross(ahead)
        taper = 1.0 - 0.4 * i / max(len(points) - 1, 1)
        for s in range(sides):
            angle = math.tau * s / sides
            verts.append(point + (side * math.cos(angle) + up * math.sin(angle)) * radius * taper)
    for i in range(len(points) - 1):
        for s in range(sides):
            a = i * sides + s
            b = i * sides + (s + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides)))
    faces.append(tuple((len(points) - 1) * sides + s for s in reversed(range(sides))))
    return verts, faces


# ---- the pieces ------------------------------------------------------------
def paper_boat_mesh():
    """A folded paper boat: pointed ends that ride up, and the peak in the middle."""
    half = BOAT_LENGTH * 0.5
    beam = BOAT_BEAM * 0.5
    side = BOAT_SIDE
    verts = [
        Vector((0.0, half, side * 1.55)), Vector((0.0, -half, side * 1.55)),          # 0 bow, 1 stern
        Vector((beam, 0.0, side)), Vector((-beam, 0.0, side)),                       # 2, 3 rim amidships
        Vector((0.0, half * 0.58, 0.0)), Vector((0.0, -half * 0.58, 0.0)),            # 4, 5 bottom ends
        Vector((beam * 0.5, 0.0, 0.0)), Vector((-beam * 0.5, 0.0, 0.0)),              # 6, 7 bottom sides
        Vector((0.0, half * 0.5, side * 0.3)), Vector((0.0, -half * 0.5, side * 0.3)),  # 8, 9 creases
        Vector((0.0, 0.0, side * 2.3)),                                              # 10 peak
        Vector((beam * 0.2, 0.0, side * 0.3)), Vector((-beam * 0.2, 0.0, side * 0.3)),  # 11, 12 foot of the peak
    ]
    faces = [
        (0, 2, 6, 4), (2, 1, 5, 6), (1, 3, 7, 5), (3, 0, 4, 7), (4, 6, 5, 7),   # outside
        (0, 8, 2), (2, 8, 11), (2, 11, 9), (2, 9, 1),                           # inside, one side
        (0, 3, 8), (3, 12, 8), (3, 9, 12), (3, 1, 9),                           # inside, the other
        (8, 10, 11), (11, 10, 9), (9, 10, 12), (12, 10, 8),                     # the peak
    ]
    return verts, faces


def leaf_mesh(length, width, curl, arch):
    verts = []
    faces = []
    stations = [0.0, 0.12, 0.3, 0.5, 0.7, 0.87, 1.0]
    for t in stations:
        w = width * 0.5 * (math.sin(math.pi * t) ** 0.7) * (1.0 - 0.3 * t) + 0.0015
        y = (t - 0.5) * length
        lift = arch * math.sin(math.pi * t)
        notch = 1.0 + (0.16 if stations.index(t) % 2 else -0.06)
        verts.append(Vector((-w * notch, y, lift + curl * w * 4.0)))
        verts.append(Vector((0.0, y, lift)))
        verts.append(Vector((w * notch, y, lift + curl * w * 4.0)))
    for i in range(len(stations) - 1):
        a = i * 3
        faces.append((a, a + 1, a + 4, a + 3))
        faces.append((a + 1, a + 2, a + 5, a + 4))
    return verts, faces


LEAF_COLORS = ["#f08a1c", "#f4b21b", "#d9471f", "#b5341c", "#f7cf3a", "#c98a2b", "#8a5a2a", "#e36a17"]


def scatter_leaves(spots, name):
    """spots: list of (position, rotation, size). One mesh per colour."""
    piles = {color: Pile() for color in LEAF_COLORS}
    for position, rotation, size in spots:
        verts, faces = leaf_mesh(size, size * random.uniform(0.5, 0.7),
            random.uniform(-0.08, 0.25), size * random.uniform(0.02, 0.16))
        piles[random.choice(LEAF_COLORS)].add(verts, faces, at(position, rotation))
    for color, pile in piles.items():
        pile.make(name + color, material("leaf" + color, color, rough=0.55), solid=0.0012 if SOFT else 0.0)


def soda_can(position, rotation):
    sides = 20 if SOFT else 8
    verts, faces = primitive("cone", segments=sides, radius1=0.033, radius2=0.033, depth=0.108)
    body = make("can_body", verts, faces, material("can_red", "#e23b2e", rough=0.25, metallic=0.6), bevel=0.002)
    verts, faces = primitive("cone", segments=sides, radius1=0.0285, radius2=0.0285, depth=0.122)
    ends = make("can_ends", verts, faces, material("can_silver", "#cfd6dc", rough=0.2, metallic=1.0), bevel=0.004)
    for obj in (body, ends):
        obj.matrix_world = at(position, rotation)
    return body, ends


def fire_hydrant(position):
    red = material("hydrant", "#e8452c", rough=0.35)
    sides = 16 if SOFT else 8
    pile = Pile()
    for radius, depth, z in ((0.11, 0.04, 0.02), (0.075, 0.42, 0.25), (0.095, 0.035, 0.46), (0.06, 0.07, 0.56)):
        verts, faces = primitive("cone", segments=sides, radius1=radius, radius2=radius * (0.55 if z > 0.5 else 1.0), depth=depth)
        pile.add(verts, faces, at((0.0, 0.0, z)))
    for turn in (0.0, math.pi * 0.5, math.pi):
        verts, faces = primitive("cone", segments=sides, radius1=0.04, radius2=0.04, depth=0.24)
        pile.add(verts, faces, at((0.0, 0.0, 0.33), (math.pi * 0.5, 0.0, turn)))
        if turn:
            break
    obj = pile.make("hydrant", red, bevel=0.006)
    obj.location = position
    return obj


def house(position, turn, wall, roof, lit):
    width, depth, height, rise = 6.5, 7.5, 3.2, 2.3
    verts, faces = primitive("cube", size=1.0)
    body = make("house", [Vector((v.x * width, v.y * depth, (v.z + 0.5) * height)) for v in verts], faces,
        material("wall" + wall, wall, rough=0.8), bevel=0.05)
    w, d = width * 0.56, depth * 0.56
    roof_verts = [(-w, -d, height), (w, -d, height), (w, d, height), (-w, d, height), (0.0, -d, height + rise), (0.0, d, height + rise)]
    roof_faces = [(0, 1, 4), (2, 3, 5), (1, 2, 5, 4), (3, 0, 4, 5), (0, 3, 2, 1)]
    top = make("roof", roof_verts, roof_faces, material("roof" + roof, roof, rough=0.7), bevel=0.05)
    panes = Pile()
    trim = Pile()
    cube = primitive("cube", size=1.0)
    for y in (-2.2, 0.4, 2.4):
        panes.add(*cube, at((-width * 0.5 - 0.01, y, 1.7), scale=(0.06, 1.0, 1.2)))
        trim.add(*cube, at((-width * 0.5 - 0.005, y, 1.7), scale=(0.05, 1.2, 1.4)))
    trim.add(*cube, at((-width * 0.5 - 0.005, -0.9, 1.05), scale=(0.08, 1.0, 2.1)))
    glass = panes.make("windows", material("window_lit", "#ffd27a", emit=4.0) if lit else material("window", "#5f7f9c", rough=0.15))
    frames = trim.make("trim", material("trim", "#f4efe2", rough=0.7))
    for obj in (body, top, glass, frames):
        obj.matrix_world = at(position, (0.0, 0.0, turn))


def tree(position, size, leaf):
    trunk = tube([Vector((0.0, 0.0, 0.0)), Vector((0.05, 0.0, size * 0.5)), Vector((0.0, 0.05, size))], size * 0.07, 7)
    make("trunk", trunk[0], trunk[1], material("bark", "#6b4a35", rough=0.9)).location = position
    crown = Pile()
    for _ in range(5):
        verts, faces = primitive("ico", subdivisions=3 if SOFT else 1, radius=size * random.uniform(0.38, 0.55))
        crown.add(verts, faces, at((random.uniform(-0.4, 0.4) * size, random.uniform(-0.4, 0.4) * size,
            size * random.uniform(1.0, 1.5)), scale=(1.0, 1.0, 0.8)))
    crown.make("crown", material("crown" + leaf, leaf, rough=0.8)).location = position


# ---- the kit, for the game ---------------------------------------------------
def export_kit(folder):
    paper = material("paper", "#f6f3ea", rough=0.7)
    kit = {
        "paper_boat": [make("paper_boat", *paper_boat_mesh(), paper, solid=0.0008)],
        "leaf": [make("leaf", *leaf_mesh(0.09, 0.055, 0.12, 0.008), material("leaf", LEAF_COLORS[0], rough=0.55), solid=0.0012)],
        "soda_can": list(soda_can((0.0, 0.0, 0.0), (0.0, 0.0, 0.0))),
        "hydrant": [fire_hydrant((0.0, 0.0, 0.0))],
        "curb_block": [make("curb_block", *extrude("c", [(0.0, -0.12), (0.0, 0.0), (0.025, CURB_HEIGHT), (0.17, CURB_HEIGHT + 0.002), (0.17, -0.12)], 0.0, 1.0, None, step=1.0),
            material("curb", "#c9c3b6", rough=0.75), bevel=0.012)],
    }
    for name, objects in kit.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.export_scene.gltf(filepath="%s/%s.glb" % (folder, name), use_selection=True, export_apply=True)
        print("exported", name)


if EXPORT:
    _bend = bend
    bend = lambda y: 0.0
    export_kit(EXPORT)
    sys.exit(0)

# ---- the street ------------------------------------------------------------
FAR = 46.0
concrete = [material("concrete%d" % i, c, rough=0.62, bump=0.25, rough_vary=0.2)
    for i, c in enumerate(("#cdc7ba", "#c3bdb1", "#d4cec2"))]
gap = 0.006
blocks = Pile()
y = -3.0
while y < FAR:
    blocks.add(*extrude("curb", [(0.0, -0.12), (0.0, 0.0), (0.025, CURB_HEIGHT), (0.17, CURB_HEIGHT + 0.002), (0.17, -0.12)],
        y + gap, y + 3.0, None))
    y += 3.0
blocks.make("curb", concrete[0], bevel=0.012)
for shade in range(3):
    slabs = Pile()
    y = -3.0 + 1.4 * shade
    while y < FAR:
        slabs.add(*extrude("walk", [(0.176, -0.12), (0.176, CURB_HEIGHT + 0.002), (1.7, CURB_HEIGHT + 0.02), (1.7, -0.12)],
            y + gap, y + 1.4, None))
        y += 4.2
    slabs.make("sidewalk%d" % shade, concrete[shade], bevel=0.007)
pans = Pile()
y = -3.0
while y < FAR:
    pans.add(*extrude("pan", [(-PAN_WIDTH, -0.12), (-PAN_WIDTH, PAN_RISE), (0.0, 0.0), (0.0, -0.12)], y + gap, y + 3.0, None))
    y += 3.0
pans.make("gutter_pan", material("pan", "#aaa69f", rough=0.4, bump=0.3, rough_vary=0.25), bevel=0.006)

road = [(-PAN_WIDTH - gap, -0.1)] + [(x, ground(x)) for x in (-PAN_WIDTH - gap, -0.8, -1.2, -2.0, -3.5, -6.0, -9.0, -14.0)]
make("asphalt", *extrude("road", road, -3.0, FAR, None, step=0.5, closed=False),
    material("asphalt", "#3b3946", rough=0.38, bump=0.6, bump_scale=420.0, rough_vary=0.3), face_up=True, bevel=0.006)
lawn = [(1.706, -0.1)] + [(x, ground(x)) for x in (1.706, 2.2, 3.0, 4.5, 8.0, 40.0)]
make("lawn", *extrude("lawn", lawn, -3.0, FAR + 30.0, None, step=0.5, closed=False),
    material("lawn", "#5fae3c", rough=0.9, bump=0.8, bump_scale=160.0), face_up=True)
far_lawn = [(-14.0, ground(-14.0)), (-14.2, ground(-14.0) + 0.15), (-60.0, ground(-14.0) + 0.6)]
make("far_lawn", *extrude("lawn", far_lawn, -3.0, FAR + 30.0, None, step=0.5, closed=False), material("lawn", ""), face_up=True)

# ---- the water ------------------------------------------------------------
cell = 0.03 if SOFT else 0.085
columns = max(int(0.5 / cell), 5)
rows = int(34.0 / cell)
verts = []
faces = []
for r in range(rows + 1):
    y = -3.0 + r * cell
    for c in range(columns + 1):
        x = -0.48 + 0.49 * c / columns
        jx = random.uniform(-0.3, 0.3) * cell if not SOFT and 0 < c < columns else 0.0
        jy = random.uniform(-0.3, 0.3) * cell if not SOFT else 0.0
        ripple = 0.0016 * math.sin(y * 38.0 + x * 21.0) + 0.0012 * math.sin(y * 61.0 - x * 44.0 + 1.3)
        ripple += 0.0035 * noise.noise(Vector((x * 22.0, y * 9.0, 0.0)))
        if not SOFT:
            ripple *= 2.2
        # A little wake behind the boat.
        behind = 0.6 - y
        if 0.0 < behind < 0.5:
            ripple += 0.002 * math.sin((behind - abs(x + 0.19) * 1.8) * 90.0) * (1.0 - behind / 0.5)
        verts.append((x + jx + bend(y), y + jy, water_level(y) + ripple))
for r in range(rows):
    for c in range(columns):
        a = r * (columns + 1) + c
        if SOFT:
            faces.append((a, a + 1, a + columns + 2, a + columns + 1))
        else:
            faces.append((a, a + 1, a + columns + 2))
            faces.append((a, a + columns + 2, a + columns + 1))
make("water", verts, faces, water_material(), face_up=True)

# ---- things in and around the gutter --------------------------------------
boat_at = place(-0.19, 0.6, water_level(0.6) - 0.003)
boat = make("paper_boat", *paper_boat_mesh(), material("paper", "#f6f3ea", rough=0.7), solid=0.0008 if SOFT else 0.0, smooth=False)
boat.matrix_world = at(boat_at, (0.03, -0.05, -0.2))

spots = []
for _ in range(90):   # the leaf dam
    x = random.uniform(-0.47, -0.01)
    y = 2.1 + random.gauss(0.0, 0.085)
    z = ground(x) + random.uniform(0.0, 0.085) * max(1.0 - abs(y - 2.1) * 3.5, 0.0)
    spots.append((place(x, y, max(z, ground(x) + 0.004)),
        (random.uniform(-0.9, 0.9), random.uniform(-0.9, 0.9), random.uniform(0.0, math.tau)), random.uniform(0.06, 0.11)))
for _ in range(46):   # blown about the street
    x = random.choice((random.uniform(-2.2, -0.5), random.uniform(0.2, 2.6)))
    y = random.uniform(-0.2, 9.0)
    spots.append((place(x, y, ground(x) + 0.006),
        (random.uniform(-0.2, 0.2), random.uniform(-0.2, 0.2), random.uniform(0.0, math.tau)), random.uniform(0.06, 0.11)))
for x, y in ((-0.34, 0.95), (-0.08, 1.2), (-0.25, 1.6), (-0.12, 1.85), (-0.33, 1.95)):   # afloat
    spots.append((place(x, y, water_level(y) + 0.002), (0.0, 0.0, random.uniform(0.0, math.tau)), random.uniform(0.07, 0.1)))
scatter_leaves(spots, "leaves")

twigs = Pile()
for x, y, z, turn in ((-0.25, 2.07, 0.075, 1.2), (-0.1, 2.14, 0.06, 2.0), (-0.38, 2.05, 0.07, 0.4), (-0.78, 0.9, ground(-0.78) + 0.008, 0.9)):
    points = [Vector((0.0, -0.11, 0.0)), Vector((0.012, -0.03, 0.004)), Vector((0.0, 0.05, 0.0)), Vector((-0.015, 0.12, 0.006))]
    twigs.add(*tube(points, 0.006, 6 if SOFT else 4), at(place(x, y, z), (random.uniform(-0.3, 0.3), 0.0, turn)))
twigs.make("twigs", material("twig", "#7a5234", rough=0.8))

soda_can(place(-0.4, 1.4, ground(-0.4) + 0.031), (math.pi * 0.5, 0.0, 0.7))
fire_hydrant(place(0.95, 3.6, ground(0.95)))

pebbles = Pile()
for _ in range(110):
    x = random.uniform(-0.75, -0.42)
    y = random.uniform(0.1, 7.0)
    size = random.uniform(0.004, 0.012)
    verts, faces = primitive("ico", subdivisions=2 if SOFT else 1, radius=size)
    pebbles.add(verts, faces, at(place(x, y, ground(x) + size * 0.3),
        (random.uniform(0.0, 3.0), random.uniform(0.0, 3.0), 0.0), (1.0, random.uniform(0.6, 1.3), 0.6)))
pebbles.make("pebbles", material("pebble", "#8d8a8f", rough=0.5))

grass = Pile()
for _ in range(900):
    edge = random.random() < 0.25
    x = random.uniform(0.165, 0.185) if edge else random.uniform(1.69, 2.5)
    y = random.uniform(-0.5, 12.0) if not edge else random.choice((0.0, 3.0, 6.0)) + random.uniform(-0.02, 0.02) if random.random() < 0.3 else random.uniform(-0.5, 8.0)
    tall = random.uniform(0.025, 0.07) * (0.6 if edge else 1.0)
    lean = Vector((random.uniform(-0.4, 0.4), random.uniform(-0.4, 0.4), 1.0)) * tall
    base = place(x, y, ground(x) - 0.002)
    wide = Vector((random.uniform(-1.0, 1.0), random.uniform(-1.0, 1.0), 0.0)).normalized() * 0.004
    grass.add([base - wide, base + wide, base + lean], [(0, 1, 2)])
grass.make("grass", material("grass", "#7cc94a", rough=0.7), smooth=False)

puddle = []
for i in range(18):
    angle = math.tau * i / 18
    radius = 0.55 + 0.2 * noise.noise(Vector((math.cos(angle) * 1.5, math.sin(angle) * 1.5, 3.0)))
    puddle.append(place(-1.5 + math.cos(angle) * radius * 0.6, 1.7 + math.sin(angle) * radius * 1.2, ground(-1.5) + 0.004))
make("puddle", puddle, [tuple(range(18))], material("puddle", "#2c2f3f", rough=0.02), face_up=True)

# ---- the weather ----------------------------------------------------------
weather = bpy.data.collections.new("weather")
scene.collection.children.link(weather)
rain = Pile()
streak = primitive("cone", segments=3, radius1=0.0007, radius2=0.0007, depth=1.0)
for _ in range(420):
    y = random.uniform(1.0, 14.0)
    rain.add(*streak, at(place(random.uniform(-4.0, 3.0), y, random.uniform(0.1, 2.8)),
        (0.1, 0.05, 0.0), (1.0, 1.0, random.uniform(0.1, 0.3))))
rain.make("rain", material("rain", "#eaf2ff", emit=0.9, see_through=0.55), collection=weather, smooth=False)

rings = Pile()
for i in range(70):
    on_water = i < 34
    x = random.uniform(-0.42, -0.03) if on_water else random.uniform(-2.6, -0.7)
    y = random.uniform(0.1, 7.0)
    z = (water_level(y) + 0.006) if on_water else ground(x) + 0.006
    radius = random.uniform(0.012, 0.045)
    verts = []
    faces = []
    for s in range(18):
        angle = math.tau * s / 18
        for r in (radius, radius + 0.003):
            verts.append((math.cos(angle) * r, math.sin(angle) * r, 0.0))
    for s in range(18):
        a = s * 2
        b = ((s + 1) % 18) * 2
        faces.append((a, a + 1, b + 1, b))
    rings.add(verts, faces, at(place(x, y, z)))
rings.make("rain_rings", material("ring", "#ffffff", emit=1.0, see_through=0.35), collection=weather, face_up=True, smooth=False)

clouds = Pile()
for _ in range(16):
    centre = Vector((random.uniform(-90.0, 90.0), random.uniform(40.0, 160.0), random.uniform(26.0, 48.0)))
    for _ in range(6):
        verts, faces = primitive("ico", subdivisions=3 if SOFT else 1, radius=random.uniform(6.0, 13.0))
        clouds.add(verts, faces, at(centre + Vector((random.uniform(-14.0, 14.0), random.uniform(-8.0, 8.0), random.uniform(-2.0, 3.0))),
            scale=(1.4, 1.0, 0.5)))
clouds.make("clouds", material("cloud", "#c9cbdb", rough=1.0), collection=weather)

# ---- the neighbourhood ----------------------------------------------------
house(place(14.0, 7.0, 0.4), 0.05, "#f3c34a", "#7a4b6b", True)
house(place(14.5, 19.0, 0.4), 0.3, "#5fb7c9", "#4a4f7a", False)
house(place(15.0, 31.0, 0.4), 0.45, "#ef8fa0", "#6b4a55", True)
house(place(-19.0, 14.0, 0.6), math.pi - 0.1, "#9bd08a", "#55516e", True)
house(place(-17.0, 32.0, 0.6), math.pi + 0.2, "#f0a35a", "#5b4660", False)
tree(place(4.2, 9.0, 0.35), 3.0, "#4f9a3c")
tree(place(3.6, 21.0, 0.3), 3.6, "#e0a030")
tree(place(-15.0, 22.0, 0.5), 4.0, "#3f8a4a")
tree(place(4.5, 34.0, 0.3), 3.4, "#d86a2a")

# ---- light, sky and camera ------------------------------------------------
world = bpy.data.worlds.new("sky")
scene.world = world
world.use_nodes = True
tree_ = world.node_tree
tree_.nodes.clear()
coords = tree_.nodes.new("ShaderNodeTexCoord")
split = tree_.nodes.new("ShaderNodeSeparateXYZ")
ramp = tree_.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position = 0.0
ramp.color_ramp.elements[0].color = hexc("#f2e6cf")
ramp.color_ramp.elements[1].position = 0.3
ramp.color_ramp.elements[1].color = hexc("#8e9bb5")
back = tree_.nodes.new("ShaderNodeBackground")
back.inputs["Strength"].default_value = 1.5
out = tree_.nodes.new("ShaderNodeOutputWorld")
tree_.links.new(coords.outputs["Generated"], split.inputs[0])
tree_.links.new(split.outputs["Z"], ramp.inputs[0])
tree_.links.new(ramp.outputs[0], back.inputs["Color"])
tree_.links.new(back.outputs[0], out.inputs[0])

sun_data = bpy.data.lights.new("sun", "SUN")
sun_data.energy = 4.0
sun_data.color = (1.0, 0.86, 0.66)
sun_data.angle = math.radians(9.0)
sun = bpy.data.objects.new("sun", sun_data)
scene.collection.objects.link(sun)
sun.rotation_euler = Vector((0.55, -0.75, -0.42)).to_track_quat("-Z", "Y").to_euler()

cam_data = bpy.data.cameras.new("camera")
cam_data.lens = 34.0
camera = bpy.data.objects.new("camera", cam_data)
scene.collection.objects.link(camera)
camera.location = (-0.46, 0.08, 0.2)
aim = Vector((-0.16, 1.25, 0.02))
camera.rotation_euler = (aim - camera.location).to_track_quat("-Z", "Y").to_euler()
scene.camera = camera
if STYLE != "lowpoly":
    cam_data.dof.use_dof = True
    cam_data.dof.focus_distance = (boat_at - camera.location).length
    cam_data.dof.aperture_fstop = 5.6 if STYLE == "diorama" else 11.0

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 32 if DRAFT else 160
scene.cycles.use_adaptive_sampling = True
# The packaged Blender has no denoiser, so the picture is cleaned up by samples alone.
scene.cycles.use_denoising = False
scene.render.resolution_x = 960 if DRAFT else 1600
scene.render.resolution_y = 540 if DRAFT else 900
scene.render.threads_mode = "AUTO"
try:
    scene.view_settings.view_transform = "Standard" if STYLE != "diorama" else "AgX"
    scene.view_settings.look = "None" if STYLE != "diorama" else "AgX - Medium High Contrast"
except Exception as problem:
    print("view settings:", problem)
scene.view_settings.exposure = 0.65 if STYLE == "diorama" else -0.35

if STYLE == "story":
    # Ink outlines: a slightly larger shell around each solid thing, turned
    # inside out, so only its far side shows around the edge. (Freestyle
    # crashes without a window in this Blender.)
    ink = bpy.data.materials.new("ink")
    ink.use_nodes = True
    nodes = ink.node_tree
    nodes.nodes.clear()
    out = nodes.nodes.new("ShaderNodeOutputMaterial")
    dark = nodes.nodes.new("ShaderNodeEmission")
    dark.inputs["Color"].default_value = hexc("#1b1830")
    clear = nodes.nodes.new("ShaderNodeBsdfTransparent")
    shape = nodes.nodes.new("ShaderNodeNewGeometry")
    path = nodes.nodes.new("ShaderNodeLightPath")
    seen = nodes.nodes.new("ShaderNodeMath")
    seen.operation = "SUBTRACT"
    seen.use_clamp = True
    nodes.links.new(path.outputs["Is Camera Ray"], seen.inputs[0])
    nodes.links.new(shape.outputs["Backfacing"], seen.inputs[1])
    mix = nodes.nodes.new("ShaderNodeMixShader")
    nodes.links.new(seen.outputs[0], mix.inputs[0])
    nodes.links.new(clear.outputs[0], mix.inputs[1])
    nodes.links.new(dark.outputs[0], mix.inputs[2])
    nodes.links.new(mix.outputs[0], out.inputs[0])
    open_surfaces = ("water", "asphalt", "lawn", "far_lawn", "puddle", "grass", "leaves")
    for obj in list(scene.collection.objects):
        if obj.type != "MESH" or obj.name.startswith(open_surfaces):
            continue
        for mod in [m for m in obj.modifiers if m.type == "SOLIDIFY"]:
            obj.modifiers.remove(mod)
        corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        near = min((c - camera.location).length for c in corners)
        shell = obj.modifiers.new("ink", "SOLIDIFY")
        shell.thickness = max(near, 0.3) * 0.0035
        shell.offset = 1.0
        shell.use_flip_normals = True
        shell.use_rim = False
        shell.material_offset = 1
        obj.data.materials.append(ink)

if SAVE:
    bpy.ops.wm.save_as_mainfile(filepath=SAVE)
if OUT:
    scene.render.filepath = OUT
    bpy.ops.render.render(write_still=True)
    print("rendered", OUT)
