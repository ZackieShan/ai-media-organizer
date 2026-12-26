#!/usr/bin/env python3
"""Fetch the scanned furniture for the back office from Poly Haven (CC0, polyhaven.com) as glTF,
into assets/models/<name>/.   python3 tools/get_models.py [--res 1k] [name ...]"""
import json, os, sys, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "models")
# what stands in the office (see blender/zones_c.py, build_office)
MODELS = ["metal_office_desk", "modern_arm_chair_01", "SchoolChair_01", "SchoolDesk_01", "steel_frame_shelves_01",
          "cardboard_box_01", "wall_clock", "desk_lamp_arm_01", "clipboard", "office_notepads", "stationery_supplies",
          "vintage_stapler", "cassette_player", "television_02", "industrial_storage_cart", "book_encyclopedia_set_01",
          "fire_alarm", "projector_screen", "vintage_video_camera"]


def get(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "mall-world-build"})
    with urllib.request.urlopen(req, timeout=120) as r, open(path + ".part", "wb") as f:
        f.write(r.read())
    os.replace(path + ".part", path)


def main():
    args = sys.argv[1:]
    res = "1k"
    if "--res" in args:
        i = args.index("--res"); res = args[i + 1]; del args[i:i + 2]
    out = OUT
    if "--out" in args:
        i = args.index("--out"); out = args[i + 1]; del args[i:i + 2]
    for name in (args or MODELS):
        req = urllib.request.Request("https://api.polyhaven.com/files/" + name, headers={"User-Agent": "mall-world-build"})
        files = json.load(urllib.request.urlopen(req, timeout=60))
        g = files["gltf"][res if res in files["gltf"] else sorted(files["gltf"])[0]]["gltf"]
        d = os.path.join(out, name)
        get(g["url"], os.path.join(d, name + ".gltf"))
        size = g.get("size", 0)
        for rel, inc in g.get("include", {}).items():
            get(inc["url"], os.path.join(d, rel))
            size += inc.get("size", 0)
        print("%-32s %6.1f MiB" % (name, size / 2 ** 20), flush=True)


if __name__ == "__main__":
    main()
