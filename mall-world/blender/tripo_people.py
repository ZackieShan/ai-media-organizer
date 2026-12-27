"""The two adults in the office: a teacher and a man from the government.

They were generated and rigged by Tripo (tripo3d.ai) from a description; the files Tripo returned are in
blender/cache/tripo/ (not in the repository: 66 MB each, a million and a half triangles). This script makes the
game's versions of them: turned to face the way the other people do, scaled to a real height, thinned to a
seventh of the triangles with the fine detail kept as a normal map, posed (the teacher stands with her hands
together, the man sits), and given one clip, named for the pose, in which they breathe. Tripo's skeletons have
no fixed bone names, so the limbs are found by where they are, and renamed.

    python3 blender/tripo_people.py [--only teacher] [--ratio 0.1] [--no-normals] [--preview DIR]

Writes assets/people/tripo/<name>.glb.
"""
import bpy, bmesh
import json, math, os, sys
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "cache", "tripo")
OUT = os.path.join(HERE, "..", "assets", "people", "tripo")


def arg(name, default, kind=float):
    if name in sys.argv:
        return kind(sys.argv[sys.argv.index(name) + 1])
    return default


ONLY = arg("--only", "", str)
RATIO = arg("--ratio", 0.1)
PREVIEW = arg("--preview", "", str)
NORMALS = "--no-normals" not in sys.argv

# height standing (m); the seat they sit on (m); how far apart the knees are; where the forearms point (forward, inward, down)
WHO = {
    "teacher": {"pose": "sit", "height": 1.64, "seat": 0.46, "knees": 0.0, "fore": (0.60, 0.40, -0.70), "lean": 5.0, "twist": 35.0},
    "agent": {"pose": "sit", "height": 1.83, "seat": 0.45, "knees": 0.10, "fore": (0.62, 0.30, -0.72), "lean": 1.0, "twist": 55.0},
    # the department store's two employees: standing, leaning in a little, hands together in front
    "clerk_f": {"pose": "stand", "height": 1.68, "seat": 0.0, "knees": 0.0, "fore": (0.34, 0.46, -0.82), "lean": 6.0, "twist": 20.0},
    "clerk_m": {"pose": "stand", "height": 1.80, "seat": 0.0, "knees": 0.0, "fore": (0.10, 0.05, -0.99), "lean": 6.0, "twist": 0.0},
    # the crowd: no faces, dressed for 1990. Their files are Tripo's walk animations (with the figure in them); they
    # get three clips: that walk, standing, and sitting
    "man_a": {"pose": "crowd", "height": 1.78, "seat": 0.44, "knees": 0.10},
    "man_b": {"pose": "crowd", "height": 1.74, "seat": 0.44, "knees": 0.10},
    "woman_a": {"pose": "crowd", "height": 1.66, "seat": 0.44, "knees": 0.02},
    "woman_b": {"pose": "crowd", "height": 1.64, "seat": 0.44, "knees": 0.03},
    "boy": {"pose": "crowd", "height": 1.38, "seat": 0.44, "knees": 0.06},
    "girl": {"pose": "crowd", "height": 1.30, "seat": 0.44, "knees": 0.03},
}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def find_limbs(arm):
    """Name the joints by where they are. The body faces -Y here, so its left is +X. Returns {role: bone name}."""
    B = arm.data.bones
    H = max(b.head_local.z for b in B) or 1.0
    top = max((b.tail_local.z for b in B), default=1.0)
    out = {}

    def kids(b):
        return list(b.children)

    for b in B:
        p = b.head_local
        side = "L" if p.x > 0 else "R"
        # a hip: off the middle, about half way up, with a knee below it
        if 0.40 * top < p.z < 0.56 * top and abs(p.x) > 0.035 * top:
            knee = [c for c in kids(b) if c.head_local.z < p.z - 0.1 * top]
            if knee:
                out["thigh" + side] = b.name
                out["shin" + side] = knee[0].name
                foot = [c for c in kids(knee[0]) if c.head_local.z < knee[0].head_local.z - 0.1 * top]
                if foot:
                    out["foot" + side] = foot[0].name
        # a shoulder: high, off the middle, with an elbow further out
        if p.z > 0.70 * top and 0.05 * top < abs(p.x) < 0.17 * top:
            elbow = [c for c in kids(b) if abs(c.head_local.x) > abs(p.x) + 0.08 * top]
            if elbow:
                out["arm" + side] = b.name
                out["fore" + side] = elbow[0].name
                if b.parent is not None and abs(b.parent.head_local.x) > 0.003 * top and b.parent.head_local.z > 0.7 * top:
                    out["clav" + side] = b.parent.name
        if "Head_0" in b.name or b.name == "neck":
            out["neck"] = b.name
        if "Head_1" in b.name or b.name == "head":
            out["head"] = b.name
    # the spine: the chain from the root up to the bone the arms hang from
    if "armL" in out:
        chain = []
        b = B[out["armL"]].parent
        if "clavL" in out:
            b = b.parent
        while b is not None and b.parent is not None:
            if abs(b.head_local.x) < 0.03 * top and b.head_local.z > 0.5 * top:
                chain.append(b.name)
            b = b.parent
        out["spine"] = chain[::-1]
    need = ["thighL", "thighR", "shinL", "shinR", "armL", "armR", "foreL", "foreR", "neck", "head"]
    missing = [k for k in need if k not in out]
    if missing:
        raise SystemExit("could not find %s in the skeleton" % missing)
    return out


