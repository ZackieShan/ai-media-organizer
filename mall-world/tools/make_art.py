"""Makes the game's pictures, assets/art/*.jpg, from the originals in tools/art_src/ (generated with Layer by
tools/get_art.py): sized for where they hang.

    python3 tools/make_art.py        (needs pillow)
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "art_src")
OUT = os.path.join(HERE, "..", "assets", "art")
os.makedirs(OUT, exist_ok=True)
for f in sorted(os.listdir(SRC)):
    name, ext = os.path.splitext(f)
    if ext.lower() not in (".png", ".jpg", ".jpeg", ".webp"):
        continue
    im = Image.open(os.path.join(SRC, f)).convert("RGB")
    side = 1024 if name.startswith("poster") else 1920 if name == "title" else 512
    if name == "title":
        w, h = im.size                                   # a wide strip for the title page
        im = im.crop((0, int(h * 0.20), w, int(h * 0.20) + int(w * 0.36)))
    im.thumbnail((side, side), Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".jpg"), quality=88)
    print(name, im.size)
