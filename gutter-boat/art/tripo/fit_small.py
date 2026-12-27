"""fit_small.py : fits the small generated models (boat parts, junk, frog, leaves, flowers) to the game.
Run inside Blender:
  blender -b --python fit_small.py -- <folder of downloads> <output folder> [name ...]
Each line of TABLE: what it is called in the game, which download it comes from, how it is turned, its size
in the game's axes (x across, y up, z along, in metres; None keeps the model's own proportion), how many
triangles, and the longest side of its pictures. "pca" lines the model up by its own shape first: longest
way along z, thinnest way up. A turn is an axis (Blender's) and degrees, in order.
Blender's axes: z is up, and -y is the game's +z.
"""
import bpy, sys, math, os
import numpy as np
from mathutils import Matrix, Vector

LIE = [("x", -90)]  # something that stands is laid along z, its top toward -z
TABLE = {
    # Boat parts. The game stretches each to its part's own size, so only the proportions matter here.
    "part_twig_a": ("twig_b", LIE, (0.012, 0.012, 0.09), 700, 256),
    "part_twig_b": ("twig_c", ["pca"], (0.012, 0.012, 0.09), 700, 256),
    "part_match": ("match", LIE, (0.0038, 0.0036, 0.0465), 300, 128),
    "part_lolly": ("lolly_b", ["pca"], (0.01, 0.002, 0.114), 300, 256),
    "part_balsa": ("balsa", [("z", 90)], (0.03, 0.004, 0.15), 200, 256),
    "part_cap": ("cap", [], (0.03, 0.013, 0.03), 1200, 256),
    "part_cork": ("cork", [("z", 90)], (0.022, 0.022, 0.04), 800, 256),
    "part_straw": ("straw", LIE, (0.006, 0.006, 0.12), 500, 256),
    "part_walnut": ("walnut", [], (0.036, 0.017, 0.036), 1800, 512),
    "part_feather": ("feather", ["pca", ("x", 90)], (None, 0.085, None), 1000, 512),
    "part_bark": ("bark_c", ["pca"], (0.04, 0.012, 0.09), 1600, 512),
    "part_sugar": ("sugar", [], (0.015, 0.015, 0.015), 700, 256),
    "part_sponge": ("sponge", ["pca"], (0.03, 0.015, 0.05), 1400, 256),
    "part_soap": ("soap", ["pca"], (0.018, 0.006, 0.03), 500, 128),
    "part_foil": ("foil", [], (0.055, 0.014, 0.055), 2000, 512),
    "part_crayon": ("crayon_b", ["pca"], (0.008, 0.008, 0.09), 700, 256),
    "part_pencil": ("pencil", LIE, (0.007, 0.007, 0.17), 700, 256),
    "part_lid": ("lid_b", ["pca"], (0.07, 0.012, 0.07), 2000, 512),
    "part_candle": ("candle", [], (0.006, 0.054, 0.006), 700, 256),
    "part_tealight": ("tealight", [], (0.038, 0.0215, 0.038), 1500, 512),
    "part_balloon": ("balloon", LIE, (0.07, 0.07, 0.08), 900, 128),
    "part_umbrella": ("umbrella", [], (None, 0.085, None), 3000, 512),
    # Junk.
    "junk_ball": ("ball", [], (2.0, 2.0, 2.0), 1400, 256),
    "junk_can": ("soda_can", [], (0.066, 0.122, 0.066), 2200, 512),
    "junk_cup": ("paper_cup", [], (0.086, 0.096, 0.086), 1800, 512),
    "junk_bottle": ("bottle", [], (0.064, 0.22, 0.064), 3000, 512),
    "junk_flip_flop": ("flip_flop", [("z", 90)], (0.085, None, 0.2), 2600, 512),
    "junk_carton": ("carton", [], (0.055, 0.127, 0.055), 1800, 512),
    "junk_packet": ("packet", ["pca"], (0.1, 0.026, 0.15), 2400, 512),
    # The street.
    "pipe_end": ("pipe_end", ["upright", ("y", 90)], (0.085, 0.112, 0.112), 1600, 512),
    "road_slab": ("slab_b", ["pca"], (0.14, 0.036, 0.16), 900, 512),
    "manhole": ("manhole", [("y", 90)], (0.42, 0.03, 0.42), 2500, 512),
    "pebble": ("pebble", [], (1.0, 0.95, 1.0), 220, 256),
    # What grows. These stand on the ground at the origin (see STANDS).
    "tree_a": ("tree_a", [], (None, 8.1, None), 4500, 1024),
    "tree_b": ("tree_b", [], (None, 9.3, None), 4500, 1024),
    "tree_c": ("tree_c", [], (None, 5.8, None), 3500, 1024),
    "hedge": ("hedge", [("z", 90)], (3.4, 1.25, 0.8), 1200, 1024),
    "daisy": ("daisy", [], (None, 0.21, None), 420, 256),
    "tulip": ("tulip", [], (None, 0.25, None), 420, 256),
}
# These have their foot at the origin, and the hedge runs from there along x.
STANDS = ("tree_a", "tree_b", "tree_c", "hedge", "daisy", "tulip")
# And how far to turn each leaf so that its stalk is at the bottom.
LEAVES = {"leaf_maple": -138, "leaf_oak": 0, "leaf_beech": 260}

