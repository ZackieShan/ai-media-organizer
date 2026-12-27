"""Makes the game's pictures, assets/art/*.jpg, from the originals in tools/art_src/ (generated with Layer by
tools/get_art.py): sized for where they hang. The menus' icons (ui_icon_*) become small PNGs with the magenta they
were drawn on cut away, and the page background (ui_tile) is paled and mirrored so that it repeats without a seam.

    python3 tools/make_art.py        (needs pillow)
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "art_src")
OUT = os.path.join(HERE, "..", "assets", "art")
os.makedirs(OUT, exist_ok=True)
# the bathroom's filth: eight stains on one sheet, dark on white, to be multiplied onto whatever they lie on (native/bath.gd)
GRIME = ["drips", "mould", "splat", "ring", "hands", "scratch", "hair", "smear"]
if all(os.path.exists(os.path.join(SRC, "grime_%s.png" % g)) for g in GRIME):
    sheet = Image.new("RGB", (2048, 1024), (255, 255, 255))
    for i, g in enumerate(GRIME):
        im = Image.open(os.path.join(SRC, "grime_%s.png" % g)).convert("RGB").resize((500, 500), Image.LANCZOS)
        im = im.point(lambda v: min(255, int(v * 255 / 246)))          # the paper is white; the stain's edge fades into it
        if g != "drips":                                               # nothing touches the edge of its square
            ed = Image.new("L", im.size, 0)
            ep = ed.load()
            for y in range(500):
                for x in range(500):
                    ep[x, y] = min(255, 12 * min(x, y, 499 - x, 499 - y))
            im = Image.composite(im, Image.new("RGB", im.size, (255, 255, 255)), ed)
        sheet.paste(im, ((i % 4) * 512 + 6, (i // 4) * 512 + (0 if g == "drips" else 6)))
    sheet.save(os.path.join(OUT, "grime.png"))
    print("grime", sheet.size)
for f in sorted(os.listdir(SRC)):
    if f.startswith("grime_"):
        continue
    name, ext = os.path.splitext(f)
    if ext.lower() not in (".png", ".jpg", ".jpeg", ".webp"):
        continue
    im = Image.open(os.path.join(SRC, f)).convert("RGB")
    if name.startswith("ui_icon"):
        px = im.load()
        a = Image.new("L", im.size, 255)
        ap = a.load()
        for y in range(im.height):
            for x in range(im.width):
                r, g, b = px[x, y]
                if r > 170 and b > 170 and g < 110:
                    ap[x, y] = 0
        box = a.getbbox()
        side = max(box[2] - box[0], box[3] - box[1])
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        im.putalpha(a)
        sq.paste(im.crop(box), ((side - (box[2] - box[0])) // 2, (side - (box[3] - box[1])) // 2))
        sq = sq.resize((48, 48), Image.NEAREST)
        sq.save(os.path.join(OUT, name + ".png"))
        print(name, sq.size)
        continue
    if name == "ui_tile":
        t = im.crop((256, 256, 768, 768)).resize((192, 192), Image.LANCZOS)
        t = Image.blend(t, Image.new("RGB", t.size, (255, 255, 255)), 0.45)
        m = Image.new("RGB", (384, 384))
        m.paste(t, (0, 0))
        m.paste(t.transpose(Image.FLIP_LEFT_RIGHT), (192, 0))
        m.paste(m.crop((0, 0, 384, 192)).transpose(Image.FLIP_TOP_BOTTOM), (0, 192))
        m.save(os.path.join(OUT, name + ".png"))
        print(name, m.size)
        continue
    side = 1024 if name.startswith("poster") else 1920 if name == "title" else 512
    if name == "title":
        w, h = im.size                                   # a wide strip for the title page
        im = im.crop((0, int(h * 0.20), w, int(h * 0.20) + int(w * 0.36)))
    im.thumbnail((side, side), Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".jpg"), quality=88)
    print(name, im.size)
