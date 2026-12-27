"""Fits Poly Haven's scanned plants, rocks and logs to the game.

    blender -b --python art/wild/fit_wild.py -- <folder of downloads> art/models/wild

Each download is its glTF at 1k, in a folder of its own name. Every piece
is stood on the ground at its middle, thinned to the number of faces given
here, and written as a glTF that shares its pictures with the other pieces
cut from the same download. All are CC0 (see art/models/wild/README.md).
"""
import os
import sys

import bpy
from mathutils import Vector

# name in the game: (download, the piece's name in it, faces to keep, size of its pictures, how much of it is sunk)
PIECES = {
    "fern_a": ("fern_02", "fern_02_b", 0, 512, 0.0),
    "fern_b": ("fern_02", "fern_02_d", 0, 512, 0.0),
    "weed_a": ("weed_plant_02", "weed_plant_02_a_LOD0", 1500, 512, 0.0),
    "weed_b": ("weed_plant_02", "weed_plant_02_b_LOD0", 1200, 512, 0.0),
    "nettle": ("nettle_plant", "nettle_plant_tall_a_LOD0", 2500, 512, 0.0),
    "dandelion": ("dandelion_01", "dandelion_01_c_LOD0", 1600, 512, 0.0),
    "sprig": ("shrub_03", "shrub_03_a", 0, 512, 0.0),
    "mossy_log": ("dead_tree_trunk", "dead_tree_trunk", 6000, 1024, 0.0),
    "fallen_log": ("dead_tree_trunk_02", "dead_tree_trunk_02", 9000, 1024, 0.0),
    "tree_stump": ("tree_stump_01", "tree_stump_01", 6000, 1024, 0.15),
    "stream_rock_a": ("rock_moss_set_02", "rock_moss_set_02_rock07", 1800, 1024, 0.0),
    "stream_rock_b": ("rock_moss_set_02", "rock_moss_set_02_rock08", 1800, 1024, 0.0),
    "stream_rock_c": ("rock_moss_set_02", "rock_moss_set_02_rock09", 1800, 1024, 0.0),
    "stream_rock_d": ("rock_moss_set_02", "rock_moss_set_02_rock10", 1800, 1024, 0.0),
    "stream_rock_e": ("rock_moss_set_02", "rock_moss_set_02_rock12", 1800, 1024, 0.0),
    "desert_rock_a": ("namaqualand_boulder_05", "namaqualand_boulder_05", 2600, 1024, 0.0),
    "desert_rock_b": ("namaqualand_boulder_06", "namaqualand_boulder_06", 2600, 1024, 0.0),
    "quiver_tree": ("quiver_tree_01", "quiver_tree_01", 26000, 512, 0.04),
    "bush_a": ("wild_rooibos_bush", "wild_rooibos_bush_a", 0, 512, 0.0),
    "bush_b": ("wild_rooibos_bush", "wild_rooibos_bush_c", 0, 512, 0.0),
}

source, target = sys.argv[sys.argv.index("--") + 1:][:2]
os.makedirs(target, exist_ok=True)
for name, (download, piece, faces, picture, sunk) in PIECES.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(source, download, download + ".gltf"))
    made = bpy.data.objects[piece]
    made.parent = None
    for other in list(bpy.data.objects):
        if other != made:
            bpy.data.objects.remove(other)
    bpy.ops.object.select_all(action="DESELECT")
    made.select_set(True)
    bpy.context.view_layer.objects.active = made
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if faces and len(made.data.polygons) > faces:
        thin = made.modifiers.new("thin", "DECIMATE")
        thin.ratio = faces / sum(len(p.vertices) - 2 for p in made.data.polygons)
        bpy.ops.object.modifier_apply(modifier=thin.name)
    corners = [Vector(v.co) for v in made.data.vertices]
    low = Vector([min(c[i] for c in corners) for i in range(3)])
    high = Vector([max(c[i] for c in corners) for i in range(3)])
    middle = (low + high) * 0.5
    for vertex in made.data.vertices:
        vertex.co -= Vector((middle.x, middle.y, low.z + sunk))
    made.name = made.data.name = name
    for picture_data in bpy.data.images:
        if picture_data.size[0] > picture:
            picture_data.scale(picture, picture)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(target, name + ".gltf"), export_format="GLTF_SEPARATE",
        use_selection=True, export_tangents=True, export_image_format="AUTO", export_yup=True,
    )
    print("FITTED", name, len(made.data.polygons), [round(v, 2) for v in (high - low)])