args = sys.argv[sys.argv.index("--") + 1:]
src, dst, only = args[0], args[1], args[2:]


def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, name, name + ".glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in bpy.context.scene.objects:
        o.select_set(o.type == "MESH")
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = world
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o)
    return obj


def points(obj):
    co = np.empty(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def turn(obj, steps):
    for step in steps:
        if step == "pca":
            p = points(obj)
            axes = np.linalg.eigh(np.cov((p - p.mean(0)).T))[1]  # thinnest first
            thin, mid, long = axes[:, 0], axes[:, 1], axes[:, 2]
            if np.dot(np.cross(mid, long), thin) < 0:
                mid = -mid
            obj.data.transform(Matrix([list(mid), list(long), list(thin)]).to_4x4())
        elif step == "upright":
            # A squat round thing that leans: its own axis is the way it is shortest from end to end.
            p = points(obj)
            best = (1e9, None)
            for a in np.radians(np.arange(-36, 37, 1.5)):
                for b in np.radians(np.arange(-36, 37, 1.5)):
                    way = np.array([math.sin(a), math.sin(b), 1.0]); way /= np.linalg.norm(way)
                    best = min(best, (np.ptp(p @ way), tuple(way)))
            print("UPRIGHT leaned", np.round(best[1], 2))
            obj.data.transform(Vector(best[1]).rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4())
        else:
            obj.data.transform(Matrix.Rotation(math.radians(step[1]), 4, step[0].upper()))


def size_to(obj, want):
    p = points(obj)
    lo, hi = p.min(0), p.max(0)
    have = hi - lo
    want = (want[0], want[2], want[1])  # the game's x, z, y are Blender's x, y, z
    k = [w / h if w else None for w, h in zip(want, have)]
    even = next(v for v in k if v)
    k = [v or even for v in k]
    obj.data.transform(Matrix.Diagonal((*k, 1.0)) @ Matrix.Translation(Vector(-(lo + hi) * 0.5)))


def cut(obj, tris):
    # The models come split along every seam of their pictures. Weld them, or the cut tears them open there.
    import bmesh
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=max(np.ptp(points(obj), 0)) * 0.0004)
    bm.to_mesh(obj.data); bm.free()
    obj.data.calc_loop_triangles()
    have = len(obj.data.loop_triangles)
    if have > tris:
        m = obj.modifiers.new("cut", "DECIMATE")
        m.ratio = tris / have
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier="cut")
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.use_auto_smooth = True
    obj.data.auto_smooth_angle = math.radians(48)


