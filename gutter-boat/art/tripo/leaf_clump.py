"""leaf_clump.py <leaves.png> <out.png> : a sprig of a couple of dozen leaves on a clear ground, for the crowns of the trees.
Made from the oak and beech off the sheet of leaf pictures, evened out to mid grey so the game can colour it."""
import sys, math, random
import numpy as np
from PIL import Image
sheet = Image.open(sys.argv[1]).convert("RGBA")
cell = sheet.height
dice = random.Random(5)
size = 512
out = Image.new("RGBA", (size, size), (110, 110, 110, 0))
leaves = [sheet.crop((cell * i, 0, cell * (i + 1), cell)) for i in (1, 2, 2)]
spots = []
for i in range(46):
    far = math.sqrt(dice.random()) * 0.36 * size
    turn = dice.random() * math.tau
    spots.append((far, turn))
spots.sort(reverse=True)  # the outer ones first, so the middle lies on top
for far, turn in spots:
    leaf = dice.choice(leaves)
    long = int(size * dice.uniform(0.17, 0.25))
    leaf = leaf.resize((int(long * 0.62), long), Image.LANCZOS)
    px = np.asarray(leaf).astype(np.float32)
    # Deeper ones are darker.
    px[..., :3] = np.clip(px[..., :3] * dice.uniform(0.62, 1.1) * (1.05 - 0.35 * far / (0.36 * size)), 0, 255)
    leaf = Image.fromarray(px.astype(np.uint8)).rotate(-math.degrees(turn) + 90 + dice.uniform(-50, 50) - 180, expand=True, resample=Image.BICUBIC)
    x = size / 2 + math.cos(turn) * far - leaf.width / 2; y = size / 2 + math.sin(turn) * far - leaf.height / 2
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0)); layer.paste(leaf, (int(x), int(y))); out = Image.alpha_composite(out, layer)
px = np.asarray(out).astype(np.float32)
a = px[..., 3] > 127
rgb = px[..., :3].copy(); solid = a.copy()
for _ in range(30):
    total = np.zeros_like(rgb); count = np.zeros(a.shape, np.float32)
    for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        s = np.roll(solid, d, (0, 1)); total += np.roll(rgb, d, (0, 1)) * s[..., None]; count += s
    new = ~solid & (count > 0); rgb[new] = total[new] / count[new][:, None]; solid |= new
grey = rgb.mean(-1, keepdims=True); rgb = np.repeat(grey, 3, -1) * 118 / grey[a].mean()
Image.fromarray(np.concatenate([np.clip(rgb, 0, 255), px[..., 3:]], -1).astype(np.uint8)).save(sys.argv[2])
print("covers %.2f" % a.mean())
