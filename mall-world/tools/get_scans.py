"""Fetch the scanned surfaces the build uses from Poly Haven (polyhaven.com, all CC0) into blender/cache/ph.

    python3 tools/get_scans.py

Each one is a photographed real surface: colour, roughness and normal maps at 2K.
"""
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

SCANS = ["marble_01", "interior_tiles", "terrazzo_tiles", "white_stucco", "painted_plaster_wall", "white_plaster_02", "ceiling_interior",
         "laminate_floor_02", "wood_table_001", "sand_01", "coast_sand_01", "damp_beach_sand", "asphalt_02", "clean_asphalt",
         "concrete_floor_01", "linoleum_brown", "concrete_block_wall", "plastered_wall_04", "dirty_carpet", "granite_tile", "beige_wall_001",
         "walnut_veneer", "painted_brick"]
HDRIS = []
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "blender", "cache", "ph")
RES = sys.argv[1] if len(sys.argv) > 1 else "2k"


def curl(url, path=None):
    cmd = ["curl", "-s", "-f", "-m", "300", "--retry", "3", url]
    if path:
        return subprocess.run(cmd + ["-o", path]).returncode == 0
    return subprocess.run(cmd, capture_output=True, text=True).stdout


def get(i):
    d = json.loads(curl("https://api.polyhaven.com/files/" + i))
    for key, alts in (("diff", ("Diffuse", "diff", "coll1")), ("rough", ("Rough", "rough")), ("nor", ("nor_gl",)), ("ao", ("AO", "ao"))):
        for a in alts:
            if a in d and RES in d[a]:
                path = os.path.join(OUT, "%s_%s.jpg" % (i, key))
                if not (os.path.exists(path) and os.path.getsize(path) > 1000):
                    curl(d[a][RES]["jpg"]["url"], path)
                break
    return i


os.makedirs(OUT, exist_ok=True)
with ThreadPoolExecutor(6) as ex:
    for i in ex.map(get, SCANS):
        print("got", i, flush=True)
