"""
Shared machinery for the Mall World build: procedural textures, materials,
geometry accumulation, zones, lightmap + vertex baking, reflection probes and
export.  Imported by build_mall.py (``from lib import *``).

Blender axes: +X east, +Y north, +Z up.  The ocean is always to the south (-Y).
three.js axes: (x, z, -y).
"""
import bpy, bmesh, addon_utils
import numpy as np
import json, math, os, random, sys, time
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]


def arg(name, default, cast=int):
    return cast(argv[argv.index(name) + 1]) if name in argv else default


RES = arg("--res", 4096)
SAMPLES = arg("--samples", 64)
PROBE_RES = arg("--probe-res", 512)
PROBE_SAMPLES = arg("--probe-samples", 48)
BAKE = "--no-bake" not in argv
ONLY = set(arg("--only", "", str).split(",")) - {""}
ATLASES = set(arg("--atlases", "", str).split(",")) - {""}     # bake these lightmaps only; the files of the others are kept
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
CACHE = os.path.join(ROOT, "blender", "cache")
os.makedirs(OUT, exist_ok=True)
os.makedirs(CACHE, exist_ok=True)
random.seed(1984)
rng = np.random.default_rng(1984)

T = 0.3          # wall thickness
TOP = 5.8        # default wall top
LM_RANGE = 4.0   # lightmap stores light / LM_RANGE

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("cycles")
addon_utils.enable("io_scene_gltf2")
scene = bpy.context.scene

# --------------------------------------------------------------------------
# procedural textures (numpy; everything tiles)
# --------------------------------------------------------------------------


def fbm(n, beta=2.0, seed=0, lo=1.0, hi=None, m=None):
    """Tileable 1/f noise in 0..1."""
    m = m or n
    r = np.random.default_rng(seed)
    fy = (np.fft.fftfreq(n) * n)[:, None]
    fx = (np.fft.fftfreq(m) * m)[None, :]
    k = np.hypot(fx, fy)
    amp = np.where(k >= lo, 1.0 / np.maximum(k, 1e-6) ** (beta / 2), 0.0)
    if hi:
        amp[k > hi] = 0
    a = np.fft.ifft2(amp * np.exp(2j * np.pi * r.random((n, m)))).real
    a -= a.min()
    a /= max(a.max(), 1e-9)
    return a.astype(np.float32)


def gblur(a, sigma):
    fy = np.fft.fftfreq(a.shape[0])[:, None]
    fx = np.fft.fftfreq(a.shape[1])[None, :]
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx ** 2 + fy ** 2))
    if a.ndim == 3:
        g = g[..., None]
    return np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * g, axes=(0, 1)).real.astype(np.float32)


