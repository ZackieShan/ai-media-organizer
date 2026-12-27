"""Generates the spoken lines listed in tools/voice_src/lines.json with Layer (layer.ai; ElevenLabs library voices)
into tools/voice_src/, one mp3 for each. Costs Layer credits; files already there are skipped.

    python3 tools/get_voices.py --estimate        what it would cost
    python3 tools/get_voices.py [name ...]        generate (all, or the ones named; --redo to replace)

Needs LAYER_TOKEN (a Layer personal access token) and LAYER_WORKSPACE (the workspace id). Then run tools/make_voices.py.
"""
import json, os, sys, time, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "voice_src")
API = "https://api.app.layer.ai/api/v2/workspaces/%s/" % os.environ.get("LAYER_WORKSPACE", "")
HEAD = {"Authorization": "Bearer " + os.environ.get("LAYER_TOKEN", ""), "Content-Type": "application/json", "User-Agent": "mall-world-build"}


def call(path, body=None, extra=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, headers={**HEAD, **(extra or {})})
    try:
        return json.load(urllib.request.urlopen(req, timeout=90))
    except urllib.error.HTTPError as e:
        raise SystemExit("%s: %s %s" % (path, e.code, e.read()[:400]))


table = json.load(open(os.path.join(SRC, "lines.json")))


def body(d):
    return {"base_model_id": "eleven-labs-tts-v4", "input": {"prompt": d["text"], "stability": d["stability"], "similarity_boost": 0.8, "speech_language": "en"},
            "reference_sets": [{"set_id": table["voices"][d["voice"]]}], "session_name": "Mall World"}


args = [a for a in sys.argv[1:] if not a.startswith("--")]
todo = {n: d for n, d in table["lines"].items() if (not args or n in args)}
if "--estimate" in sys.argv:
    total = 0.0
    for n, d in todo.items():
        e = call("inference-tools/audio.tts/inferences/estimate", body(d))
        total += e["estimated_price_creative_units"]
    print("%d lines, %.1f of %.0f" % (len(todo), total, e["workspace_balance_creative_units"]))
    raise SystemExit
runs = {}
for n, d in todo.items():
    if os.path.exists(os.path.join(SRC, n + ".mp3")) and "--redo" not in sys.argv:
        continue
    r = call("inference-tools/audio.tts/inferences", body(d), {"Idempotency-Key": "mallworld-%s-%d" % (n, int(time.time()) // 600)})
    runs[n] = r["inference_id"]
    time.sleep(0.8)
for n, rid in runs.items():
    for _ in range(90):
        r = call("inferences/" + rid)
        if r["status"] not in ("in_progress", "queued", "pending"):
            break
        time.sleep(3)
    if r["status"] != "complete" or not r.get("outputs"):
        print("FAILED", n, r["status"], r.get("error_code"), (r.get("error") or "")[:200])
        continue
    data = urllib.request.urlopen(urllib.request.Request(r["outputs"][0]["url"], headers={"User-Agent": "mall-world-build"}), timeout=180).read()
    open(os.path.join(SRC, n + ".mp3"), "wb").write(data)
    print("got", n, len(data))
