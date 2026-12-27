"""Generates the game's recorded sounds with Layer (layer.ai) into tools/sfx_src/, one file per entry of
tools/sfx_src/sounds.json. Costs Layer credits; files already there are skipped.

    python3 tools/get_sfx.py --estimate          what it would cost
    python3 tools/get_sfx.py [name ...]          generate (all, or the ones named; --redo to replace)

Needs LAYER_TOKEN (a Layer personal access token) and LAYER_WORKSPACE (the workspace id).
"""
import json, os, sys, time, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "sfx_src")
API = "https://api.app.layer.ai/api/v2/workspaces/%s/" % os.environ.get("LAYER_WORKSPACE", "")
HEAD = {"Authorization": "Bearer " + os.environ.get("LAYER_TOKEN", ""), "Content-Type": "application/json", "User-Agent": "mall-world-build"}
MODEL = {"sfx": "eleven-labs-sound-effects-v3", "music": "eleven-labs-music"}


def call(path, body=None, extra=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, headers={**HEAD, **(extra or {})})
    try:
        return json.load(urllib.request.urlopen(req, timeout=90))
    except urllib.error.HTTPError as e:
        raise SystemExit("%s: %s %s" % (path, e.code, e.read()[:400]))


def body(d):
    inp = {"prompt": d["prompt"], "duration_seconds": d["seconds"]}
    if d["kind"] == "sfx" and d.get("loop"):
        inp["loop"] = True
    if d["kind"] == "music":
        inp["instrumental"] = True
    return {"base_model_id": MODEL[d["kind"]], "input": inp, "session_name": "Mall World"}


sounds = json.load(open(os.path.join(SRC, "sounds.json")))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
todo = {n: d for n, d in sounds.items() if (not args or n in args)}
if "--estimate" in sys.argv:
    total = 0.0
    for n, d in todo.items():
        e = call("inference-tools/audio.%s/inferences/estimate" % d["kind"], body(d))
        total += e["estimated_price_creative_units"]
        print("%-14s %6.2f" % (n, e["estimated_price_creative_units"]))
    print("total %.1f of %.0f" % (total, e["workspace_balance_creative_units"]))
    raise SystemExit
runs = {}
for n, d in todo.items():
    if os.path.exists(os.path.join(SRC, n + ".mp3")) and "--redo" not in sys.argv:
        continue
    r = call("inference-tools/audio.%s/inferences" % d["kind"], body(d), {"Idempotency-Key": "mallworld-%s-%d" % (n, int(time.time()) // 600)})
    runs[n] = r["inference_id"]
    print("started", n)
    time.sleep(1.0)
for n, rid in runs.items():
    for _ in range(90):
        r = call("inferences/" + rid)
        if r["status"] not in ("in_progress", "queued", "pending"):
            break
        time.sleep(6)
    if r["status"] != "complete" or not r.get("outputs"):
        print("FAILED", n, r["status"], r.get("error_code"), (r.get("error") or "")[:200])
        continue
    data = urllib.request.urlopen(urllib.request.Request(r["outputs"][0]["url"], headers={"User-Agent": "mall-world-build"}), timeout=180).read()
    open(os.path.join(SRC, n + ".mp3"), "wb").write(data)
    print("%-14s %7d bytes  %.2f credits" % (n, len(data), r.get("actual_price_creative_units") or 0))
