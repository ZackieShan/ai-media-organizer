"""Generates the game's surface materials (carpets, shop shelving, floor and wall tiles, sand, brick) with Layer
(layer.ai) into tools/tex_src/<name>/, one folder per entry of tools/tex_src/tex.json. Each is made in two steps:
a photograph of the surface (the image tool), then that photograph made into a material that repeats, with its
relief and roughness (the material tool). Costs Layer credits, about 7.5 a surface; folders already there are skipped.

    python3 tools/get_tex.py [name ...]          generate (all, or the ones named; --redo to replace)

Needs LAYER_TOKEN (a Layer personal access token) and LAYER_WORKSPACE (the workspace id), and pillow.
"""
import io, json, os, sys, threading, time, urllib.request, urllib.error, zipfile
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "tex_src")
API = "https://api.app.layer.ai/api/v2/workspaces/%s/" % os.environ.get("LAYER_WORKSPACE", "")
HEAD = {"Authorization": "Bearer " + os.environ.get("LAYER_TOKEN", ""), "Content-Type": "application/json", "User-Agent": "mall-world-build"}
KEEP = {"basecolor.png": "color", "normal_gl.png": "normal", "roughness.png": "rough", "ao.png": "ao", "height.png": "height"}


def call(path, body=None, extra=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, headers={**HEAD, **(extra or {})})
    try:
        return json.load(urllib.request.urlopen(req, timeout=90))
    except urllib.error.HTTPError as e:
        raise RuntimeError("%s: %s %s" % (path, e.code, e.read()[:400]))


def run(tool, body, key):
    r = call("inference-tools/%s/inferences" % tool, {**body, "session_name": "Mall World"}, {"Idempotency-Key": key})
    rid = r["inference_id"]
    for _ in range(120):
        time.sleep(6)
        r = call("inferences/" + rid)
        if r["status"] not in ("in_progress", "queued", "pending"):
            break
    if r["status"] != "complete" or not r.get("outputs"):
        raise RuntimeError("%s %s %s" % (r["status"], r.get("error_code"), (r.get("error") or "")[:200]))
    return r["outputs"][0], r.get("actual_price_creative_units") or 0.0


def make(name, d):
    try:
        stamp = int(time.time()) // 600
        photo, c1 = run("image.create", {"base_model_id": "gpt-image-2.6-sunburst", "input": {"prompt": d["photo"], "aspect_ratio": "SQUARE_1K", "quality": "MEDIUM"}},
                        "mallworld-tex-%s-a-%d" % (name, stamp))
        mat, c2 = run("image.generate_pbr_materials", {"base_model_id": "fal-patina-tileable", "input": {
            "prompt": d["material"], "aspect_ratio": "SQUARE_1K", "prompt_enhancement": "OFF", "guidance_file_init_image": [{"file_id": photo["file_id"]}]}},
            "mallworld-tex-%s-b-%d" % (name, stamp))
        data = urllib.request.urlopen(urllib.request.Request(mat["url"], headers={"User-Agent": "mall-world-build"}), timeout=300).read()
        z = zipfile.ZipFile(io.BytesIO(data))
        out = os.path.join(SRC, name)
        os.makedirs(out, exist_ok=True)
        for member, short in KEEP.items():
            Image.open(io.BytesIO(z.read(member))).convert("L" if short in ("rough", "ao", "height") else "RGB").save(os.path.join(out, short + ".jpg"), quality=93)
        print("%-16s %.2f credits" % (name, c1 + c2), flush=True)
    except Exception as e:
        print("FAILED", name, e, flush=True)


todo = json.load(open(os.path.join(SRC, "tex.json")))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
threads = []
for n, d in todo.items():
    if (args and n not in args) or (os.path.exists(os.path.join(SRC, n, "color.jpg")) and "--redo" not in sys.argv):
        continue
    t = threading.Thread(target=make, args=(n, d))
    t.start()
    threads.append(t)
    time.sleep(1.5)
    while sum(x.is_alive() for x in threads) >= 5:
        time.sleep(2)
for t in threads:
    t.join()