def find_limbs_spine(arm):
    """The spine again, after the limbs have been renamed (their names no longer say Head_0)."""
    B = arm.data.bones
    top = max((b.tail_local.z for b in B), default=1.0)
    chain = []
    b = B["armL"].parent
    if "clavL" in B:
        b = b.parent
    while b is not None and b.parent is not None:
        if abs(b.head_local.x) < 0.03 * top and b.head_local.z > 0.5 * top:
            chain.append(b.name)
        b = b.parent
    return chain[::-1]


def segment(arm, name, fallback):
    """The direction a joint's limb runs in, in the armature's space, as posed now."""
    pb = arm.pose.bones[name]
    kids = [c for c in pb.children]
    here = pb.matrix.translation
    best = None
    for c in kids:
        d = c.matrix.translation - here
        if best is None or d.length > best.length:
            best = d
    if best is None or best.length < 1e-4:
        return fallback.normalized()
    return best.normalized()


def aim(arm, name, want, fallback):
    """Turn a joint (about itself, the shortest way) until its limb runs along `want`."""
    bpy.context.view_layer.update()
    pb = arm.pose.bones[name]
    cur = segment(arm, name, fallback)
    q = cur.rotation_difference(Vector(want).normalized())
    at = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(at) @ q.to_matrix().to_4x4() @ Matrix.Translation(-at) @ pb.matrix
    bpy.context.view_layer.update()


def turn(arm, name, axis, degrees):
    bpy.context.view_layer.update()
    pb = arm.pose.bones[name]
    at = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(at) @ Matrix.Rotation(math.radians(degrees), 4, axis) @ Matrix.Translation(-at) @ pb.matrix
    bpy.context.view_layer.update()


