"""
THE MALL WORLD - Blender build script.

Generates every place in the dream procedurally, bakes the lighting with Cycles
into lightmaps, renders reflection probes, and exports what the web game needs:

    assets/mall.glb             geometry + materials + textures, one node per zone
    assets/lightmap_<A..>.webp  baked diffuse lighting (second UV set), plus _2k copies
    assets/probes.webp          equirectangular reflection probes, one per zone
    assets/world.json           colliders, triggers, signs, people, paths
    blender/mall.blend          the scene, to open and edit in Blender

Run:   python3 blender/build_mall.py [--res 4096] [--samples 64] [--no-bake] [--only mall,hall] [--atlases F]
  or:  blender -b -P blender/build_mall.py -- --res 4096

The dream runs in this order, and so does this file:
  mall (clothing store, fountain, food court, glass lift) -> the lift ride ->
  the endless hall -> the escalator -> the upper level (windows on the sea,
  the cinema, the department store, break room, staff hallway) -> the toilets ->
  hospital corridor -> airport -> the door with daylight round its edges ->
  beach, trolley -> the school.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *      # noqa: E402,F401
from zones_a import build_mall                      # noqa: E402
from zones_b import build_lift, build_hall, build_escalator, build_upper      # noqa: E402
from zones_c import build_bath, build_hospital, build_shore, build_school, build_office     # noqa: E402

WORLD = {"lmRange": LM_RANGE}
t_start = time.time()

for cluster, fn in (("mall", build_mall), ("lift", build_lift), ("hall", build_hall), ("esc", build_escalator), ("upper", build_upper),
                    ("bath", build_bath), ("hosp", build_hospital), ("shore", build_shore), ("school", build_school), ("office", build_office)):
    if want(cluster):
        WORLD[cluster] = fn() or {}

build_zones()
unwrap_atlases()

# sky + sun (the sea is to the south; the sun is high in the south-south-west)
world = bpy.data.worlds.new("sky")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.72, 0.84, 1.0, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun_d = bpy.data.lights.new("sun", "SUN")
sun_d.energy = 4.5
sun_d.color = (1.0, 0.90, 0.74)
sun_d.angle = math.radians(2.0)
sun = bpy.data.objects.new("sun", sun_d)
scene.collection.objects.link(sun)
SUN_ELEV, SUN_AZ = math.radians(47), math.radians(205)
to_sun = Vector((math.sin(SUN_AZ) * math.cos(SUN_ELEV), math.cos(SUN_AZ) * math.cos(SUN_ELEV), math.sin(SUN_ELEV)))
sun.rotation_euler = to_sun.to_track_quat("Z", "Y").to_euler()
WORLD["sun"] = [round(to_sun.x, 4), round(to_sun.z, 4), round(-to_sun.y, 4)]

setup_cycles()
if BAKE:
    # The sand is a plane at height 0 that runs on under everything north of the beach: out of the way of the floors
    # that are at height 0 too, or they are baked with it lying on top of them (black).
    sand = bpy.data.objects.get("sea__unlit")
    if sand: sand.location.z -= 0.06
    bake_atlases()
    if sand: sand.location.z += 0.06
    bake_props()
    WORLD["probes"] = render_probes()

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", "mall.blend"), compress=True)
export_glb()

face_yaw = {"s": 0.0, "n": math.pi, "e": math.pi / 2, "w": -math.pi / 2}      # three.js rotation.y for a +Z-facing plane
WORLD["zones"] = {}
for z in Zone.all:
    d = {"atlas": z.atlas, "kind": z.kind, "probe": z.probe, "cluster": z.cluster,
         "parts": sorted(k for k in z.objs if k not in ("blockers", "ghost")),
         "colliders": [z.R(c) for c in z.colliders],
         "signs": [{"p": z.P(*s["p"]), "w": s["w"], "h": s["h"], "yaw": face_yaw[s["f"]], "c": s["c"], "k": s["k"]} for s in z.signs]}
    if z.period:
        d["period"] = [z.period[0], z.period[1]]
    d.update(z.meta)
    WORLD["zones"][z.name] = d
WORLD["atlases"] = sorted({z.atlas for z in Zone.all if "baked" in z.objs})
with open(os.path.join(OUT, "world.json"), "w") as f:
    json.dump(WORLD, f, separators=(",", ":"))
print("wrote world.json  (%d KiB)   total %.0fs" % (os.path.getsize(os.path.join(OUT, "world.json")) // 1024, time.time() - t_start))
