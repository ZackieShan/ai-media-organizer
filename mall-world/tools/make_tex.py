"""Makes the game's surface textures, assets/tex/, from the materials in tools/tex_src/<name>/ (generated with Layer
by tools/get_tex.py; listed in tools/tex_src/tex.json). For each surface: a colour map per material that uses it,
brought to that material's colour so the baked light still fits ("tint": each channel to the old average, for
plain surfaces; "mean": brightness only, for patterned ones; "light": to a given brightness), and a normal map and
an occlusion/roughness/metal map shared by all of them. The game puts them on by material name (assets/tex/tex.json,
read by native/world.gd).

    python3 tools/make_tex.py        (needs pillow and numpy)
"""
import json, os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "tex_src")
OUT = os.path.join(HERE, "..", "assets", "tex")
os.makedirs(OUT, exist_ok=True)
LUM = np.array([0.2126, 0.7152, 0.0722])


def load(folder, name, mode, rep, size):
    im = Image.open(os.path.join(SRC, folder, name + ".jpg")).convert(mode)
    if rep > 1:
        w, h = im.size
        big = Image.new(mode, (w * rep, h * rep))
        for x in range(rep):
            for y in range(rep):
                big.paste(im, (x * w, y * h))
        im = big
    return np.asarray(im.resize((size, size), Image.LANCZOS), np.float32) / 255.0


def save(a, name, q=90):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name), quality=q)


table = {}
for name, d in json.load(open(os.path.join(SRC, "tex.json"))).items():
    if not os.path.exists(os.path.join(SRC, name, "color.jpg")):
        print("missing", name)
        continue
    rep, size = d.get("rep", 1), d.get("size", 1024)
    col = load(name, "color", "RGB", rep, size)
    ao = load(name, "ao", "L", rep, size)
    rough = load(name, "rough", "L", rep, size)
    col = col * (1.0 - 0.5 * (1.0 - ao[..., None]))            # the shader has no use for occlusion: it goes into the colour
    rough = np.clip(rough / max(rough.mean(), 1e-3) * d.get("rough", 0.7), 0.04, 1.0)
    save(np.dstack([ao, rough, np.zeros_like(ao)]), name + "_orm.jpg")
    save(load(name, "normal", "RGB", rep, size), name + "_n.jpg", 92)
    for mat, how in d["use"].items():
        c = col
        if "tint" in how:
            c = col * (np.array(how["tint"]) / col.reshape(-1, 3).mean(0))
        elif "mean" in how or "light" in how:
            want = how["light"] if "light" in how else float(np.dot(how["mean"], LUM))
            c = col * (want / float(np.dot(col.reshape(-1, 3).mean(0), LUM)))
        save(c, mat + "_c.jpg")
        table[mat] = {"c": mat + "_c.jpg", "n": name + "_n.jpg", "orm": name + "_orm.jpg"}
        print("%-16s %-16s %d  mean %s" % (mat, name, size, np.round(np.clip(c, 0, 1).reshape(-1, 3).mean(0), 3)))
json.dump(table, open(os.path.join(OUT, "tex.json"), "w"), indent=1)