def pose(arm, L, spec):
    """Out of the T-pose. Sitting: thighs forward, shins down, hands in the lap. Standing: arms down, hands together
    in front. Facing -Y; left is +X."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    sitting = spec["pose"] == "sit"
    for s, sx in (("L", 1.0), ("R", -1.0)):
        if sitting:
            kn = spec["knees"]
            aim(arm, L["thigh" + s], (sx * kn, -1.0, -0.03), Vector((0, 0, -1)))
            # a shin with no joint below it runs the way its thigh did
            aim(arm, L["shin" + s], (sx * kn * 0.3, -0.06, -1.0), segment(arm, L["thigh" + s], Vector((0, -1, 0))))
            if "foot" + s in L:
                aim(arm, L["foot" + s], (sx * 0.12, -1.0, -0.12), Vector((0, -1, 0)))
        # the shoulder comes down with the arm, or the jacket stands up in a hump
        if "clav" + s in L:
            turn(arm, L["clav" + s], "Y", sx * 20.0)
        aim(arm, L["arm" + s], (sx * 0.13, -0.06, -0.99), Vector((sx, 0, 0)))
        f = spec["fore"]
        fd = Vector((-sx * f[1], -f[0], f[2])).normalized()
        aim(arm, L["fore" + s], fd, segment(arm, L["arm" + s], Vector((sx, 0, 0))))
        turn(arm, L["fore" + s], fd, sx * spec["twist"])            # palms down, onto the lap
    for n in L.get("spine", [])[:1]:
        turn(arm, n, "X", spec["lean"])
    if not sitting:
        return
    # down onto the seat: the hip joints end up a hand's breadth above it
    bpy.context.view_layer.update()
    hip = sum((arm.pose.bones[L["thigh" + s]].matrix.translation.z for s in "LR")) / 2.0
    root = [pb for pb in arm.pose.bones if pb.parent is None][0]
    drop = hip - (spec["seat"] + 0.085)
    root.matrix = Matrix.Translation((0, 0, -drop)) @ root.matrix
    bpy.context.view_layer.update()


# Tripo's first rig names its bones
NAMED = {"thighL": "L_Thigh", "shinL": "L_Calf", "footL": "L_Foot", "armL": "L_Upperarm", "foreL": "L_Forearm", "clavL": "L_Clavicle",
         "thighR": "R_Thigh", "shinR": "R_Calf", "footR": "R_Foot", "armR": "R_Upperarm", "foreR": "R_Forearm", "clavR": "R_Clavicle",
         "neck": "NeckTwist01", "head": "Head"}
STAND = {"pose": "stand", "fore": (0.10, 0.05, -0.99), "lean": 1.0, "twist": 0.0}
SIT = {"pose": "sit", "fore": (0.60, 0.34, -0.72), "lean": 3.0, "twist": 40.0}


def rest(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()


def curves(act):
    """An action's curves, in this Blender or the last."""
    if hasattr(act, "fcurves"):
        return act.fcurves
    out = []
    for layer in act.layers:
        for strip in layer.strips:
            for slot in act.slots:
                bag = strip.channelbag(slot)
                if bag is not None:
                    out.extend(bag.fcurves)
    return out


def use(arm, act):
    arm.animation_data_create()
    arm.animation_data.action = act
    if act is not None and hasattr(act, "slots") and len(act.slots) and arm.animation_data.action_slot is None:
        arm.animation_data.action_slot = act.slots[0]
    bpy.context.view_layer.update()


def walk_clip(arm, act, scale):
    """Tripo's walk, made this figure's size and kept on the spot. Returns how fast it covers ground (m/s)."""
    for fc in curves(act):
        if fc.data_path.endswith("location"):
            for k in fc.keyframe_points:
                k.co[1] *= scale
                k.handle_left[1] *= scale
                k.handle_right[1] *= scale
    act.name = "walk"
    use(arm, act)
    sc = bpy.context.scene
    f0, f1 = act.frame_range
    # Tripo's walk holds the arms well out from the sides. Bring each down to hang by the hip, keeping its swing:
    # the same turn (about the shoulder) at every key, the one that takes where the arm points on average to there.
    for side, sgn in (("L", 1.0), ("R", -1.0)):
        name = NAMED["arm" + side]
        pb = arm.pose.bones[name]
        fcs = sorted([fc for fc in curves(act) if fc.data_path == 'pose.bones["%s"].rotation_quaternion' % name], key=lambda fc: fc.array_index)
        if len(fcs) != 4:
            continue
        times = [k.co[0] for k in fcs[0].keyframe_points]
        mean = Vector((0, 0, 0))
        for t in times:
            sc.frame_set(int(t), subframe=t - int(t))
            mean += segment(arm, name, Vector((0, sgn, 0)))
        want = Vector((0.0, 0.13 * sgn, -1.0)).normalized()     # the figure faces -Y here... sideways is X or Y; see below
        side_axis = Vector((mean.x, mean.y, 0.0))
        if side_axis.length > 1e-3:
            side_axis.normalize()
            want = (side_axis * 0.13 + Vector((0, 0, -1.0))).normalized()
        q = mean.normalized().rotation_difference(want)
        new = []
        for t in times:
            sc.frame_set(int(t), subframe=t - int(t))
            at = pb.matrix.translation.copy()
            pb.matrix = Matrix.Translation(at) @ q.to_matrix().to_4x4() @ Matrix.Translation(-at) @ pb.matrix
            new.append(pb.rotation_quaternion.copy())
        for i in range(1, len(new)):                        # no flips between keys
            if new[i].dot(new[i - 1]) < 0:
                new[i].negate()
        for i, qq in enumerate(new):
            for c in range(4):
                k = fcs[c].keyframe_points[i]
                k.co[1] = qq[c]
                k.handle_left[1] = qq[c]
                k.handle_right[1] = qq[c]
        for fc in fcs:
            fc.update()
    n = 48
    hip, foot = [], []
    for i in range(n + 1):
        f = f0 + (f1 - f0) * i / n
        sc.frame_set(int(f), subframe=f - int(f))
        hip.append(arm.pose.bones["Hip"].matrix.translation.copy())
        foot.append(arm.pose.bones[NAMED["footL"]].matrix.translation.copy())
    drift = (hip[-1] - hip[0]).length
    # how far the left foot goes back and forth under the hips, twice over, is the ground covered
    rel = [(foot[i] - hip[i]).y for i in range(n + 1)]
    ground = sum(abs(rel[i + 1] - rel[i]) for i in range(n)) / 2.0
    seconds = (f1 - f0) / sc.render.fps
    print("walk: %.2f s, hips drift %.2f m, ground %.2f m" % (seconds, drift, ground))
    return ground / seconds, drift