def normal_from_height(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    return np.dstack([-dx / l * 0.5 + 0.5, dy / l * 0.5 + 0.5, 1 / l * 0.5 + 0.5]).astype(np.float32)


def C(c):
    return np.array(c, np.float32)


def t_tiles(n, count, base, grout, var=0.04, gw=2.0, rough=0.28, seed=0, mott=0.03, wear=0.25, hue=0.012, alt=None):
    """Square ceramic tiles with grout, per-tile tone, smudged gloss."""
    r = np.random.default_rng(seed)
    s = n / count
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    ty, tx = (yy // s).astype(int) % count, (xx // s).astype(int) % count
    tone = r.uniform(-var, var, (count, count))[ty, tx]
    tint = r.normal(0, hue, (count, count, 3))[ty, tx]
    basec = C(base) * np.ones((n, n, 1), np.float32)
    if alt is not None:
        basec = np.where((((ty + tx) % 2) == 1)[..., None], C(alt), basec)
    alb = basec * (1 + tone[..., None]) + tint
    alb += (fbm(n, 2.4, seed + 1)[..., None] - 0.5) * mott * 2
    alb += (fbm(n, 0.6, seed + 2)[..., None] - 0.5) * 0.02
    d = np.minimum(np.minimum(xx % s, s - xx % s), np.minimum(yy % s, s - yy % s))
    gm = np.clip(1 - (d - gw * 0.5) / 1.2, 0, 1)
    alb = alb * (1 - gm[..., None]) + C(grout) * gm[..., None] * (0.85 + 0.3 * fbm(n, 1.5, seed + 3)[..., None])
    height = np.clip(d / (gw * 1.5 + 1), 0, 1)
    smudge = fbm(n, 2.2, seed + 4)
    ro = rough * (0.75 + wear * 2 * smudge) + 0.04 * fbm(n, 0.8, seed + 5)
    ro = ro * (1 - gm) + 0.85 * gm
    return {"albedo": alb, "rough": ro, "normal": normal_from_height(gblur(height, 0.7), 2.2)}


def t_speckle(n, base, colors, density=0.02, grain=0.03, rough=None, seams=0, seed=0, blob=0.0, wear=0.25):
    """Speckled sheet: terrazzo (blob > 0) or vinyl composition tile."""
    alb = np.ones((n, n, 3), np.float32) * C(base)
    alb += (fbm(n, 0.3, seed)[..., None] - 0.5) * grain * 2
    alb += (fbm(n, 2.6, seed + 9)[..., None] - 0.5) * 0.04
    for k, c in enumerate(colors):
        f = fbm(n, 0.2 if not blob else 1.2, seed + 20 + k, lo=2 if not blob else n / (blob * 6), hi=None if not blob else n / blob)
        thr = np.quantile(f, 1 - density)
        m = np.clip((f - thr) / max(1e-6, (f.max() - thr) * 0.15), 0, 1)[..., None]
        alb = alb * (1 - m) + C(c) * m
    out = {"albedo": alb}
    h = np.zeros((n, n), np.float32)
    if seams:
        s = n / seams
        yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
        d = np.minimum(np.minimum(xx % s, s - xx % s), np.minimum(yy % s, s - yy % s))
        gm = np.clip(1 - d / 1.2, 0, 1)
        alb *= (1 - 0.35 * gm[..., None])
        r = np.random.default_rng(seed + 5)
        tone = r.uniform(-0.025, 0.025, (seams, seams))[(yy // s).astype(int) % seams, (xx // s).astype(int) % seams]
        alb *= (1 + tone[..., None])
        h = 1 - gm
        out["normal"] = normal_from_height(gblur(h, 0.6), 1.2)
        out["albedo"] = alb
    if rough is not None:
        ro = rough * (0.7 + wear * 2.4 * fbm(n, 2.3, seed + 4)) + 0.03 * fbm(n, 0.6, seed + 6)
        out["rough"] = ro
    return out


def t_carpet(n, base, alt=None, pattern=None, seed=0, fibre=0.10):
    if pattern is not None and pattern.ndim == 3:
        alb = pattern.astype(np.float32).copy()
    else:
        alb = np.ones((n, n, 3), np.float32) * C(base)
        if pattern is not None:
            alb = alb * (1 - pattern[..., None]) + C(alt) * pattern[..., None]
    alb *= (1 + (fbm(n, 0.0, seed)[..., None] - 0.5) * fibre * 4)
    alb *= (1 + (fbm(n, 2.5, seed + 1)[..., None] - 0.5) * 0.12)       # traffic wear
    return {"albedo": alb}


def carpet_dept(n):
    """Dated department-store carpet: mauve field, small teal and cream motifs on a diagonal grid."""
    a = np.ones((n, n, 3), np.float32) * C((0.42, 0.27, 0.33))
    yy, xx = np.mgrid[0:n, 0:n]
    s = n // 8
    u, v = (xx + yy) % s, (xx - yy) % s
    a[(np.abs(u - s // 2) < 2)] = C((0.36, 0.22, 0.29))
    a[(np.abs(v - s // 2) < 2)] = C((0.36, 0.22, 0.29))
    cx, cy = (xx % s) - s // 2, (yy % s) - s // 2
    odd = ((xx // s) + (yy // s)) % 2 == 0
    a[(np.abs(cx) + np.abs(cy) < 7) & odd] = C((0.25, 0.42, 0.42))
    a[(np.maximum(np.abs(cx), np.abs(cy)) < 4) & ~odd] = C((0.72, 0.64, 0.52))
    return a


def carpet_airport(n):
    """Airport carpet: navy field with a broken stripe and confetti dashes."""
    a = np.ones((n, n, 3), np.float32) * C((0.13, 0.17, 0.27))
    yy, xx = np.mgrid[0:n, 0:n]
    s = n // 4
    for (off, col) in ((0, (0.50, 0.20, 0.22)), (s // 3, (0.62, 0.52, 0.30)), (2 * s // 3, (0.20, 0.38, 0.42))):
        m = (((xx + off) % s) < 5) & (((yy + off * 3) % (s // 2)) < s // 3)
        a[m] = C(col)
        m = (((yy + off * 2) % s) < 4) & (((xx + off * 5) % (s // 2)) < s // 4)
        a[m] = C(col)
    return a


def carpet_arcade(n):
    a = np.ones((n, n, 3), np.float32) * C([0.05, 0.04, 0.10])
    neon = [(0.9, 0.2, 0.6), (0.1, 0.75, 0.8), (0.9, 0.75, 0.1), (0.45, 0.28, 0.9), (0.2, 0.85, 0.45)]
    yy, xx = np.mgrid[0:n, 0:n]
    r = np.random.default_rng(7)
    for _ in range(46):
        cx, cy = r.integers(0, n, 2)
        c = neon[r.integers(0, len(neon))]
        kind = r.integers(0, 3)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                dx, dy = xx - cx - ox, yy - cy - oy
                if kind == 0:
                    m = np.abs(np.hypot(dx, dy) - 13) < 2.5
                elif kind == 1:
                    m = (np.abs(dy - 7 * np.sign(np.sin(dx * 0.35))) < 2.2) & (np.abs(dx) < 26)
                else:
                    m = (dy > -11) & (dy < 11) & (np.abs(dx) < (dy + 11) * 0.6) & ~((dy > -7) & (dy < 8) & (np.abs(dx) < (dy + 7) * 0.45))
                a[m] = c
    return a


def t_ceiling(n, seed=0):
    """2x2 acoustic tiles: fissures, pinholes, T-bar grid."""
    a = np.ones((n, n, 3), np.float32) * C((0.86, 0.85, 0.81))
    f = fbm(n, 1.0, seed, lo=6, m=n)
    f2 = np.roll(fbm(n, 0.4, seed + 1, lo=20), 3, 1)
    fiss = (f > np.quantile(f, 0.93)) & (f2 > 0.45)
    a[fiss] *= 0.62
    r = np.random.default_rng(seed + 2)
    pin = r.random((n, n)) > 0.985
    a[pin] *= 0.7
    a *= (1 + (fbm(n, 2.5, seed + 3)[..., None] - 0.5) * 0.05)
    s = n // 2
    yy, xx = np.mgrid[0:n, 0:n]
    d = np.minimum(np.minimum(xx % s, s - xx % s), np.minimum(yy % s, s - yy % s))
    bar = d < n / 512 * 5
    a[bar] = C((0.90, 0.90, 0.88))
    a[(d >= n / 512 * 5) & (d < n / 512 * 7)] *= 0.78
    h = np.where(bar, 0.0, 1.0).astype(np.float32) - fiss * 0.5
    return {"albedo": a, "normal": normal_from_height(gblur(h, 0.8), 1.5)}


def t_wall(w, h, base, v_metres=12.0, seed=0, band=None, scuff=0.5):
    """Painted wall, v maps to height: baseboard, scuffs low down, faint roller mottle."""
    a = np.ones((h, w, 3), np.float32) * C(base)
    a *= (1 + (fbm(h, 2.2, seed, m=w)[..., None] - 0.5) * 0.05)
    a *= (1 + (fbm(h, 0.3, seed + 1, m=w)[..., None] - 0.5) * 0.02)
    z = (h - 1 - np.arange(h))[:, None] / h * v_metres              # metres above the floor
    sc = np.clip(1 - np.abs(z - 0.45) / 0.5, 0, 1) * fbm(h, 1.6, seed + 2, m=w) * scuff
    a *= (1 - 0.22 * sc[..., None])
    if band:
        z0, z1, col = band
        m = ((z >= z0) & (z < z1)).astype(np.float32)[..., None] * np.ones((1, w, 1), np.float32)
        a = a * (1 - m) + C(col) * m * (1 + (fbm(h, 2.2, seed + 3, m=w)[..., None] - 0.5) * 0.05)
    base_m = (z < 0.11).astype(np.float32)[..., None] * np.ones((1, w, 1), np.float32)
    a = a * (1 - base_m) + C((0.16, 0.14, 0.13)) * base_m
    return {"albedo": a}


def t_blocks(w, h, base, lower, v_metres=4.8, seed=0):
    """Painted cinder block, two-tone, v maps to height (school, hospital back rooms)."""
    a = np.ones((h, w, 3), np.float32) * C(base)
    yy, xx = np.mgrid[0:h, 0:w]
    z = (h - 1 - yy) / h * v_metres
    a[z < 1.25] = C(lower)
    a[(z >= 1.25) & (z < 1.30)] = C(lower) * 0.7
    rows = 24
    rh = h / rows
    row = (yy / rh).astype(int)
    bw = w / 5
    xo = xx + (row % 2) * bw / 2
    d = np.minimum(np.minimum(yy % rh, rh - yy % rh), np.minimum(xo % bw, bw - xo % bw))
    gm = np.clip(1 - d / 1.6, 0, 1)
    a *= (1 - 0.16 * gm[..., None])
    a *= (1 + (fbm(h, 1.2, seed, m=w)[..., None] - 0.5) * 0.06)
    a[z < 0.10] = C((0.12, 0.12, 0.12))
    hh = (1 - gm) + (fbm(h, 0.2, seed + 1, m=w) - 0.5) * 0.25
    ro = 0.34 + 0.2 * fbm(h, 1.8, seed + 2, m=w) + 0.3 * gm
    return {"albedo": a, "normal": normal_from_height(gblur(hh.astype(np.float32), 0.7), 1.6), "rough": ro}


def t_bath(w, h, v_metres=2.4, seed=0, floor=False):
    """Small glazed tiles, grimy: stains, dark grout, rust runs.  Walls map v to height."""
    cols = 24 if not floor else 32
    rows = cols * h // w
    s = w / cols
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.random.default_rng(seed)
    tone = r.uniform(-0.05, 0.05, (rows, cols))[(yy // s).astype(int) % rows, (xx // s).astype(int) % cols]
    base = C((0.74, 0.74, 0.68)) if not floor else C((0.52, 0.50, 0.44))
    a = np.ones((h, w, 3), np.float32) * base * (1 + tone[..., None])
    if not floor:
        z = (h - 1 - yy) / h * v_metres
        bandm = ((z > 1.3) & (z < 1.5))[..., None]
        a = np.where(bandm, C((0.36, 0.50, 0.44)) * (1 + tone[..., None]), a)
    d = np.minimum(np.minimum(xx % s, s - xx % s), np.minimum(yy % s, s - yy % s))
    gm = np.clip(1 - (d - 0.6) / 1.0, 0, 1)
    grime = fbm(h, 2.4, seed + 1, m=w)
    blot = np.clip((fbm(h, 1.8, seed + 2, m=w) - 0.55) * 4, 0, 1)
    a = a * (1 - gm[..., None]) + C((0.20, 0.18, 0.14)) * gm[..., None]
    a *= (1 - 0.45 * blot[..., None] * C((0.7, 0.85, 1.0)))             # yellow-brown staining
    a *= (0.80 + 0.3 * grime[..., None])
    if not floor:
        runs = np.clip((fbm(h, 0.6, seed + 3, lo=1, m=w)[0:1, :] - 0.62) * 6, 0, 1)       # vertical streaks
        fall = np.clip((h - 1 - yy) / h * 1.6, 0, 1) * np.clip(yy / h * 6, 0, 1)
        a *= (1 - 0.35 * (runs * fall)[..., None] * C((0.5, 0.8, 1.0)))
    ro = 0.22 + 0.5 * blot + 0.25 * grime
    ro = ro * (1 - gm) + 0.9 * gm
    hh = np.clip(d / 2.2, 0, 1)
    return {"albedo": a, "rough": ro, "normal": normal_from_height(gblur(hh, 0.6), 2.0)}


def t_wood(n, base, seed=0, planks=6):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    g = fbm(n, 2.0, seed, m=n)
    grain = np.sin((yy + g * 90) * 0.55) * 0.5 + 0.5
    grain = gblur(grain.astype(np.float32), 0.6)
    fine = fbm(n, 0.4, seed + 1)
    a = C(base) * (0.82 + 0.25 * grain[..., None] + 0.12 * (fine[..., None] - 0.5))
    s = n / planks
    d = np.minimum(yy % s, s - yy % s)
    r = np.random.default_rng(seed)
    tone = r.uniform(-0.07, 0.07, planks)[(yy // s).astype(int) % planks]
    a *= (1 + tone[..., None])
    a *= (1 - 0.5 * np.clip(1 - d / 1.3, 0, 1)[..., None])
    return {"albedo": a, "rough": 0.42 + 0.2 * fine}


def t_metal(n, base, seed=0):
    streak = fbm(n, 1.2, seed, m=8)
    streak = np.repeat(streak, n // 8, axis=1)[:, :n]
    a = C(base) * (0.9 + 0.2 * streak[..., None])
    return {"albedo": a, "rough": 0.28 + 0.25 * streak}


def t_shelf(n, seed=0, kind="boxes"):
    """A wall of stocked shelves seen straight on: five boards of products with a little depth shading."""
    r = np.random.default_rng(seed)
    a = np.ones((n, n, 3), np.float32) * 0.10
    rows = 5
    rh = n // rows
    pals = {
        "boxes": [(0.75, 0.25, 0.22), (0.85, 0.72, 0.30), (0.25, 0.48, 0.62), (0.30, 0.56, 0.40), (0.70, 0.42, 0.58), (0.82, 0.52, 0.26), (0.84, 0.82, 0.76), (0.24, 0.27, 0.45)],
        "books": [(0.45, 0.12, 0.12), (0.15, 0.25, 0.38), (0.75, 0.68, 0.50), (0.18, 0.32, 0.22), (0.55, 0.38, 0.18), (0.10, 0.10, 0.12), (0.80, 0.78, 0.72), (0.50, 0.20, 0.35)],
        "candles": [(0.86, 0.80, 0.66), (0.70, 0.36, 0.20), (0.56, 0.20, 0.18), (0.82, 0.62, 0.36), (0.46, 0.30, 0.20), (0.80, 0.74, 0.50), (0.52, 0.42, 0.52)],
        "clothes": [(0.80, 0.78, 0.72), (0.20, 0.28, 0.42), (0.62, 0.20, 0.22), (0.30, 0.44, 0.38), (0.78, 0.64, 0.40), (0.12, 0.12, 0.14), (0.66, 0.50, 0.58)],
        "records": [(0.10, 0.10, 0.11), (0.70, 0.20, 0.25), (0.25, 0.35, 0.60), (0.85, 0.75, 0.35), (0.60, 0.60, 0.60), (0.35, 0.20, 0.45)],
    }
    pal = pals[kind]
    for row in range(rows):
        y0 = row * rh
        a[y0:y0 + rh] = np.linspace(0.05, 0.14, rh)[:, None, None]            # shadow under each board
        x = 3
        while x < n - 8:
            if kind == "books":
                w = int(r.integers(5, 13)); h = int(r.integers(int(rh * 0.55), rh - 12))
            elif kind == "clothes":
                w = int(r.integers(28, 46)); h = int(r.integers(int(rh * 0.18), int(rh * 0.5)))
            elif kind == "records":
                w = int(r.integers(3, 6)); h = int(rh * 0.72)
            else:
                w = int(r.integers(14, 34)); h = int(r.integers(rh // 2, rh - 16))
            c = C(pal[r.integers(0, len(pal))]) * r.uniform(0.7, 1.0)
            x1 = min(x + w, n)
            blk = np.ones((h, x1 - x, 3), np.float32) * c
            blk *= np.linspace(0.92, 1.05, x1 - x)[None, :, None]              # a little form
            if kind in ("boxes", "candles") and h > 20:
                lab = slice(h // 3, h // 3 + max(3, h // 6))
                blk[lab] = blk[lab] * 0.4 + C((0.85, 0.83, 0.78)) * 0.6 * r.uniform(0.6, 1)
            a[y0 + rh - h - 5:y0 + rh - 5, x:x1] = blk
            x += w + int(r.integers(1, 4)) + (int(r.integers(0, 40)) if r.random() < 0.06 else 0)
        a[y0 + rh - 5:y0 + rh] = 0.62                                          # the board edge
    a += (fbm(n, 0.5, seed + 1)[..., None] - 0.5) * 0.03
    return {"albedo": a}


def t_gate(n):
    """Roll-down security grille, with alpha."""
    a = np.zeros((n, n, 4), np.float32)
    col = np.array([0.60, 0.60, 0.62, 1], np.float32)
    k = 8
    s = n // k
    for i in range(k):
        a[i * s:i * s + 3, :] = col
        off = (s // 2) if i % 2 else 0
        for j in range(k):
            x = (j * s + off) % n
            a[i * s:(i + 1) * s, x:x + 4] = col * [0.82, 0.82, 0.82, 1]
    return {"albedo": a}


def t_wave(w, h):
    """Frozen wave: dark glassy belly, pale translucent crest, foam on the lip."""
    r = np.random.default_rng(3)
    v = np.linspace(0, 1, h)[:, None]
    deep = C([0.04, 0.17, 0.22]); mid = C([0.08, 0.33, 0.36]); crest = C([0.46, 0.74, 0.69])
    k1 = np.clip(v / 0.55, 0, 1); k2 = np.clip((v - 0.55) / 0.3, 0, 1) ** 1.5
    col = (deep * (1 - k1) + mid * k1) * (1 - k2) + crest * k2
    shade = 1 - 0.45 * np.clip((v - 0.86) / 0.14, 0, 1)
    a = np.repeat((col * shade)[:, None, :], w, axis=1).astype(np.float32)
    streak = np.zeros((h, w), np.float32)
    for _ in range(90):
        x = r.integers(0, w); v0 = r.uniform(0.05, 0.7); ln = r.uniform(0.08, 0.3); wd = r.integers(1, 3)
        r0, r1 = int(v0 * h), int(min(1, v0 + ln) * h)
        for dx in range(wd):
            streak[r0:r1, (x + dx) % w] = r.uniform(0.15, 0.5)
    streak = gblur(streak, 0.8)
    a = a + streak[..., None] * C([0.6, 0.8, 0.8])
    foam = (r.random((h, w)) < np.clip((v - 0.80) * 4.5, 0, 0.92)).astype(np.float32)[..., None]
    a = a * (1 - foam) + foam * C([0.93, 0.95, 0.94])
    haze = C([0.74, 0.79, 0.80])
    a = a * 0.62 + haze * 0.38
    return {"albedo": a[::-1]}


def t_facade(w, h, base, lit=0.0, seed=0, cols=8, rows=8):
    """Building facade with a regular grid of windows; ``lit`` = fraction of lit windows."""
    r = np.random.default_rng(seed)
    a = np.ones((h, w, 3), np.float32) * C(base)
    a *= (1 + (fbm(h, 2.0, seed, m=w)[..., None] - 0.5) * 0.08)
    e = np.zeros((h, w, 3), np.float32)
    cw, ch = w / cols, h / rows
    for i in range(rows):
        for j in range(cols):
            y0, y1 = int(i * ch + ch * 0.25), int(i * ch + ch * 0.80)
            x0, x1 = int(j * cw + cw * 0.18), int(j * cw + cw * 0.82)
            a[y0:y1, x0:x1] = C((0.10, 0.14, 0.17)) * r.uniform(0.7, 1.3)
            if r.random() < lit:
                e[y0:y1, x0:x1] = C((1.0, 0.82, 0.52)) * r.uniform(0.5, 1.0)
    return {"albedo": a, "emit": e}


def t_brick(n, seed=0):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    rows, cols = 16, 6
    rh, bw = n / rows, n / cols
    row = (yy // rh).astype(int)
    xo = xx + (row % 2) * bw / 2
    r = np.random.default_rng(seed)
    tone = r.uniform(-0.12, 0.12, (rows, cols))[row % rows, (xo // bw).astype(int) % cols]
    a = C((0.50, 0.26, 0.20)) * (1 + tone[..., None]) + (fbm(n, 0.8, seed)[..., None] - 0.5) * 0.08
    d = np.minimum(np.minimum(yy % rh, rh - yy % rh), np.minimum(xo % bw, bw - xo % bw))
    gm = np.clip(1 - (d - 1.0) / 1.2, 0, 1)
    a = a * (1 - gm[..., None]) + C((0.62, 0.60, 0.56)) * gm[..., None]
    return {"albedo": a, "normal": normal_from_height(gblur(1 - gm, 0.7), 1.8)}


def t_sand(n, seed=0):
    f = fbm(n, 2.0, seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    ripple = np.sin((yy + f * 120) * 2 * np.pi / (n / 24)) * 0.5 + 0.5
    grain = fbm(n, 0.0, seed + 1)
    a = C((0.80, 0.72, 0.56)) * (0.86 + 0.10 * ripple[..., None] + 0.16 * (grain[..., None] - 0.5) + 0.12 * (f[..., None] - 0.5))
    return {"albedo": a}


def t_water(n, seed=0):
    f = fbm(n, 2.6, seed, lo=2)
    a = C((0.12, 0.36, 0.42)) * (0.75 + 0.5 * f[..., None])
    glint = np.clip((fbm(n, 1.0, seed + 1, lo=8) - 0.62) * 6, 0, 1)
    a += glint[..., None] * 0.25
    return {"albedo": a}


IMG = {}
TEX = {}


def make_image(name, arr, srgb=True):
    arr = np.clip(np.asarray(arr, dtype=np.float32), 0, 1)
    h, w = arr.shape[:2]
    if arr.ndim == 2:
        arr = np.dstack([arr] * 3)
    if arr.shape[2] == 3:
        arr = np.dstack([arr, np.ones((h, w), np.float32)])
    img = bpy.data.images.new(name, w, h, alpha=True)
    if not srgb:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(arr[::-1].ravel())
    img.pack()
    IMG[name] = img
    return img


def texture(name, tset):
    """Register a texture set (albedo [+ rough, normal, emit])."""
    TEX[name] = {}
    for k, a in tset.items():
        if k == "rough":
            orm = np.dstack([np.ones_like(a), a, np.zeros_like(a)])
            TEX[name][k] = make_image(name + "_orm", orm, srgb=False)
        elif k == "normal":
            TEX[name][k] = make_image(name + "_n", a, srgb=False)
        else:
            TEX[name][k] = make_image(name if k == "albedo" else name + "_" + k, a)


SCANS = os.path.join(CACHE, "ph")


def scan(name, to=None, sat=1.0, rough=None, rough_gain=1.0, bump=1.0, contrast=1.0):
    """A photographed surface from Poly Haven (CC0; tools/get_scans.py fetches them): colour, roughness, normal.

    to = mean colour to bring the scan to (its pattern is kept); rough = mean roughness to bring it to."""
    from PIL import Image

    def load(kind):
        path = os.path.join(SCANS, "%s_%s.jpg" % (name, kind))
        if not os.path.exists(path):
            return None
        return np.asarray(Image.open(path).convert("RGB"), np.float32) / 255.0

    d = load("diff")
    if d is None:
        raise SystemExit("scan %s is missing: run python3 tools/get_scans.py" % name)
    lin = np.where(d <= 0.04045, d / 12.92, ((d + 0.055) / 1.055) ** 2.4)
    if to is not None:
        lum = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        lin = lum[..., None] + (lin - lum[..., None]) * sat
        mean = lin.reshape(-1, 3).mean(0)
        if sat == 0.0:
            mean = np.full(3, lum.mean(), np.float32)
        rel = lin / np.maximum(mean, 1e-4)
        rel = 1.0 + (rel - 1.0) * contrast
        lin = np.clip(rel * np.array(to, np.float32), 0, 1)
    out = {"albedo": np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.maximum(lin, 0), 1 / 2.4) - 0.055)}
    r = load("rough")
    if r is not None:
        r = r[..., 0]
        if rough is not None:
            r = rough + (r - r.mean()) * rough_gain
        out["rough"] = np.clip(r, 0.03, 1.0)
    n = load("nor")
    if n is not None:
        if bump != 1.0:
            v = n * 2.0 - 1.0
            v[..., :2] *= bump
            v /= np.linalg.norm(v, axis=2, keepdims=True)
            n = v * 0.5 + 0.5
        out["normal"] = n
    return out


# --------------------------------------------------------------------------
# materials
# --------------------------------------------------------------------------
MATS = {}
TILE = {}      # material -> (u metres, v metres) per UV unit, for world-projected UVs


def mat(name, color=(0.8, 0.8, 0.8), tex=None, tile=1.0, emit=0.0, rough=0.85, metal=0.0, alpha=False, emit_color=None):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if tex:
        ts = TEX[tex]
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = ts["albedo"]
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        if alpha:
            nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        if "rough" in ts:
            o = nt.nodes.new("ShaderNodeTexImage"); o.image = ts["rough"]
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(o.outputs["Color"], sep.inputs["Color"])
            nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
            nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
        if "normal" in ts:
            nimg = nt.nodes.new("ShaderNodeTexImage"); nimg.image = ts["normal"]
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(nimg.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
        if "emit" in ts:
            e = nt.nodes.new("ShaderNodeTexImage"); e.image = ts["emit"]
            nt.links.new(e.outputs["Color"], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = emit or 1.0
            emit = 0
    if emit:
        b.inputs["Emission Color"].default_value = (*(emit_color or color), 1)
        b.inputs["Emission Strength"].default_value = emit
    MATS[name] = m
    TILE[name] = tile if isinstance(tile, tuple) else (tile, tile)
    return m


# --------------------------------------------------------------------------
# geometry accumulation
# --------------------------------------------------------------------------


class Geo:
    """Collects quads/primitives, then becomes one Blender mesh object."""

    def __init__(self, name, zone=None):
        self.name = name
        self.zone = zone
        self.off = Vector(zone.off) if zone else Vector((0, 0, 0))
        self.verts, self.faces, self.uvs, self.fmat, self.smooth = [], [], [], [], []
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def poly(self, pts, m, uvs=None, smooth=False, two_sided=False):
        """pts counter-clockwise seen from the visible side (zone-local coordinates)."""
        n = len(self.verts)
        ox, oy, oz = self.off
        self.verts += [(p[0] + ox, p[1] + oy, p[2] + oz) for p in pts]
        self.faces.append(list(range(n, n + len(pts))))
        if uvs is None:
            a, b, c = Vector(pts[0]), Vector(pts[1]), Vector(pts[2])
            nrm = (b - a).cross(c - a)
            ax = max(range(3), key=lambda i: abs(nrm[i]))
            su, sv = TILE[m]
            if ax == 2:
                uvs = [(p[0] / su, p[1] / sv) for p in pts]
            elif ax == 0:
                uvs = [(p[1] / su, p[2] / sv) for p in pts]
            else:
                uvs = [(p[0] / su, p[2] / sv) for p in pts]
        self.uvs.append(list(uvs))
        self.fmat.append(self._mi(m))
        self.smooth.append(smooth)
        if two_sided:
            self.poly(list(pts)[::-1], m, uvs=list(uvs)[::-1], smooth=smooth)

    def box(self, x0, y0, z0, x1, y1, z1, m, skip="", mats=None, solid=False):
        """Axis-aligned box. skip: any of 'x-','x+','y-','y+','z-','z+'.
        mats: optional per-face override dict. solid: add a collider."""
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        z0, z1 = min(z0, z1), max(z0, z1)
        F = {
            "x-": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
            "x+": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "y-": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "y+": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
            "z-": [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)],
            "z+": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
        }
        for k, pts in F.items():
            if k in skip:
                continue
            self.poly(pts, (mats or {}).get(k, m))
        if solid:
            collide(x0, y0, x1, y1)

    def rect_up(self, x0, y0, x1, y1, z, m, chunk=16.0):
        """Floor quad(s) facing +Z, split so lightmap islands stay small."""
        nx = max(1, math.ceil((x1 - x0) / chunk)); ny = max(1, math.ceil((y1 - y0) / chunk))
        for i in range(nx):
            for j in range(ny):
                a0, a1 = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                b0, b1 = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
                self.poly([(a0, b0, z), (a1, b0, z), (a1, b1, z), (a0, b1, z)], m)

    def rect_down(self, x0, y0, x1, y1, z, m, chunk=16.0):
        nx = max(1, math.ceil((x1 - x0) / chunk)); ny = max(1, math.ceil((y1 - y0) / chunk))
        for i in range(nx):
            for j in range(ny):
                a0, a1 = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                b0, b1 = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
                self.poly([(a0, b1, z), (a1, b1, z), (a1, b0, z), (a0, b0, z)], m)

    def vquad(self, p0, p1, z0, z1, m, uvs=None, two_sided=False):
        """Vertical quad from p0 to p1 (xy), visible from the right-hand side of p0->p1."""
        self.poly([(p0[0], p0[1], z0), (p1[0], p1[1], z0), (p1[0], p1[1], z1), (p0[0], p0[1], z1)], m, uvs=uvs, two_sided=two_sided)

    def cyl(self, cx, cy, z0, z1, r, m, segs=20, r_top=None, cap_top=True, cap_bottom=False, axis="z"):
        r_top = r if r_top is None else r_top

        def P(a, rad, z):
            c, s = math.cos(a) * rad, math.sin(a) * rad
            if axis == "z":
                return (cx + c, cy + s, z)
            if axis == "y":
                return (cx + c, z, cy + s)   # cx,cy are x,z centre; z0,z1 are the y range
            return (z, cx + c, cy + s)       # axis 'x': cx,cy are y,z centre; z0,z1 are the x range

        flip = axis == "y"
        ring0 = [P(2 * math.pi * i / segs, r, z0) for i in range(segs)]
        ring1 = [P(2 * math.pi * i / segs, r_top, z1) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            q = [ring0[i], ring0[j], ring1[j], ring1[i]]
            self.poly(q[::-1] if flip else q, m, smooth=True)
        if cap_top and r_top > 0:
            self.poly(ring1[::-1] if flip else ring1, m)
        if cap_bottom:
            self.poly(ring0 if flip else ring0[::-1], m)

    def bm_add(self, bm, m, smooth=True):
        bm.verts.ensure_lookup_table()
        for f in bm.faces:
            self.poly([tuple(v.co) for v in f.verts], m, smooth=smooth)

    def ball(self, c, r, m, subdiv=2, scale=(1, 1, 1), smooth=True):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
        bmesh.ops.translate(bm, vec=c, verts=bm.verts)
        self.bm_add(bm, m, smooth)
        bm.free()

    def blob(self, mtx, m, subdiv=1, smooth=False):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        bmesh.ops.transform(bm, matrix=mtx, verts=bm.verts)
        self.bm_add(bm, m, smooth)
        bm.free()

    def limb(self, p0, p1, r0, r1, m, segs=10, caps=True):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        if d.length < 1e-6:
            return
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, segments=segs, radius1=r0, radius2=r1, depth=d.length)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=Matrix.Translation((p0 + p1) / 2) @ rot, verts=bm.verts)
        self.bm_add(bm, m)
        bm.free()

    def tube(self, pts, r, m, segs=8):
        for a, b in zip(pts[:-1], pts[1:]):
            self.limb(a, b, r, r, m, segs=segs)

    def lathe(self, cx, cy, prof, m, segs=20, sx=1.0, sy=1.0):
        """Surface of revolution from a (radius, z) profile; sx/sy squash it into an oval."""
        for (r0, z0), (r1, z1) in zip(prof[:-1], prof[1:]):
            for i in range(segs):
                a0, a1 = 2 * math.pi * i / segs, 2 * math.pi * (i + 1) / segs
                q = [(cx + math.cos(a0) * r0 * sx, cy + math.sin(a0) * r0 * sy, z0), (cx + math.cos(a1) * r0 * sx, cy + math.sin(a1) * r0 * sy, z0),
                     (cx + math.cos(a1) * r1 * sx, cy + math.sin(a1) * r1 * sy, z1), (cx + math.cos(a0) * r1 * sx, cy + math.sin(a0) * r1 * sy, z1)]
                if r0 < 1e-6:
                    q = [q[0], q[2], q[3]]
                elif r1 < 1e-6:
                    q = [q[0], q[1], q[2]]
                self.poly(q, m, smooth=True)

    def empty(self):
        return not self.faces

    def build(self):
        me = bpy.data.meshes.new(self.name)
        index, verts, faces = {}, [], []
        for f, sm in zip(self.faces, self.smooth):
            nf = []
            for vi in f:
                v = self.verts[vi]
                if sm:
                    key = (round(v[0], 4), round(v[1], 4), round(v[2], 4))
                    if key not in index:
                        index[key] = len(verts); verts.append(v)
                    nf.append(index[key])
                else:
                    nf.append(len(verts)); verts.append(v)
            faces.append(nf)
        me.from_pydata(verts, [], faces)
        for m in self.mats:
            me.materials.append(MATS[m])
        uv = me.uv_layers.new(name="uv0")
        flat_uv = np.array([c for f in self.uvs for c in f], np.float32).ravel()
        uv.data.foreach_set("uv", flat_uv)
        me.polygons.foreach_set("material_index", np.array(self.fmat, np.int32))
        me.polygons.foreach_set("use_smooth", np.array(self.smooth, bool))
        me.update()
        ob = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(ob)
        return ob


# --------------------------------------------------------------------------
# zones
# --------------------------------------------------------------------------
KINDS = ("baked", "props", "emit", "glass", "gates", "unlit", "blockers", "ghost")
PROBES = []        # {name, pos (world), box [min, max] (zone space)}


class Zone:
    """A group of geometry that is shown, hidden and lit together.

    kind 'static'  : geometry sits at its real place in the world (off).
    kind 'cell'    : one period of an endless space; baked among copies of itself,
                     exported at the origin and repeated by the game.
    kind 'object'  : something the game moves (lift car, escalator); baked alone at
                     ``bake_at``, exported at the origin.
    """
    all = []
    cur = None

    def __init__(self, name, atlas="A", off=(0, 0, 0), kind="static", density=1.0, period=None, bake_at=None, repeat=1, cluster=None):
        self.name, self.atlas, self.kind, self.density = name, atlas, kind, density
        self.off = Vector(off) if kind == "static" else Vector((0, 0, 0))
        self.bake_at = Vector(bake_at) if bake_at else Vector((0, 0, 0))
        self.period, self.repeat = period, repeat
        self.cluster = cluster or name
        self.g = {k: Geo("%s__%s" % (name, k), self) for k in KINDS}
        self.colliders = []
        self.meta = {}
        self.signs = []
        self.probe = None
        self.objs = {}
        self.aux = []
        Zone.all.append(self)
        Zone.cur = self

    def use(self):
        Zone.cur = self
        return self

    # zone-local -> export coordinates (three.js axes)
    def P(self, x, y, z=0.0):
        o = self.off
        return [round(x + o.x, 3), round(z + o.z, 3), round(-(y + o.y), 3)]

    def R(self, r):
        o = self.off
        return [round(r[0] + o.x, 3), round(-(r[3] + o.y), 3), round(r[2] + o.x, 3), round(-(r[1] + o.y), 3)]

    def set_probe(self, x, y, z, box=None, share=None):
        """Reflection probe at a zone-local point; box = (x0, y0, z0, x1, y1, z1) the room it stands for."""
        if share:
            self.probe = share
            return
        self.probe = self.name
        o = self.off if self.kind == "static" else self.bake_at
        PROBES.append({"name": self.name, "pos": (x + o.x, y + o.y, z + o.z), "zone": self,
                       "local": (x, y, z), "box": box})


class _Proxy:
    def __init__(self, kind):
        self._k = kind

    def __getattr__(self, a):
        return getattr(Zone.cur.g[self._k], a)


baked = _Proxy("baked")       # static architecture, lightmapped
props = _Proxy("props")       # small static props, lighting baked to vertex colours
emit = _Proxy("emit")         # light panels, neon, screens: unlit in game, light sources in the bake
glass = _Proxy("glass")       # window panes (game only)
gates = _Proxy("gates")       # security grilles (alpha, game only)
unlit = _Proxy("unlit")       # sand, sea, far things: drawn unlit in game, present in the bake
blockers = _Proxy("blockers")  # roof slabs: bake-only, keep the sun out
ghost = _Proxy("ghost")       # bake-only emitters (signs are drawn by the game)


def collide(x0, y0, x1, y1):
    Zone.cur.colliders.append([min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)])


# --------------------------------------------------------------------------
# architecture helpers (all in the current zone's local coordinates)
# --------------------------------------------------------------------------


def wall_x(y, x0, x1, mats=("wall", "wall"), gaps=(), top=TOP, ext=(True, True), z0=0.0, t=T, solid=True):
    """Wall along X at y. mats = (south face, north face). gaps = [(a, b, height)]."""
    a = x0 - (t / 2 if ext[0] else 0)
    end = x1 + (t / 2 if ext[1] else 0)
    fm = {"y-": mats[0], "y+": mats[1]}
    for g0, g1, gh in sorted(gaps):
        if g0 > a:
            baked.box(a, y - t / 2, z0, g0, y + t / 2, top, mats[0], skip="z-z+", mats=fm, solid=solid)
        if gh < top:
            baked.box(g0, y - t / 2, gh, g1, y + t / 2, top, mats[0], skip="z+x-x+", mats=fm)
        a = g1
    if end > a:
        baked.box(a, y - t / 2, z0, end, y + t / 2, top, mats[0], skip="z-z+", mats=fm, solid=solid)


def wall_y(x, y0, y1, mats=("wall", "wall"), gaps=(), top=TOP, ext=(True, True), z0=0.0, t=T, solid=True):
    """Wall along Y at x. mats = (west face, east face)."""
    a = y0 - (t / 2 if ext[0] else 0)
    end = y1 + (t / 2 if ext[1] else 0)
    fm = {"x-": mats[0], "x+": mats[1]}
    for g0, g1, gh in sorted(gaps):
        if g0 > a:
            baked.box(x - t / 2, a, z0, x + t / 2, g0, top, mats[0], skip="z-z+", mats=fm, solid=solid)
        if gh < top:
            baked.box(x - t / 2, g0, gh, x + t / 2, g1, top, mats[0], skip="z+y-y+", mats=fm)
        a = g1
    if end > a:
        baked.box(x - t / 2, a, z0, x + t / 2, end, top, mats[0], skip="z-z+", mats=fm, solid=solid)


def room(x0, y0, x1, y1, h, floor, ceil="ceiling", roof=True, hole=None, z=0.0, chunk=16.0):
    """Floor + ceiling for a room (interior extents), plus a roof slab for the bake."""
    e = T / 2
    if floor:
        baked.rect_up(x0 - e, y0 - e, x1 + e, y1 + e, z, floor, chunk=chunk)
    if hole is None:
        if ceil:
            baked.rect_down(x0 - e, y0 - e, x1 + e, y1 + e, h, ceil, chunk=chunk)
        if roof:
            blockers.box(x0 - e / 2, y0 - e / 2, h + 0.02, x1 + e / 2, y1 + e / 2, h + 0.4, "dark")
    else:
        hx0, hy0, hx1, hy1 = hole
        for (a0, b0, a1, b1) in ((x0 - e, y0 - e, x1 + e, hy0), (x0 - e, hy1, x1 + e, y1 + e),
                                 (x0 - e, hy0, hx0, hy1), (hx1, hy0, x1 + e, hy1)):
            if ceil:
                baked.rect_down(a0, b0, a1, b1, h, ceil)
            blockers.box(a0 + e / 2 * (a0 < x0), b0 + e / 2 * (b0 < y0), h + 0.02, a1 - e / 2 * (a1 > x1), b1 - e / 2 * (b1 > y1), h + 0.4, "dark")


def troffer(cx, cy, h, w=1.2, d=0.6, m="light_panel", along="x"):
    """Recessed fluorescent fixture: glowing lens with a thin white frame."""
    if along == "y":
        w, d = d, w
    emit.rect_down(cx - w / 2, cy - d / 2, cx + w / 2, cy + d / 2, h - 0.012, m)
    f = 0.035
    for (a0, b0, a1, b1) in ((cx - w / 2 - f, cy - d / 2 - f, cx + w / 2 + f, cy - d / 2), (cx - w / 2 - f, cy + d / 2, cx + w / 2 + f, cy + d / 2 + f),
                             (cx - w / 2 - f, cy - d / 2, cx - w / 2, cy + d / 2), (cx + w / 2, cy - d / 2, cx + w / 2 + f, cy + d / 2)):
        props.box(a0, b0, h - 0.03, a1, b1, h, "white", skip="z+")


def panels(x0, y0, x1, y1, h, sx=4.0, sy=4.0, m="light_panel", w=1.2, d=0.6, along="x", skip=None):
    """Grid of ceiling light fixtures."""
    nx = max(1, round((x1 - x0) / sx)); ny = max(1, round((y1 - y0) / sy))
    for i in range(nx):
        for j in range(ny):
            cx = x0 + (x1 - x0) * (i + 0.5) / nx
            cy = y0 + (y1 - y0) * (j + 0.5) / ny
            if skip and skip(cx, cy):
                continue
            troffer(cx, cy, h, w, d, m, along)


SIGN_N = [0]


def sign(x, y, z, w, h, facing, color, glow=4.0, kind="shop"):
    """Unreadable sign: drawn by the game, but glows in the bake.
    facing: 'n','s','e','w' = direction the sign faces."""
    zc = Zone.cur
    zc.signs.append({"p": [x, y, z], "w": w, "h": h, "f": facing, "c": list(color), "k": kind})
    SIGN_N[0] += 1
    name = "sign_%d" % SIGN_N[0]
    mat(name, color, emit=glow)
    e = 0.02
    if facing == "s":
        ghost.poly([(x - w / 2, y - e, z - h / 2), (x + w / 2, y - e, z - h / 2), (x + w / 2, y - e, z + h / 2), (x - w / 2, y - e, z + h / 2)], name)
    elif facing == "n":
        ghost.poly([(x + w / 2, y + e, z - h / 2), (x - w / 2, y + e, z - h / 2), (x - w / 2, y + e, z + h / 2), (x + w / 2, y + e, z + h / 2)], name)
    elif facing == "e":
        ghost.poly([(x + e, y - w / 2, z - h / 2), (x + e, y + w / 2, z - h / 2), (x + e, y + w / 2, z + h / 2), (x + e, y - w / 2, z + h / 2)], name)
    else:
        ghost.poly([(x - e, y + w / 2, z - h / 2), (x - e, y - w / 2, z - h / 2), (x - e, y - w / 2, z + h / 2), (x - e, y + w / 2, z + h / 2)], name)


def bench(x, y, along="x", L=2.0):
    """Slatted wooden bench on a dark steel frame."""
    hx, hy = (L / 2, 0.24) if along == "x" else (0.24, L / 2)
    for k in range(4):
        o = -0.19 + k * 0.127
        if along == "x":
            props.box(x - hx, y + o - 0.05, 0.42, x + hx, y + o + 0.05, 0.455, "wood_slat")
        else:
            props.box(x + o - 0.05, y - hy, 0.42, x + o + 0.05, y + hy, 0.455, "wood_slat")
    for s in (-0.8, 0.8):
        ox, oy = (s * L / 2 * 0.85, 0) if along == "x" else (0, s * L / 2 * 0.85)
        if along == "x":
            props.box(x + ox - 0.03, y - 0.22, 0, x + ox + 0.03, y + 0.22, 0.42, "metal_dark", skip="z-z+")
        else:
            props.box(x - 0.22, y + oy - 0.03, 0, x + 0.22, y + oy + 0.03, 0.42, "metal_dark", skip="z-z+")
    collide(x - hx, y - hy, x + hx, y + hy)


def foliage(x, y, z, r=0.6, h=0.9, n=60, m="plant", droop=0.5, seed=None):
    """A clump of long drooping leaves (fake mall greenery), two-sided, vertex-lit."""
    rr = random.Random(seed if seed is not None else int(x * 131 + y * 17))
    for k in range(n):
        a = rr.uniform(0, 2 * math.pi)
        el = rr.uniform(0.35, 1.35)
        L = rr.uniform(0.6, 1.0) * math.hypot(r, h)
        w = rr.uniform(0.035, 0.07) * (1 + r)
        ca, sa = math.cos(a), math.sin(a)
        pts = []
        px, pz, ang = 0.0, 0.0, el
        segs = 4
        for s in range(segs + 1):
            pts.append((px, pz))
            px += math.cos(ang) * L / segs
            pz += math.sin(ang) * L / segs
            ang -= droop * rr.uniform(0.5, 1.1)
        for s in range(segs):
            w0 = w * (1 - (s / segs) ** 2 * 0.9) * (0.5 if s == 0 else 1)
            w1 = w * (1 - ((s + 1) / segs) ** 2 * 0.9)
            (r0, z0_), (r1, z1_) = pts[s], pts[s + 1]
            q = [(x + ca * r0 - sa * w0, y + sa * r0 + ca * w0, z + z0_), (x + ca * r0 + sa * w0, y + sa * r0 - ca * w0, z + z0_),
                 (x + ca * r1 + sa * w1, y + sa * r1 - ca * w1, z + z1_), (x + ca * r1 - sa * w1, y + sa * r1 + ca * w1, z + z1_)]
            props.poly(q, m, two_sided=True, smooth=True)


def planter(x, y, s=0.7, tall=False, m="planter"):
    props.box(x - s, y - s, 0, x + s, y + s, 0.55, m, skip="z-")
    props.box(x - s + 0.06, y - s + 0.06, 0.5, x + s - 0.06, y + s - 0.06, 0.56, "soil", skip="z-x-x+y-y+")
    rr = random.Random(int(x * 131 + y * 17))
    if tall:   # indoor palm
        if not model(rr.choice(["plants/Parlour_Palm", "plants/Yucca_Cane"]), x, y, 0.36, a=rr.uniform(0, 6.28), s=1.85):
            props.cyl(x, y, 0.55, 2.6, 0.075, "bark", segs=8, r_top=0.05)
            foliage(x, y, 2.55, r=1.3, h=0.9, n=26, droop=0.55)
    else:
        if not model(rr.choice(["plants/Aspidistra", "plants/Snake_Plant", "plants/Parlour_Palm"]), x, y, 0.33, a=rr.uniform(0, 6.28), s=1.15):
            foliage(x, y, 0.55, r=s * 0.9, h=0.75, n=44, droop=0.45)
    collide(x - s, y - s, x + s, y + s)


def bin_(x, y):
    """Mall litter bin: square, pebble-dash sides, dark swing flap."""
    props.box(x - 0.28, y - 0.28, 0, x + 0.28, y + 0.28, 0.82, "stone", skip="z-")
    props.box(x - 0.30, y - 0.30, 0.82, x + 0.30, y + 0.30, 0.98, "metal_dark")
    props.box(x - 0.2, y - 0.305, 0.84, x + 0.2, y - 0.3, 0.96, "dark")
    collide(x - 0.3, y - 0.3, x + 0.3, y + 0.3)


def shelves_x(x0, x1, y, side, m="shelf", h=2.2, d=0.45):
    """Shelf unit along X against a wall at y; side=+1 faces north, -1 faces south."""
    y0, y1 = (y, y + d) if side > 0 else (y - d, y)
    baked.box(x0, y0, 0, x1, y1, h, "dark", skip="z-" + ("y-" if side > 0 else "y+"),
              mats={("y+" if side > 0 else "y-"): m})
    collide(x0, y0, x1, y1)


def shelves_y(y0, y1, x, side, m="shelf", h=2.2, d=0.45):
    x0, x1 = (x, x + d) if side > 0 else (x - d, x)
    baked.box(x0, y0, 0, x1, y1, h, "dark", skip="z-" + ("x-" if side > 0 else "x+"),
              mats={("x+" if side > 0 else "x-"): m})
    collide(x0, y0, x1, y1)


def chair(cx, cy, a, m="seat_plastic", seat_h=0.45):
    """Moulded cafeteria chair facing angle a (0 = +X)."""
    ca, sa = math.cos(a), math.sin(a)

    def rot(u, v):
        return (cx + u * ca - v * sa, cy + u * sa + v * ca)
    q = [rot(-0.2, -0.2), rot(0.2, -0.2), rot(0.2, 0.2), rot(-0.2, 0.2)]
    props.poly([(p[0], p[1], seat_h) for p in q], m)
    props.poly([(p[0], p[1], seat_h - 0.03) for p in q[::-1]], m)
    for i in range(4):
        p0, p1 = q[i], q[(i + 1) % 4]
        props.poly([(p0[0], p0[1], seat_h - 0.03), (p1[0], p1[1], seat_h - 0.03), (p1[0], p1[1], seat_h), (p0[0], p0[1], seat_h)], m)
    b0, b1 = rot(-0.21, -0.2), rot(-0.21, 0.2)
    b2, b3 = rot(-0.27, 0.2), rot(-0.27, -0.2)
    props.poly([(b0[0], b0[1], seat_h + 0.12), (b1[0], b1[1], seat_h + 0.12), (b2[0], b2[1], seat_h + 0.42), (b3[0], b3[1], seat_h + 0.42)], m, two_sided=True)
    for (u, v) in ((-0.17, -0.17), (0.17, -0.17), (0.17, 0.17), (-0.17, 0.17)):
        p = rot(u, v)
        props.limb((p[0], p[1], 0), (p[0], p[1], seat_h - 0.03), 0.012, 0.012, "metal", segs=5, caps=False)
    for v in (-0.17, 0.17):
        p, p2 = rot(-0.2, v), rot(-0.26, v)
        props.limb((p[0], p[1], seat_h - 0.03), (p2[0], p2[1], seat_h + 0.36), 0.012, 0.012, "metal", segs=5, caps=False)


def table_set(x, y, chairs=4, m="seat_plastic", top="laminate"):
    props.cyl(x, y, 0.70, 0.74, 0.55, top, segs=24, cap_bottom=True)
    props.cyl(x, y, 0.03, 0.70, 0.045, "metal", segs=8, cap_top=False)
    props.cyl(x, y, 0, 0.03, 0.28, "metal", segs=14)
    collide(x - 0.42, y - 0.42, x + 0.42, y + 0.42)
    seats = []
    for k in range(chairs):
        a = k * 2 * math.pi / chairs
        cx, cy = x + math.cos(a) * 0.88, y + math.sin(a) * 0.88
        chair(cx, cy, a + math.pi, m)
        seats.append((cx, cy, a + math.pi))     # yaw so the sitter faces the table
    return seats


def rack(x, y, along="x", L=1.8):
    """Clothes rail with hanging garments."""
    dx, dy = (1, 0) if along == "x" else (0, 1)
    for s in (-1, 1):
        px, py = x + dx * s * L / 2, y + dy * s * L / 2
        props.box(px - 0.02, py - 0.02, 0, px + 0.02, py + 0.02, 1.55, "metal", skip="z-")
        props.box(px - (0.025 if dx else 0.3), py - (0.3 if dx else 0.025), 0, px + (0.025 if dx else 0.3), py + (0.3 if dx else 0.025), 0.035, "metal", skip="z-")
    props.box(x - dx * L / 2 - 0.015 * dy, y - dy * L / 2 - 0.015 * dx, 1.50, x + dx * L / 2 + 0.015 * dy, y + dy * L / 2 + 0.015 * dx, 1.53, "metal")
    n = int(L / 0.12)
    for i in range(n):
        t = -L / 2 + 0.12 + i * (L - 0.24) / max(1, n - 1)
        cx, cy = x + dx * t, y + dy * t
        ln = random.uniform(0.6, 0.95)
        m = "cloth_%d" % random.randrange(8)
        wv = random.uniform(-0.02, 0.02)
        hw = random.uniform(0.2, 0.25)
        if dx:      # garment: a thin slab hanging from shoulders, slightly tapered
            for (z0, z1, w0) in ((1.44, 1.48, hw * 0.75), (1.48 - ln, 1.44, hw)):
                props.box(cx - 0.022, cy - w0 + wv, z0, cx + 0.022, cy + w0 + wv, z1, m)
        else:
            for (z0, z1, w0) in ((1.44, 1.48, hw * 0.75), (1.48 - ln, 1.44, hw)):
                props.box(cx - w0 + wv, cy - 0.022, z0, cx + w0 + wv, cy + 0.022, z1, m)
    if dx:
        collide(x - L / 2, y - 0.25, x + L / 2, y + 0.25)
    else:
        collide(x - 0.25, y - L / 2, x + 0.25, y + L / 2)


def door_leaf(name, w, h, m="door_paint", bar=True, window=False, t=0.045, handle="metal"):
    """A hinged door as its own object (origin on the hinge, closed along +X, opens by rotating about Z)."""
    g = Geo(name)
    g.box(0.01, -t / 2, 0.01, w - 0.01, t / 2, h - 0.01, m)
    if bar:
        g.box(0.12, t / 2, 0.98, w - 0.12, t / 2 + 0.06, 1.04, handle)
        g.box(0.12, -t / 2 - 0.02, 0.2, w - 0.12, -t / 2, 0.45, handle)          # kick plate, far side
    else:
        g.box(w - 0.14, -t / 2 - 0.05, 1.0, w - 0.06, t / 2 + 0.05, 1.04, handle)
    if window:
        g.box(w / 2 - 0.1, -t / 2 - 0.004, 1.25, w / 2 + 0.1, t / 2 + 0.004, 1.75, "glass_dark")
    return g


# --------------------------------------------------------------------------
# period props from Fio (https://github.com/ViciousSquid/Fio, MIT) - optional.
# Models are read straight out of its asset packs; without a checkout the
# build still runs and simply leaves these props out.
# --------------------------------------------------------------------------
FIO = arg("--fio", os.environ.get("FIO_DIR", os.path.join(os.path.dirname(os.path.dirname(ROOT)), "vicioussquid", "fio")), str)
FIO_SCALE = 0.018          # Fio model units -> metres
_FIO = {"idx": None, "obj": {}, "mtl": {}}


def _fio_index():
    if _FIO["idx"] is None:
        import zipfile, glob
        idx = {}
        for pth in sorted(glob.glob(os.path.join(FIO, "assets", "*.fiopak"))):
            try:
                with zipfile.ZipFile(pth) as z:
                    for n in z.namelist():
                        key = (n[7:] if n.startswith("assets/") else n).lower()
                        idx.setdefault(key, (pth, n))
                        idx.setdefault("@" + os.path.basename(key), (pth, n))
            except Exception as e:      # noqa
                print("Fio pack unreadable:", pth, e)
        _FIO["idx"] = idx
        if not idx:
            print("Fio assets not found at %s: period props left out (pass --fio <checkout>)" % FIO)
    return _FIO["idx"]


def _fio_bytes(rel):
    hit = _fio_index().get(rel.lower()) or _fio_index().get("@" + os.path.basename(rel).lower())
    if not hit:
        return None
    import zipfile
    with zipfile.ZipFile(hit[0]) as z:
        return z.read(hit[1])


def _fio_mtl(rel):
    if rel in _FIO["mtl"]:
        return _FIO["mtl"][rel]
    out, cur = {}, None
    raw = _fio_bytes(rel)
    for line in (raw.decode("utf-8", "replace").splitlines() if raw else []):
        t = line.split()
        if not t:
            continue
        if t[0] == "newmtl":
            cur = out.setdefault(" ".join(t[1:]), {"Kd": (0.8, 0.8, 0.8), "Pr": 0.6, "Pm": 0.0})
        elif cur is not None and t[0] in ("Kd", "Ke"):
            cur[t[0]] = tuple(float(v) for v in t[1:4])
        elif cur is not None and t[0] in ("Pr", "Pm", "d"):
            cur[t[0]] = float(t[1])
        elif cur is not None and t[0] == "map_Kd":
            cur["map"] = t[-1]
    _FIO["mtl"][rel] = out
    return out


def _fio_mat(name, d, remap):
    if name in remap:
        return remap[name]
    key = "fio_" + name.replace(" ", "_").replace(".", "_")
    if key in MATS:
        return key
    tex = None
    if d.get("map"):
        tkey = "fio_" + os.path.splitext(os.path.basename(d["map"]))[0]
        if tkey not in TEX:
            raw = _fio_bytes(d["map"])
            if raw:
                tmp = os.path.join(CACHE, tkey + os.path.splitext(d["map"])[1])
                with open(tmp, "wb") as f:
                    f.write(raw)
                img = bpy.data.images.load(tmp)
                img.name = tkey
                img.pack()
                TEX[tkey] = {"albedo": img}
        tex = tkey if tkey in TEX else None
    ke = d.get("Ke")
    e = max(ke) if ke else 0.0
    mat(key, d["Kd"] if not tex else (1, 1, 1), tex=tex, rough=d["Pr"], metal=d["Pm"], emit=e * 1.5,
        emit_color=tuple(c / e for c in ke) if e else None)
    return key


def fio_tex(key, rel):
    """Register a Fio texture as texture set ``key``; False when Fio is not there."""
    if key in TEX:
        return True
    raw = _fio_bytes(rel)
    if not raw:
        return False
    tmp = os.path.join(CACHE, "fio_" + key + os.path.splitext(rel)[1])
    with open(tmp, "wb") as f:
        f.write(raw)
    img = bpy.data.images.load(tmp)
    img.name = key
    img.pack()
    TEX[key] = {"albedo": img}
    return True


def _fio_obj(rel):
    if rel in _FIO["obj"]:
        return _FIO["obj"][rel]
    raw = _fio_bytes(rel)
    if raw is None:
        _FIO["obj"][rel] = None
        if _fio_index():
            print("Fio model missing:", rel)
        return None
    V, VT, VN, F, mtl, cur = [], [], [], [], None, None
    for line in raw.decode("utf-8", "replace").splitlines():
        if line.startswith("v "):
            t = line.split(); V.append((float(t[1]), float(t[2]), float(t[3])))
        elif line.startswith("vt "):
            t = line.split(); VT.append((float(t[1]), float(t[2])))
        elif line.startswith("vn "):
            t = line.split(); VN.append((round(float(t[1]), 3), round(float(t[2]), 3), round(float(t[3]), 3)))
        elif line.startswith("f "):
            vi, ti, ni = [], [], []
            for c in line.split()[1:]:
                a = c.split("/")
                vi.append(int(a[0]) - 1 if int(a[0]) > 0 else len(V) + int(a[0]))
                ti.append(int(a[1]) - 1 if len(a) > 1 and a[1] else -1)
                ni.append(int(a[2]) - 1 if len(a) > 2 and a[2] else -1)
            smooth = len({VN[k] for k in ni if 0 <= k < len(VN)}) > 1
            F.append((vi, ti, cur, smooth))
        elif line.startswith("usemtl"):
            cur = line.split(None, 1)[1].strip()
        elif line.startswith("mtllib"):
            mtl = os.path.join(os.path.dirname(rel), line.split(None, 1)[1].strip()).replace("\\", "/")
    _FIO["obj"][rel] = (V, VT, F, mtl)
    return _FIO["obj"][rel]


def model(name, x, y, z=0.0, a=0.0, s=1.0, solid=False, remap=None, geo=None, pad=0.0):
    """Place a Fio model (vertex-lit prop).  name: path under assets/models without .obj.
    At a = 0 the model's front faces south (-Y); a turns it anticlockwise (radians)."""
    data = _fio_obj("models/%s.obj" % name)
    if not data:
        return False
    V, VT, F, mtl = data
    lib_ = _fio_mtl(mtl) if mtl else {}
    g = geo or Zone.cur.g["props"]
    k = FIO_SCALE * s
    ca, sa = math.cos(a), math.sin(a)
    P = []
    for (vx, vy, vz) in V:
        px, py = vx * k, -vz * k
        P.append((x + px * ca - py * sa, y + px * sa + py * ca, z + vy * k))
    names = {}
    for vi, ti, m, smooth in F:
        if m not in names:
            names[m] = _fio_mat(m or "plain", lib_.get(m, {"Kd": (0.7, 0.7, 0.7), "Pr": 0.6, "Pm": 0.0}), remap or {})
        uvs = [VT[t] if 0 <= t < len(VT) else (0.0, 0.0) for t in ti]
        g.poly([P[i] for i in vi], names[m], uvs=uvs, smooth=smooth)
    if solid and P:
        collide(min(p[0] for p in P) - pad, min(p[1] for p in P) - pad, max(p[0] for p in P) + pad, max(p[1] for p in P) + pad)
    return True


# --------------------------------------------------------------------------
# scanned models (Poly Haven, CC0; tools/get_models.py fetches them into assets/models)
# --------------------------------------------------------------------------
_GLTF = {}


def _gltf_tris(name):
    """The triangles of a glTF model, in Blender axes: [(points (n, 3), triangles (m, 3))]."""
    if name in _GLTF:
        return _GLTF[name]
    path = os.path.join(OUT, "models", name, name + ".gltf")
    if not os.path.exists(path):
        raise SystemExit("model %s is missing: run python3 tools/get_models.py" % name)
    g = json.load(open(path))
    d = os.path.dirname(path)
    bufs = [open(os.path.join(d, b["uri"]), "rb").read() for b in g["buffers"]]
    ct = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

    def acc(i):
        a = g["accessors"][i]; bv = g["bufferViews"][a["bufferView"]]
        n = nc[a["type"]]; dt = np.dtype(ct[a["componentType"]])
        o = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        st = bv.get("byteStride", 0)
        if st and st != dt.itemsize * n:
            raw = np.frombuffer(bufs[bv["buffer"]], np.uint8, st * (a["count"] - 1) + dt.itemsize * n, o)
            idx = (np.arange(a["count"])[:, None] * st + np.arange(dt.itemsize * n)[None, :]).ravel()
            return np.frombuffer(raw[idx].tobytes(), dt).reshape(-1, n)
        return np.frombuffer(bufs[bv["buffer"]], dt, a["count"] * n, o).reshape(-1, n)

    def mtx(nd):
        if "matrix" in nd:
            return np.array(nd["matrix"], float).reshape(4, 4).T
        m = np.eye(4)
        if "scale" in nd:
            m = np.diag(list(nd["scale"]) + [1.0]) @ m
        if "rotation" in nd:
            x, y, z, w = nd["rotation"]
            r = np.eye(4)
            r[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
            m = r @ m
        if "translation" in nd:
            t = np.eye(4); t[:3, 3] = nd["translation"]; m = t @ m
        return m

    out = []

    def walk(i, m):
        nd = g["nodes"][i]; m2 = m @ mtx(nd)
        if "mesh" in nd:
            for pr in g["meshes"][nd["mesh"]]["primitives"]:
                P = acc(pr["attributes"]["POSITION"]).astype(float)
                P = (np.c_[P, np.ones(len(P))] @ m2.T)[:, :3]
                I = acc(pr["indices"]).reshape(-1, 3).astype(int) if "indices" in pr else np.arange(len(P)).reshape(-1, 3)
                out.append((np.c_[P[:, 0], -P[:, 2], P[:, 1]], I))          # y up -> z up
        for c in nd.get("children", []):
            walk(c, m2)

    for r in g["scenes"][g.get("scene", 0)]["nodes"]:
        walk(r, np.eye(4))
    _GLTF[name] = out
    return out


def scan_model(name, x, y, z=0.0, a=0.0, s=1.0, rx=0.0, solid=False, block=True, color=(0.30, 0.28, 0.25), pad=0.0):
    """Stand a scanned model in the zone. The game loads the model itself, with its own textures, and lights it as it
    stands; here it only goes into the bake, as a plain shape of one colour, so that it shades and tints the room.
    At a = 0 its front faces south (-Y); a turns it anticlockwise; rx tips it about its own x axis first.
    Returns its bounds (x0, y0, z0, x1, y1, z1)."""
    zc = Zone.cur
    zc.meta.setdefault("models", []).append({"n": name, "p": zc.P(x, y, z), "yaw": round(a, 4), "rx": round(rx, 4), "s": s})
    ca, sa, cr, sr = math.cos(a), math.sin(a), math.cos(rx), math.sin(rx)
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    mname = "blk_%02x%02x%02x" % tuple(int(c * 255) for c in color)
    mat(mname, color, rough=0.6)
    for P, I in _gltf_tris(name):
        py, pz = P[:, 1] * cr - P[:, 2] * sr, P[:, 1] * sr + P[:, 2] * cr
        Q = np.c_[x + (P[:, 0] * ca - py * sa) * s, y + (P[:, 0] * sa + py * ca) * s, z + pz * s]
        lo, hi = np.minimum(lo, Q.min(0)), np.maximum(hi, Q.max(0))
        if block:
            g = zc.g["blockers"]
            for t in I:
                g.poly([tuple(Q[i]) for i in t], mname)
    if solid:
        collide(lo[0] - pad, lo[1] - pad, hi[0] + pad, hi[1] + pad)
    return (*lo, *hi)


# --------------------------------------------------------------------------
# building objects, lightmap UVs, baking
# --------------------------------------------------------------------------
BAKE_ONLY = []      # objects that exist for the bake but are not exported
EXTRA = []          # free-standing dynamic objects (door leaves, lift doors ...) exported as-is


def extra(geo, hide=True):
    ob = geo.build()
    ob.hide_render = hide
    EXTRA.append(ob)
    return ob


def build_zones():
    for z in Zone.all:
        for k in KINDS:
            g = z.g[k]
            if g.empty():
                continue
            ob = g.build()
            z.objs[k] = ob
            if z.kind != "static":
                ob.location = z.bake_at
            if k in ("glass", "gates"):
                ob.hide_render = True
            if k in ("blockers", "ghost"):
                BAKE_ONLY.append(ob)
        if z.kind == "cell":
            px, py = z.period
            n = z.repeat
            for i in (range(-n, n + 1) if px else (0,)):
                for j in (range(-n, n + 1) if py else (0,)):
                    if i == 0 and j == 0:
                        continue
                    for k in ("baked", "props", "emit", "blockers", "ghost", "unlit"):
                        if k in z.objs:
                            c = z.objs[k].copy()
                            c.name = "%s__%s__n%d_%d" % (z.name, k, i, j)
                            c.location = z.bake_at + Vector((i * px, j * py, 0))
                            scene.collection.objects.link(c)
                            BAKE_ONLY.append(c)
                            z.aux.append(c)
        nf = {k: len(o.data.polygons) for k, o in z.objs.items()}
        print("zone %-12s atlas %s  faces %s  colliders %d" % (z.name, z.atlas, nf, len(z.colliders)))


def _edit(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def unwrap_atlases():
    """One shared lightmap UV space per atlas; a zone's ``density`` scales its texels."""
    for atlas in sorted({z.atlas for z in Zone.all}):
        zs = [z for z in Zone.all if z.atlas == atlas and "baked" in z.objs]
        if not zs:
            continue
        objs = [z.objs["baked"] for z in zs]
        t0 = time.time()
        for o in objs:
            lm = o.data.uv_layers.new(name="lm")
            o.data.uv_layers.active = lm
        _edit(objs)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        for z in zs:
            if z.density != 1.0:
                d = z.objs["baked"].data.uv_layers["lm"].data
                a = np.empty(len(d) * 2, np.float32)
                d.foreach_get("uv", a)
                d.foreach_set("uv", a * z.density)
        _edit(objs)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(rotate=True, margin=0.0016, shape_method="AABB")
        bpy.ops.object.mode_set(mode="OBJECT")
        print("atlas %s: unwrap + pack %d objects in %.1fs" % (atlas, len(objs), time.time() - t0))


def setup_cycles():
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.cycles.diffuse_bounces = 4
    scene.cycles.caustics_reflective = False
    scene.cycles.caustics_refractive = False
    scene.cycles.sample_clamp_indirect = 6.0
    scene.render.threads_mode = "AUTO"


def denoise(rgb):
    """Run an HDR image through OpenImageDenoise (compositor Denoise node)."""
    h, w = rgb.shape[:2]
    src = bpy.data.images.new("dn_noisy", w, h, float_buffer=True, alpha=False)
    src.pixels.foreach_set(np.dstack([rgb, np.ones((h, w), np.float32)]).ravel())
    ds = bpy.data.scenes.new("denoise")
    tree = bpy.data.node_groups.new("denoise", "CompositorNodeTree")
    ds.compositing_node_group = tree
    n_img = tree.nodes.new("CompositorNodeImage"); n_img.image = src
    n_dn = tree.nodes.new("CompositorNodeDenoise")
    n_dn.inputs["HDR"].default_value = True
    tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    n_out = tree.nodes.new("NodeGroupOutput")
    tree.links.new(n_img.outputs[0], n_dn.inputs["Image"])
    tree.links.new(n_dn.outputs[0], n_out.inputs[0])
    cam = bpy.data.objects.new("denoise_cam", bpy.data.cameras.new("denoise_cam"))
    ds.collection.objects.link(cam); ds.camera = cam
    ds.render.compositor_device = "CPU"
    ds.render.resolution_x, ds.render.resolution_y = w, h
    ds.render.resolution_percentage = 100
    ds.render.image_settings.file_format = "OPEN_EXR"
    ds.render.image_settings.color_depth = "32"
    ds.render.filepath = os.path.join(CACHE, "denoised.exr")
    bpy.ops.render.render(write_still=True, scene=ds.name)
    out = bpy.data.images.load(ds.render.filepath)
    px = np.empty(w * h * 4, np.float32)
    out.pixels.foreach_get(px)
    for datablock, coll in ((out, bpy.data.images), (src, bpy.data.images), (cam, bpy.data.objects), (ds, bpy.data.scenes), (tree, bpy.data.node_groups)):
        coll.remove(datablock)
    return np.maximum(px.reshape(h, w, 4)[..., :3], 0)


def save_webp(arr, path, quality=92):
    h, w = arr.shape[:2]
    out = bpy.data.images.new("out_tmp", w, h, alpha=False)
    out.pixels.foreach_set(np.dstack([arr, np.ones((h, w), np.float32)]).astype(np.float32).ravel())
    out.filepath_raw = path
    out.file_format = "WEBP"
    out.save(quality=quality)
    bpy.data.images.remove(out)
    print("wrote", os.path.basename(path), os.path.getsize(path) // 1024, "KiB")


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def bake_atlases():
    for atlas in sorted({z.atlas for z in Zone.all}):
        zs = [z for z in Zone.all if z.atlas == atlas and "baked" in z.objs]
        if not zs:
            continue
        if ATLASES and atlas not in ATLASES:
            print("atlas %s: kept as it is" % atlas)
            continue
        objs = [z.objs["baked"] for z in zs]
        img = bpy.data.images.new("lightmap_" + atlas, RES, RES, float_buffer=True, alpha=False)
        mats = {m for o in objs for m in o.data.materials}
        for m in mats:
            n = m.node_tree.nodes.new("ShaderNodeTexImage")
            n.name = "BAKE"
            n.image = img
            m.node_tree.nodes.active = n
        for o in objs:
            o.data.uv_layers.active = o.data.uv_layers["lm"]
        _edit(objs)
        scene.cycles.samples = SAMPLES
        scene.render.bake.margin = max(4, RES // 512)
        scene.render.bake.use_clear = True
        t0 = time.time()
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, margin=scene.render.bake.margin)
        print("atlas %s: bake %dpx @ %d samples: %.1fs" % (atlas, RES, SAMPLES, time.time() - t0))
        px = np.empty(RES * RES * 4, np.float32)
        img.pixels.foreach_get(px)
        rgb = np.minimum(px.reshape(RES, RES, 4)[..., :3], 16.0)      # clamp fireflies
        print("  lightmap mean %.3f  p99 %.3f" % (rgb.mean(), np.percentile(rgb, 99)))
        rgb = denoise(rgb)
        # Faces buried inside walls bake pure black, and show as dark hairlines
        # through sub-pixel cracks between wall pieces. Give them a neutral value.
        buried = 0
        m_ = max(4, RES // 512)
        for o in objs:
            me = o.data
            n = len(me.loops)
            uv = np.empty(n * 2, np.float32)
            me.uv_layers["lm"].data.foreach_get("uv", uv)
            uv = uv.reshape(-1, 2)
            ls = np.empty(len(me.polygons), np.int32); lt = np.empty(len(me.polygons), np.int32)
            me.polygons.foreach_get("loop_start", ls); me.polygons.foreach_get("loop_total", lt)
            for s, tt in zip(ls, lt):
                us, vs = uv[s:s + tt, 0], uv[s:s + tt, 1]
                u0, u1 = int(us.min() * RES), int(math.ceil(us.max() * RES)); v0, v1 = int(vs.min() * RES), int(math.ceil(vs.max() * RES))
                if u1 > u0 and v1 > v0 and rgb[v0:v1, u0:u1].max() < 0.02:
                    sl = (slice(max(0, v0 - m_), v1 + m_), slice(max(0, u0 - m_), u1 + m_))
                    rgb[sl] = np.maximum(rgb[sl], 0.4)
                    buried += 1
        print("  buried faces filled:", buried)
        enc = srgb(rgb / LM_RANGE)
        save_webp(enc, os.path.join(OUT, "lightmap_%s.webp" % atlas))
        half = enc.reshape(RES // 2, 2, RES // 2, 2, 3).mean(axis=(1, 3))
        save_webp(half, os.path.join(OUT, "lightmap_%s_2k.webp" % atlas))
        for m in mats:
            m.node_tree.nodes.remove(m.node_tree.nodes["BAKE"])
        bpy.data.images.remove(img)
        for o in objs:
            o.data.uv_layers.active = o.data.uv_layers["uv0"]
            o.data.uv_layers["uv0"].active_render = True


def bake_props(samples=None):
    """Small props: bake the same lighting straight into vertex colours."""
    samples = samples or arg("--prop-samples", 192, int)
    objs = [z.objs["props"] for z in Zone.all if "props" in z.objs] + [o for o in EXTRA if o.get("vertex_lit")]
    # Out of doors the game adds the sun itself, with moving shadows: bake only the sky and what it bounces.
    no_sun = {z.objs["props"].name for z in Zone.all if "props" in z.objs and z.cluster == "shore"}
    sun = bpy.data.objects.get("sun")
    t0 = time.time()
    scene.cycles.samples = samples
    for o in objs:
        t1 = time.time()
        if sun:
            sun.hide_render = o.name in no_sun
        was_hidden = o.hide_render
        o.hide_render = False
        col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        o.data.color_attributes.active_color = col
        o.data.color_attributes.render_color_index = 0
        _edit([o])
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
        vc = np.empty(len(col.data) * 4, np.float32)
        col.data.foreach_get("color", vc)
        vc = vc.reshape(-1, 4)
        vc[:, :3] = np.sqrt(np.clip(vc[:, :3] / LM_RANGE, 0, 1))      # as a square root: 8-bit vertex colours keep the dark end
        vc[:, 3] = 1
        col.data.foreach_set("color", vc.ravel())
        o.hide_render = was_hidden
        print("  props %-22s %7d corners  %.1fs" % (o.name, len(col.data), time.time() - t1), flush=True)
    if sun:
        sun.hide_render = False
    print("props vertex bake (%d objects): %.1fs" % (len(objs), time.time() - t0))


def render_probes():
    """Render an equirectangular panorama at each probe; pack them into one atlas (Reinhard-encoded)."""
    if not PROBES:
        return {}
    cam_d = bpy.data.cameras.new("probe")
    cam_d.type = "PANO"
    cam_d.panorama_type = "EQUIRECTANGULAR"
    cam_d.clip_start = 0.02
    cam = bpy.data.objects.new("probe", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.rotation_euler = (math.pi / 2, 0, -math.pi / 2)      # forward +X, so the image matches three.js's equirect lookup
    w, h = PROBE_RES, PROBE_RES // 2
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_depth = "32"
    scene.render.film_transparent = False
    scene.cycles.samples = PROBE_SAMPLES
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Raw" if "Raw" in [i.identifier for i in type(scene.view_settings).bl_rna.properties["view_transform"].enum_items] else "Standard"
    cols = 4
    rows = math.ceil(len(PROBES) / cols)
    sheet = np.zeros((rows * h, cols * w, 3), np.float32)
    info = {}
    t0 = time.time()
    for i, p in enumerate(PROBES):
        cam.location = p["pos"]
        path = os.path.join(CACHE, "probe.exr")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path)
        px = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(px)
        bpy.data.images.remove(im)
        rgb = np.maximum(px.reshape(h, w, 4)[..., :3], 0)
        r, c = divmod(i, cols)
        sheet[r * h:(r + 1) * h, c * w:(c + 1) * w] = rgb          # row 0 of each tile = straight down
        z = p["zone"]
        lx, ly, lz = p["local"]
        o = z.off
        d = {"i": i, "pos": [round(lx + o.x, 3), round(lz + o.z, 3), round(-(ly + o.y), 3)]}
        if p["box"]:
            x0, y0, z0, x1, y1, z1 = p["box"]
            d["box"] = [round(x0 + o.x, 3), round(z0 + o.z, 3), round(-(y1 + o.y), 3), round(x1 + o.x, 3), round(z1 + o.z, 3), round(-(y0 + o.y), 3)]
        info[p["name"]] = d
    print("probes: %d rendered in %.1fs" % (len(PROBES), time.time() - t0))
    enc = srgb(sheet / (1 + sheet))
    save_webp(enc, os.path.join(OUT, "probes.webp"), quality=90)
    bpy.data.objects.remove(cam)
    return {"cols": cols, "rows": rows, "w": w, "h": h, "probes": info}


def export_glb(name="mall.glb"):
    for z in Zone.all:
        if z.kind != "static":
            for o in z.objs.values():
                o.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    skip = set(BAKE_ONLY)
    for ob in scene.objects:
        if ob.type == "MESH" and ob not in skip:
            ob.hide_render = False
            ob.select_set(True)
    path = os.path.join(OUT, name)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_apply=True, export_texcoords=True, export_normals=True, export_yup=True,
        export_image_format="WEBP", export_image_quality=86, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_animations=False, export_cameras=False, export_lights=False,
    )
    print("wrote", name, os.path.getsize(path) // 1024, "KiB")


def want(cluster):
    return not ONLY or cluster in ONLY