def spread(obj):
    """Fills the unused parts of the pictures with the colours next to them. They come black there, and it shows as
    dark specks along the seams once a model has been cut down or its pictures shrunk."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv = np.empty(len(mesh.loops) * 2); mesh.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    tri = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32); mesh.loop_triangles.foreach_get("loops", tri); tri = uv[tri.reshape(-1, 3)]
    side = 1024
    used = np.zeros((side, side), dtype=bool)
    for t in tri * side:
        lo = np.clip(np.floor(t.min(0)).astype(int), 0, side - 1); hi = np.clip(np.ceil(t.max(0)).astype(int), 0, side - 1)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
        a, b, c = t
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9:
            continue
        v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / d
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / d
        used[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1] |= (v >= 0) & (w >= 0) & (v + w <= 1)
    # The very edge is already half black. Take the colour from a little way in.
    for _ in range(2):
        used &= np.roll(used, 1, 0) & np.roll(used, -1, 0) & np.roll(used, 1, 1) & np.roll(used, -1, 1)
    for image in bpy.data.images:
        if image.size[0] == 0:
            continue
        if tuple(image.size) != (side, side):
            image.scale(side, side)
        px = np.empty(side * side * 4, dtype=np.float32); image.pixels.foreach_get(px); px = px.reshape(side, side, 4)
        solid = used.copy()
        for _ in range(40):
            total = np.zeros((side, side, 3), dtype=np.float32); count = np.zeros((side, side), dtype=np.float32)
            for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                s = np.roll(solid, d, (0, 1)); total += np.roll(px[..., :3], d, (0, 1)) * s[..., None]; count += s
            new = ~solid & (count > 0)
            if not new.any():
                break
            px[new, :3] = total[new] / count[new][:, None]; solid |= new
        px[~solid, :3] = px[solid][:, :3].mean(0)
        image.pixels.foreach_set(px.ravel())


def pictures(tex):
    for image in bpy.data.images:
        if max(image.size) > tex:
            k = tex / max(image.size)
            image.scale(max(1, int(image.size[0] * k)), max(1, int(image.size[1] * k)))
        kind = image.name.split("_")[0].lower()
        image.name = {"color": "color", "normalgl": "normal", "orm": "orm"}.get(kind, kind)


def write(obj, name):
    obj.name = name
    obj.data.name = name
    obj.data.materials[0].name = name
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    bpy.ops.export_scene.gltf(filepath=os.path.join(dst, name + ".glb"), export_format="GLB", use_selection=True, export_image_format="JPEG",
                              export_jpeg_quality=88, export_yup=True, export_apply=True, export_animations=False, export_skins=False)
    p = points(obj)
    print("FIT %-16s across %.4f up %.4f along %.4f, %d triangles" % (name, *(np.ptp(p, 0)[[0, 2, 1]]), sum(len(f.vertices) - 2 for f in obj.data.polygons)))


# How many sprigs of leaves each gets, and how big, in metres.
SPRIGS = {"tree_a": (1500, 0.95), "tree_b": (1300, 0.8), "tree_c": (1100, 0.62), "hedge": (900, 0.24)}


def sprigs(obj, name):
    """Sets little cards all over the green of a crown, for the game to print sprigs of leaves on."""
    count, size = SPRIGS[name]
    colour = next(i for i in bpy.data.images if i.name.startswith("color"))
    w, h = colour.size
    px = np.empty(w * h * 4, dtype=np.float32); colour.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    mesh = obj.data; uv = mesh.uv_layers.active.data
    faces, areas, seen = [], [], []
    for f in mesh.polygons:
        at = sum((uv[i].uv for i in f.loop_indices), Vector((0, 0))) / f.loop_total
        c = px[int(at.y * h) % h, int(at.x * w) % w]
        if c[1] > c[0] * 1.02 and c[1] > c[2] * 1.15:
            faces.append(f); areas.append(f.area); seen.append(c[:3])
    dice = np.random.default_rng(3)
    weight = np.array(areas) / sum(areas)
    mean = (np.array(seen) * weight[:, None]).sum(0)
    middle = np.array([f.center[:] for f in faces]).mean(0)
    verts, quads, normals = [], [], []
    for index in dice.choice(len(faces), count, p=weight):
        f = faces[index]
        corners = [np.array(mesh.vertices[i].co) for i in f.vertices][:3]
        a, b = dice.random(2)
        if a + b > 1:
            a, b = 1 - a, 1 - b
        at = corners[0] + (corners[1] - corners[0]) * a + (corners[2] - corners[0]) * b
        out = np.array(f.normal)
        # Lit half as the bough it is on, and half as the whole round crown.
        round_it = (at - middle) / np.linalg.norm(at - middle) if name != "hedge" else out
        lit = out * 0.6 + round_it * 0.6 + np.array([0, 0, 0.25]); lit /= np.linalg.norm(lit)
        # The card itself leans any way it likes about facing out.
        face = out + dice.normal(0, 0.55, 3); face /= np.linalg.norm(face)
        side = np.cross(face, dice.normal(0, 1, 3)); side /= np.linalg.norm(side)
        up = np.cross(face, side)
        half = size * 0.5 * dice.uniform(0.75, 1.25)
        start = len(verts)
        for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(at + out * size * 0.1 + (side * s + up * t) * half); normals.append(lit)
        quads.append((start, start + 1, start + 2, start + 3))
    made = bpy.data.meshes.new("sprigs"); made.from_pydata([tuple(v) for v in verts], [], quads)
    layer = made.uv_layers.new(name=mesh.uv_layers.active.name)
    layer.data.foreach_set("uv", np.tile([0, 0, 1, 0, 1, 1, 0, 1], len(quads)).astype(np.float32))
    look = bpy.data.materials.new("sprigs"); look.use_nodes = True
    linear = np.where(mean <= 0.04045, mean / 12.92, ((mean + 0.055) / 1.055) ** 2.4)
    look.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*[float(v) for v in linear], 1.0)
    made.materials.append(look)
    made.use_auto_smooth = True
    made.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
    cards = bpy.data.objects.new("sprigs", made); bpy.context.scene.collection.objects.link(cards)
    for o in bpy.context.scene.objects:
        o.select_set(o in (obj, cards))
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    print("SPRIGS %s: %d faces of green, colour %.2f %.2f %.2f" % (name, len(faces), *mean))


def umbrella(obj, name):
    """The paper top and the stick apart, because the wind turns and flips the top."""
    p = points(obj)
    tall = np.ptp(p[:, 2]); low = p[:, 2].min()
    wide = np.ptp(p[:, 0]) * 0.5
    top = obj.copy(); top.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(top)
    import bmesh
    for part, is_top in ((top, True), (obj, False)):
        bm = bmesh.new(); bm.from_mesh(part.data)
        gone = []
        for f in bm.faces:
            c = f.calc_center_median()
            out = math.hypot(c.x, c.y)
            paper = (c.z - low) / tall > 0.7 and out > wide * 0.07
            if paper != is_top:
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        bm.to_mesh(part.data); bm.free()
    # The top turns about the middle of its own height.
    q = points(top)
    print("UMBRELLA top from %.4f to %.4f" % (q[:, 2].min(), q[:, 2].max()))
    top.data.transform(Matrix.Translation((0, 0, -(q[:, 2].min() + q[:, 2].max()) * 0.5)))
    write(top, name + "_top")
    write(obj, name + "_stick")


def leaves():
    """Prints each leaf, seen from straight above, on a sheet three leaves wide: colour, and where there is leaf."""
    cell = 256
    sheet = np.zeros((cell, cell * len(LEAVES), 4), dtype=np.float32)
    for i, name in enumerate(LEAVES):
        obj = load(name)
        turn(obj, ["pca"])
        turn(obj, [("z", LEAVES[name])])
        size_to(obj, (1.0, None, 1.0))
        obj.data.transform(Matrix.Diagonal((1, 1, 0.1, 1)))
        tree = obj.data.materials[0].node_tree
        colour = next(n for n in tree.nodes if n.type == "TEX_IMAGE" and n.image.name.lower().startswith("color"))
        glow = tree.nodes.new("ShaderNodeEmission")
        tree.links.new(colour.outputs["Color"], glow.inputs["Color"])
        tree.links.new(glow.outputs[0], next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
        scene = bpy.context.scene
        cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = 1.03
        eye = bpy.data.objects.new("c", cam); eye.location = (0, 0, 5); scene.collection.objects.link(eye); scene.camera = eye
        scene.render.engine = "CYCLES"; scene.cycles.samples = 24; scene.cycles.device = "CPU"; scene.cycles.use_denoising = False
        scene.render.film_transparent = True; scene.view_settings.view_transform = "Standard"
        scene.render.resolution_x = scene.render.resolution_y = cell
        scene.render.filepath = "/tmp/_leaf_%d.png" % os.getpid()
        bpy.ops.render.render(write_still=True)
        made = bpy.data.images.load(scene.render.filepath)
        px = np.array(made.pixels[:], dtype=np.float32).reshape(cell, cell, 4)
        os.remove(scene.render.filepath)
        # Bleed the colour out past the edge, so no dark rim shows where the picture is shrunk.
        rgb, a = px[..., :3].copy(), px[..., 3]
        solid = a > 0.5
        for _ in range(24):
            total = np.zeros_like(rgb); count = np.zeros_like(a)
            for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                s = np.roll(solid, d, (0, 1)); total += np.roll(rgb, d, (0, 1)) * s[..., None]; count += s
            new = (~solid) & (count > 0)
            rgb[new] = total[new] / count[new][:, None]; solid |= new
        mean = rgb[a > 0.5].mean(0)
        rgb[~solid] = mean
        print("LEAF %s mean %.3f %.3f %.3f covers %.2f" % (name, *mean, (a > 0.5).mean()))
        # Even them out: the game colours each leaf itself, so all three come out equally bright.
        grey = rgb.mean(-1, keepdims=True) / rgb[a > 0.5].mean()
        keep = 0.15  # how much of the leaf's own change of hue stays
        rgb = np.clip((grey * (1 - keep) + rgb / mean * keep) * 0.5, 0, 1)
        sheet[:, i * cell:(i + 1) * cell, :3] = rgb
        sheet[:, i * cell:(i + 1) * cell, 3] = a
    bpy.ops.wm.read_factory_settings(use_empty=True)
    out = bpy.data.images.new("leaves", cell * len(LEAVES), cell, alpha=True)
    out.alpha_mode = "STRAIGHT"
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(dst, "leaves.png"); out.file_format = "PNG"; out.save()


for name, (download, steps, want, tris, tex) in TABLE.items():
    if (only and name not in only) or not os.path.exists(os.path.join(src, download, download + ".glb")):
        continue
    obj = load(download)
    turn(obj, steps)
    size_to(obj, want)
    spread(obj)
    if name in STANDS:
        p = points(obj)
        foot = p[p[:, 2] < p[:, 2].min() + np.ptp(p[:, 2]) * 0.03]
        middle = (foot.min(0) + foot.max(0)) * 0.5
        obj.data.transform(Matrix.Translation((1.5 if name == "hedge" else -middle[0], 0 if name == "hedge" else -middle[1], -p[:, 2].min() - (0.06 if name.startswith("tree") else 0.0))))
    cut(obj, tris)
    pictures(tex)
    if name in SPRIGS:
        sprigs(obj, name)
    if name == "part_umbrella":
        umbrella(obj, name)
    else:
        write(obj, name)
if not only or "leaves" in only:
    leaves()