def keys(arm, L, name, seconds=4.0, fps=30):
    """One looping clip: the seated pose, breathing."""
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    n = int(seconds * fps)
    base = {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in arm.pose.bones}
    spine = L.get("spine", [])
    chest = spine[-1] if spine else None
    for f in range(0, n + 1, 5):
        ph = 2 * math.pi * f / n
        for pb in arm.pose.bones:
            loc, rot = base[pb.name]
            pb.location = loc
            pb.rotation_quaternion = rot
        if chest:
            pb = arm.pose.bones[chest]
            pb.rotation_quaternion = base[chest][1] @ Quaternion((1, 0, 0), math.radians(0.9) * math.sin(ph))
        for s in "LR":
            pb = arm.pose.bones[L["arm" + s]]
            pb.rotation_quaternion = base[pb.name][1] @ Quaternion((1, 0, 0), math.radians(0.5) * math.sin(ph - 0.4))
        for pb in arm.pose.bones:
            pb.keyframe_insert("location", frame=f + 1)
            pb.keyframe_insert("rotation_quaternion", frame=f + 1)
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = n + 1
    bpy.context.scene.render.fps = fps
    return act


def bake_normals(high, low, name, size=2048):
    """Keep what the thinning lost (folds, the face) as a tangent-space normal map on the thin mesh."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    img = bpy.data.images.new(name + "_normal", size, size, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    mat = low.data.materials[0]
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    for o in bpy.context.selected_objects:
        o.select_set(False)
    high.hide_render = False
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.006 * low.dimensions.z, max_ray_distance=0.02 * low.dimensions.z, margin=8)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    bsdf = [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"][0]
    nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    img.pack()
    return img


def build(name, spec):
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    mesh = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.vertices) > 1000][0]
    crowd = spec["pose"] == "crowd"
    walk = arm.animation_data.action if (crowd and arm.animation_data) else None
    fps = bpy.context.scene.render.fps
    if walk is not None:
        use(arm, None)
        rest(arm)
    for o in list(bpy.data.objects):
        if o not in (arm, mesh) and o.type == "MESH":
            bpy.data.objects.remove(o)           # the importer's bone shapes
    # face -Y (they come facing +X), stand on the floor, real height
    bpy.context.view_layer.update()
    zs = [(mesh.matrix_world @ mesh.data.vertices[i].co).z for i in range(0, len(mesh.data.vertices), 97)]
    h0 = max(zs) - min(zs)
    top = arm if mesh.parent in (arm, None) else mesh.parent
    root = arm
    while root.parent is not None:
        root = root.parent
    s = spec["height"] / h0
    root.matrix_world = Matrix.Rotation(-math.pi / 2, 4, "Z") @ Matrix.Scale(s, 4) @ Matrix.Translation((0, 0, -min(zs))) @ root.matrix_world
    bpy.context.view_layer.update()
    for o in (mesh, arm):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    if mesh.parent is not arm:
        mw = mesh.matrix_world.copy()
        mesh.parent = arm
        mesh.matrix_world = mw
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.name = name
    arm.name = name + "_rig"
    mesh.data.materials[0].name = name
    # thin it
    high = None
    if RATIO < 1.0:
        if NORMALS:
            high = mesh.copy()
            high.data = mesh.data.copy()
            bpy.context.scene.collection.objects.link(high)
            for m in list(high.modifiers):
                high.modifiers.remove(m)
            high.parent = None
            high.matrix_world = mesh.matrix_world
        bpy.context.view_layer.objects.active = mesh
        mod = mesh.modifiers.new("thin", "DECIMATE")
        mod.ratio = RATIO
        while mesh.modifiers[0] != mod:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for p in mesh.data.polygons:
            p.use_smooth = True
        if high is not None:
            bake_normals(high, mesh, name)
            bpy.data.objects.remove(high)
    print("%s: %d triangles, %.2f m" % (name, sum(len(p.vertices) - 2 for p in mesh.data.polygons), mesh.dimensions.z))
    info = {"height": spec["height"]}
    if crowd:
        L = dict(NAMED)
        L["spine"] = ["Waist", "Spine01", "Spine02"]
        _, drift = walk_clip(arm, walk, s)
        speed = 0.60 * spec["height"]            # Tripo's walk, before it is put on the spot, covers 0.60 of the figure's height a second
        if drift > 0.2:
            raise SystemExit("%s: the walk travels (%.2f m); ask Tripo for it in place" % (name, drift))
        clips = [walk]
        for sp in (STAND, SIT):
            use(arm, None)
            rest(arm)
            pose(arm, L, dict(spec, **sp))
            clips.append(keys(arm, L, sp["pose"], fps=fps))
        use(arm, None)
        rest(arm)
        for act in clips:                            # one track each, so each is exported as a clip
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            st = tr.strips.new(act.name, int(act.frame_range[0]), act)
            st.name = act.name
            if hasattr(st, "action_slot") and st.action_slot is None and len(act.slots):
                st.action_slot = act.slots[0]
        info.update({"clip": "stand", "crowd": True, "walkSpeed": round(speed, 3), "seatHeight": spec["seat"], "standUpAdvance": 0.33,
                     "eyes": round(spec["height"] * 0.935, 3), "eyesSat": round(spec["seat"] + 0.80 * spec["height"] * 0.52, 3)})
    else:
        L = find_limbs(arm)
        # names the game (and the next person to open the file) can read
        for b in arm.data.bones:
            if "::" in b.name:
                b.name = b.name.replace("tripo::", "").replace("::", "_")
        L = find_limbs(arm)
        for role, bn in list(L.items()):
            if isinstance(bn, str):
                arm.data.bones[bn].name = role
                L[role] = role
        L["spine"] = []
        for i, bn in enumerate(find_limbs_spine(arm)):
            arm.data.bones[bn].name = "spine%d" % i
            L["spine"].append("spine%d" % i)
        print(json.dumps(L))
        pose(arm, L, spec)
        keys(arm, L, spec["pose"])
        info.update({"clip": spec["pose"], "eyes": round((spec["seat"] + 0.80 * spec["height"] * 0.52 if spec["pose"] == "sit" else spec["height"] * 0.935), 3)})
    if PREVIEW:
        if crowd:
            use(arm, clips[0])                       # look at them mid-stride
            bpy.context.scene.frame_set(14)
        shoot(name, mesh)
        if crowd:
            use(arm, None)
            rest(arm)
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    mesh.select_set(True)
    arm.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
                              export_image_format="JPEG", export_jpeg_quality=90, export_animations=True, export_skins=True,
                              export_yup=True, export_apply=False)
    # what the game needs to know about them
    return info


def shoot(name, mesh):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 640, 720
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens = 50
    hz = max((mesh.matrix_world @ mesh.data.vertices[i].co).z for i in range(0, len(mesh.data.vertices), 31)) if False else None
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh.evaluated_get(dg)
    hz = max(v.co.z for v in ev.data.vertices) - 0.11
    for tag, at in (("front", (0.5, -3.4, 1.1)), ("side", (3.4, -0.6, 1.1)), ("face", (0.12, -0.75, hz + 0.04))):
        cam.location = at
        to = Vector((0, -0.2, 0.85)) if tag != "face" else Vector((0, 0, hz))
        cam.rotation_euler = (to - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(PREVIEW, "%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(sun)
    bpy.data.objects.remove(cam)


info = {}
path = os.path.join(OUT, "people.json")
if os.path.exists(path):
    info = json.load(open(path))
for who, sp in WHO.items():
    if ONLY and who != ONLY:
        continue
    info[who] = build(who, sp)
json.dump(info, open(path, "w"), indent=1)
