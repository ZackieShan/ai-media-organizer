"""Puts the cut-out masks Poly Haven keeps in separate files into the
plants' pictures, after fit_wild.py has written them.

    python3 -I art/wild/cut_out.py <folder of masks, one <download>.png each> art/models/wild

The colour is bled out past each leaf's edge first, so that no dark line
shows round it.
"""
import os
import sys

from PIL import Image, ImageFilter

PICTURES = {
    "fern_02": "fern_02_diff_1k.png", "weed_plant_02": "weed_plant_02_diff_1k.png",
    "nettle_plant": "nettle_plant_diff_1k.png", "dandelion_01": "dandelion_01_diff_1k.png",
    "shrub_03": "shrub_03_diff_1k.png", "wild_rooibos_bush": "wild_rooibos_bush_diff_1k.png",
}
masks, target = sys.argv[1:3]
for name, picture in PICTURES.items():
    path = os.path.join(target, picture)
    colour = Image.open(path).convert("RGB")
    mask = Image.open(os.path.join(masks, name + ".png")).convert("L").resize(colour.size, Image.LANCZOS)
    solid = mask.point(lambda v: 255 if v > 127 else 0)
    full = colour.copy()
    full.putalpha(solid)
    under = Image.new("RGBA", colour.size, (0, 0, 0, 0))
    for size in (32, 16, 8, 4, 2):
        spread = Image.new("RGBA", colour.size, (0, 0, 0, 0))
        spread.paste(full, (0, 0), solid)
        spread = spread.filter(ImageFilter.GaussianBlur(size))
        red, green, blue, alpha = spread.split()
        lift = [c.point(lambda v: v) for c in (red, green, blue)]
        # Undo the thinning the blur does where there is little to spread.
        merged = Image.merge("RGB", lift)
        pixels, shares = merged.load(), alpha.load()
        for y in range(merged.height):
            for x in range(merged.width):
                share = shares[x, y]
                if share:
                    pixels[x, y] = tuple(min(255, c * 255 // share) for c in pixels[x, y])
        under.paste(merged.convert("RGBA"), (0, 0), alpha.point(lambda v: 255 if v > 6 else 0))
    under.paste(colour, (0, 0), solid)
    done = under.convert("RGB")
    done.putalpha(mask)
    done.save(path)
    print(name, round(sum(mask.histogram()[128:]) / (mask.width * mask.height), 3))
