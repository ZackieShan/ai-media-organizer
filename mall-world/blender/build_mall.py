"""
THE MALL WORLD - Blender build script.

Generates the whole mall procedurally, bakes its lighting with Cycles into a
lightmap, and exports everything the web game needs:

    assets/mall.glb       geometry + materials + albedo textures
    assets/lightmap.webp  baked diffuse lighting (second UV set)
    assets/lightmap_2k.webp   half-size copy for phones
    assets/world.json     colliders, spawn points, triggers, signs
    blender/mall.blend    the scene, to open and edit in Blender

Run:   python3 blender/build_mall.py [--res 4096] [--samples 96] [--no-bake]
  or:  blender -b -P blender/build_mall.py -- --res 4096

Blender axes: +X east, +Y north, +Z up.  The mall's ocean side is south (-Y).
"""
import bpy, bmesh, addon_utils
import numpy as np
import json, math, os, random, sys, time
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]


def arg(name, default, cast=int):
    return cast(argv[argv.index(name) + 1]) if name in argv else default


RES = arg("--res", 4096)
SAMPLES = arg("--samples", 96)
BAKE = "--no-bake" not in argv
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
os.makedirs(OUT, exist_ok=True)
CACHE = os.path.join(ROOT, "blender", "cache")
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
# textures (generated with numpy, packed into the .blend / .glb)
# --------------------------------------------------------------------------


def make_image(name, arr):
    arr = np.clip(np.asarray(arr, dtype=np.float32), 0, 1)
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.dstack([arr, np.ones((h, w), np.float32)])
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(arr[::-1].ravel())
    img.pack()
    return img


def noise(n, scale=1.0):
    return (rng.random((n, n, 1)).astype(np.float32) - 0.5) * scale


def tiles(n, count, base, grout, jitter=0.03, line=2):
    a = np.zeros((n, n, 3), np.float32)
    s = n // count
    for i in range(count):
        for j in range(count):
            a[i * s:(i + 1) * s, j * s:(j + 1) * s] = np.array(base) * (1 + rng.uniform(-jitter, jitter))
    a += noise(n, 0.025)
    for i in range(count):
        a[i * s:i * s + line, :] = grout
        a[:, i * s:i * s + line] = grout
    return a


def speckle(n, base, colors, density=0.02, grain=0.03):
    a = np.ones((n, n, 3), np.float32) * np.array(base, np.float32)
    a += noise(n, grain)
    m = rng.random((n, n))
    for k, c in enumerate(colors):
        lo = k * density
        a[(m >= lo) & (m < lo + density)] = c
    return a


def carpet_confetti(n):
    """Dark arcade carpet with neon squiggles."""
    a = np.ones((n, n, 3), np.float32) * np.array([0.05, 0.04, 0.12], np.float32)
    a += noise(n, 0.03)
    neon = [(1, 0.2, 0.7), (0.1, 0.9, 0.95), (1, 0.85, 0.1), (0.5, 0.3, 1), (0.2, 1, 0.5)]
    yy, xx = np.mgrid[0:n, 0:n]
    for _ in range(46):
        cx, cy = rng.integers(0, n, 2)
        c = neon[rng.integers(0, len(neon))]
        kind = rng.integers(0, 3)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                dx, dy = xx - cx - ox, yy - cy - oy
                if kind == 0:      # ring
                    r = np.hypot(dx, dy)
                    m = np.abs(r - 13) < 2.5
                elif kind == 1:    # zig-zag
                    m = (np.abs(dy - 7 * np.sign(np.sin(dx * 0.35))) < 2.2) & (np.abs(dx) < 26)
                else:              # triangle
                    m = (dy > -11) & (dy < 11) & (np.abs(dx) < (dy + 11) * 0.6) & ~((dy > -7) & (dy < 8) & (np.abs(dx) < (dy + 7) * 0.45))
                a[m] = c
    return a


def shelf_tex(n):
    """A wall of stocked shelves: five rows of little product boxes."""
    a = np.ones((n, n, 3), np.float32) * 0.16
    rows = 5
    rh = n // rows
    pal = [(0.9, 0.3, 0.3), (0.95, 0.8, 0.3), (0.3, 0.65, 0.85), (0.35, 0.75, 0.5), (0.85, 0.5, 0.8),
           (0.95, 0.6, 0.3), (0.9, 0.9, 0.88), (0.3, 0.35, 0.6)]
    for r in range(rows):
        y0 = r * rh
        a[y0:y0 + 6] = 0.75          # shelf board (image row 0 = top)
        x = 4
        while x < n - 10:
            w = int(rng.integers(14, 34))
            h = int(rng.integers(rh // 2, rh - 16))
            c = np.array(pal[rng.integers(0, len(pal))]) * rng.uniform(0.75, 1.0)
            a[y0 + rh - h:y0 + rh, x:min(x + w, n)] = c
            a[y0 + rh - h + h // 3:y0 + rh - h + h // 3 + 3, x:min(x + w, n)] = c * 0.6
            x += w + 2
    return a


def gate_tex(n):
    """Roll-down security grille, with alpha."""
    a = np.zeros((n, n, 4), np.float32)
    col = np.array([0.72, 0.72, 0.74, 1], np.float32)
    k = 8
    s = n // k
    for i in range(k):
        a[i * s:i * s + 3, :] = col                     # horizontal rods
        off = (s // 2) if i % 2 else 0
        for j in range(k):
            x = (j * s + off) % n
            a[i * s:(i + 1) * s, x:x + 4] = col * [0.85, 0.85, 0.85, 1]   # links
    return a


def wave_tex(w, h):
    """Frozen wave: dark glassy belly, pale translucent crest, foam on the lip."""
    v = np.linspace(0, 1, h)[:, None]               # 0 = base, 1 = lip
    deep = np.array([0.05, 0.22, 0.28]); mid = np.array([0.10, 0.42, 0.46]); crest = np.array([0.55, 0.86, 0.80])
    k1 = np.clip(v / 0.55, 0, 1); k2 = np.clip((v - 0.55) / 0.3, 0, 1) ** 1.5
    col = (deep * (1 - k1) + mid * k1) * (1 - k2) + crest * k2
    shade = 1 - 0.45 * np.clip((v - 0.86) / 0.14, 0, 1)                 # underside of the curl
    a = np.repeat((col * shade)[:, None, :], w, axis=1).astype(np.float32)
    # long streaks of foam being drawn up the face
    streak = np.zeros((h, w), np.float32)
    for _ in range(70):
        x = rng.integers(0, w); v0 = rng.uniform(0.05, 0.7); ln = rng.uniform(0.08, 0.3); wd = rng.integers(1, 3)
        r0, r1 = int(v0 * h), int(min(1, v0 + ln) * h)
        for dx in range(wd):
            streak[r0:r1, (x + dx) % w] = rng.uniform(0.15, 0.5)
    a = a + streak[..., None] * np.array([0.6, 0.8, 0.8], np.float32)
    foam = (rng.random((h, w)) < np.clip((v - 0.80) * 4.5, 0, 0.92)).astype(np.float32)[..., None]
    a = a * (1 - foam) + foam * np.array([0.96, 0.98, 0.97], np.float32)
    haze = np.array([0.80, 0.84, 0.83], np.float32)    # distance haze baked in
    a = a * 0.66 + haze * 0.34
    return a[::-1]


IMG = {
    "tile_cream": make_image("tile_cream", tiles(512, 4, (0.84, 0.80, 0.72), (0.55, 0.52, 0.47))),
    "tile_teal": make_image("tile_teal", tiles(256, 4, (0.30, 0.56, 0.55), (0.18, 0.33, 0.33), 0.05)),
    "tile_check": make_image("tile_check", np.kron(np.array([[1, 0], [0, 1]], np.float32)[..., None] * np.array([0.9, 0.87, 0.8]) +
                                                   np.array([[0, 1], [1, 0]], np.float32)[..., None] * np.array([0.80, 0.42, 0.38]),
                                                   np.ones((128, 128, 1), np.float32)) + noise(256, 0.03)),
    "terrazzo": make_image("terrazzo", speckle(512, (0.80, 0.77, 0.72), [(0.35, 0.55, 0.55), (0.75, 0.45, 0.5), (0.3, 0.3, 0.32), (0.95, 0.93, 0.9)], 0.018)),
    "carpet_blue": make_image("carpet_blue", speckle(256, (0.30, 0.36, 0.46), [(0.22, 0.27, 0.36), (0.40, 0.46, 0.56)], 0.2, 0.07)),
    "carpet_mauve": make_image("carpet_mauve", speckle(256, (0.52, 0.36, 0.44), [(0.42, 0.28, 0.36), (0.60, 0.44, 0.5), (0.3, 0.5, 0.5)], 0.12, 0.07)),
    "carpet_red": make_image("carpet_red", speckle(256, (0.30, 0.07, 0.09), [(0.22, 0.05, 0.07), (0.4, 0.12, 0.1)], 0.2, 0.05)),
    "carpet_arcade": make_image("carpet_arcade", carpet_confetti(512)),
    "ceiling": make_image("ceiling", speckle(256, (0.90, 0.89, 0.86), [(0.80, 0.79, 0.76)], 0.05, 0.02) *
                          (1 - 0.35 * ((np.arange(256) % 128 < 2)[None, :, None] | (np.arange(256) % 128 < 2)[:, None, None]))),
    "vinyl": make_image("vinyl", speckle(256, (0.62, 0.62, 0.58), [(0.5, 0.5, 0.47), (0.72, 0.72, 0.68)], 0.08, 0.02)),
    "shelf": make_image("shelf", shelf_tex(512)),
    "gate": make_image("gate", gate_tex(256)),
    "sand": make_image("sand", speckle(512, (0.86, 0.78, 0.62), [(0.78, 0.70, 0.55), (0.92, 0.85, 0.70)], 0.15, 0.05)),
    "wave": make_image("wave", wave_tex(256, 512)),
}

# --------------------------------------------------------------------------
# materials
# --------------------------------------------------------------------------
MATS = {}
TILE = {}      # material -> (u metres, v metres) per UV unit, for world-projected UVs


def mat(name, color=(0.8, 0.8, 0.8), tex=None, tile=1.0, emit=0.0, rough=0.85, alpha=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    if tex:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = IMG[tex]
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        if alpha:
            nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
            m.blend_method = "CLIP" if hasattr(m, "blend_method") else m.blend_method
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    MATS[name] = m
    TILE[name] = tile if isinstance(tile, tuple) else (tile, tile)
    return m


# architecture
mat("wall", (0.83, 0.80, 0.74))
mat("wall_ext", (0.52, 0.47, 0.40))
mat("wall_staff", (0.74, 0.70, 0.58))
mat("wall_dark", (0.16, 0.04, 0.06))
mat("wall_arcade", (0.07, 0.06, 0.14))
mat("trim", (0.30, 0.55, 0.54))
mat("floor_tile", tex="tile_cream", tile=2.4)
mat("floor_teal", tex="tile_teal", tile=2.4)
mat("floor_aisle", tex="tile_cream", tile=2.4)
mat("floor_check", tex="tile_check", tile=1.2)
mat("floor_terrazzo", tex="terrazzo", tile=3.0)
mat("carpet_blue", tex="carpet_blue", tile=2.0)
mat("carpet_mauve", tex="carpet_mauve", tile=2.0)
mat("carpet_red", tex="carpet_red", tile=2.0)
mat("carpet_arcade", tex="carpet_arcade", tile=3.0)
mat("floor_vinyl", tex="vinyl", tile=2.0)
mat("ceiling", tex="ceiling", tile=1.2)
mat("ceiling_dark", (0.05, 0.05, 0.07))
mat("shelf", tex="shelf", tile=(2.4, 2.2))
mat("wood", (0.50, 0.33, 0.20))
mat("metal", (0.55, 0.56, 0.58), rough=0.5)
mat("dark", (0.08, 0.08, 0.09))
mat("white", (0.9, 0.9, 0.88))
mat("plant", (0.16, 0.42, 0.20))
mat("planter", (0.62, 0.42, 0.36))
mat("stone", (0.70, 0.68, 0.64))
mat("seat_red", (0.45, 0.08, 0.10))
mat("counter", (0.85, 0.83, 0.80))
mat("door_staff", (0.38, 0.44, 0.50))
ACCENTS = {
    "teal": (0.25, 0.62, 0.60), "mauve": (0.72, 0.45, 0.60), "peach": (0.95, 0.70, 0.55),
    "lavender": (0.62, 0.55, 0.80), "mint": (0.60, 0.85, 0.72), "butter": (0.95, 0.88, 0.60),
    "coral": (0.92, 0.50, 0.45), "sky": (0.55, 0.75, 0.90),
}
for k, c in ACCENTS.items():
    mat("acc_" + k, c)
for i, c in enumerate([(0.85, 0.25, 0.3), (0.2, 0.45, 0.7), (0.95, 0.85, 0.4), (0.3, 0.6, 0.45), (0.9, 0.9, 0.9), (0.15, 0.15, 0.18)]):
    mat("cloth_%d" % i, c)

# emitters (exported, drawn unlit in game)
mat("light_panel", (1.0, 0.96, 0.88), emit=11.0)
mat("light_cool", (0.86, 0.95, 1.0), emit=11.0)
mat("light_warm", (1.0, 0.78, 0.5), emit=9.0)
mat("neon_pink", (1.0, 0.25, 0.65), emit=14.0)
mat("neon_teal", (0.15, 0.95, 0.9), emit=14.0)
mat("neon_purple", (0.6, 0.3, 1.0), emit=14.0)
mat("neon_yellow", (1.0, 0.85, 0.2), emit=12.0)
mat("heat_lamp", (1.0, 0.45, 0.12), emit=16.0)
mat("daylight", (1.0, 0.97, 0.9), emit=60.0)
mat("water", (0.30, 0.72, 0.74), emit=0.6)
for i, c in enumerate([(0.2, 0.9, 0.4), (0.95, 0.3, 0.3), (0.3, 0.5, 1.0), (1.0, 0.8, 0.2), (0.9, 0.3, 0.9)]):
    mat("screen_%d" % i, c, emit=11.0)
mat("movie", (0.75, 0.82, 1.0), emit=9.0)
mat("neon_soft", (0.15, 0.95, 0.9), emit=5.0)
mat("neon_arc_a", (0.6, 0.3, 1.0), emit=45.0)
mat("neon_arc_b", (0.15, 0.95, 0.9), emit=45.0)

# outdoors (exported, drawn unlit in game)
mat("sand", tex="sand", tile=6.0)
mat("ocean", (0.20, 0.52, 0.56))
mat("foam", (0.95, 0.97, 0.96))
mat("wave", tex="wave")
mat("hotel", (0.80, 0.80, 0.80))
mat("hotel_lit", (1.0, 0.86, 0.6), emit=3.0)
mat("gate", tex="gate", tile=0.6, alpha=True)
mat("glass", (0.7, 0.85, 0.9))

# things that move (lit in real time in game)
mat("mannequin", (0.88, 0.87, 0.84), rough=0.35)
mat("trolley_red", (0.62, 0.12, 0.12), rough=0.5)
mat("trolley_cream", (0.92, 0.88, 0.76), rough=0.5)
mat("trolley_window", (1.0, 0.85, 0.55), emit=2.0)
mat("door_exit", (0.30, 0.32, 0.34), rough=0.5)

# --------------------------------------------------------------------------
# geometry accumulation
# --------------------------------------------------------------------------
COLLIDERS = []   # [x0, y0, x1, y1] in Blender coords, converted on export
WORLD = {"signs": [], "cards": [], "mannequins": [], "family": [], "zones": {}, "shoppers": []}


def collide(x0, y0, x1, y1):
    COLLIDERS.append([min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)])


class Geo:
    """Collects quads/primitives, then becomes one Blender mesh object."""

    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.uvs, self.fmat, self.smooth = [], [], [], [], []
        self.mats = []

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def poly(self, pts, m, uvs=None, smooth=False):
        """pts counter-clockwise seen from the visible side."""
        n = len(self.verts)
        self.verts += [tuple(p) for p in pts]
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
        self.uvs.append(uvs)
        self.fmat.append(self._mi(m))
        self.smooth.append(smooth)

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

    def cyl(self, cx, cy, z0, z1, r, m, segs=20, r_top=None, cap_top=True, cap_bottom=False, axis="z"):
        r_top = r if r_top is None else r_top

        def P(a, rad, z):
            c, s = math.cos(a) * rad, math.sin(a) * rad
            if axis == "z":
                return (cx + c, cy + s, z)
            return (cx + c, z, cy + s)   # axis 'y': cx,cy are x,z centre; z0,z1 are y range

        flip = axis == "y"
        ring0 = [P(2 * math.pi * i / segs, r, z0) for i in range(segs)]
        ring1 = [P(2 * math.pi * i / segs, r_top, z1) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            q = [ring0[i], ring0[j], ring1[j], ring1[i]]
            self.poly(q[::-1] if flip else q, m, smooth=True)
        if cap_top:
            self.poly(ring1[::-1] if flip else ring1, m)
        if cap_bottom:
            self.poly(ring0 if flip else ring0[::-1], m)

    def bm_add(self, bm, m, smooth=True):
        """Append a bmesh (already positioned) as polygons."""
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
        """Unit icosphere pushed through an arbitrary matrix (leaves, fronds)."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        bmesh.ops.transform(bm, matrix=mtx, verts=bm.verts)
        self.bm_add(bm, m, smooth)
        bm.free()

    def limb(self, p0, p1, r0, r1, m, segs=10):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r0, radius2=r1, depth=d.length)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=Matrix.Translation((p0 + p1) / 2) @ rot, verts=bm.verts)
        self.bm_add(bm, m)
        bm.free()

    def build(self, lightmap=False):
        me = bpy.data.meshes.new(self.name)
        # weld shared verts of smooth faces so normals interpolate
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
        li = 0
        for pi, p in enumerate(me.polygons):
            p.material_index = self.fmat[pi]
            p.use_smooth = self.smooth[pi]
            for k in range(p.loop_total):
                uv.data[p.loop_start + k].uv = self.uvs[pi][k]
        me.update()
        ob = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(ob)
        return ob


baked = Geo("baked")          # static architecture, lightmapped
props = Geo("props")          # small static props, lighting baked to vertex colours
emit = Geo("emit")            # light panels, neon, screens: unlit in game, light sources in the bake
outdoor = Geo("outdoor")      # sand, sea, wave, hotel: unlit in game
gates = Geo("gates")          # security grilles (alpha)
glass = Geo("glass")          # window panes
blockers = Geo("blockers")    # roof slabs: bake-only, keep the sun out
ghost = Geo("ghost_emit")     # bake-only emitters (shop signs are drawn by the game)

# --------------------------------------------------------------------------
# architecture helpers
# --------------------------------------------------------------------------


def wall_x(y, x0, x1, mats=("wall", "wall"), gaps=(), top=TOP, ext=(True, True), z0=0.0):
    """Wall along X at y. mats = (south face, north face). gaps = [(a, b, height)]."""
    a = x0 - (T / 2 if ext[0] else 0)
    end = x1 + (T / 2 if ext[1] else 0)
    fm = {"y-": mats[0], "y+": mats[1]}
    for g0, g1, gh in sorted(gaps):
        if g0 > a:
            baked.box(a, y - T / 2, z0, g0, y + T / 2, top, mats[0], skip="z-z+", mats=fm, solid=True)
        if gh < top:
            baked.box(g0, y - T / 2, gh, g1, y + T / 2, top, mats[0], skip="z+x-x+", mats=fm)
        a = g1
    if end > a:
        baked.box(a, y - T / 2, z0, end, y + T / 2, top, mats[0], skip="z-z+", mats=fm, solid=True)


def wall_y(x, y0, y1, mats=("wall", "wall"), gaps=(), top=TOP, ext=(True, True), z0=0.0):
    """Wall along Y at x. mats = (west face, east face)."""
    a = y0 - (T / 2 if ext[0] else 0)
    end = y1 + (T / 2 if ext[1] else 0)
    fm = {"x-": mats[0], "x+": mats[1]}
    for g0, g1, gh in sorted(gaps):
        if g0 > a:
            baked.box(x - T / 2, a, z0, x + T / 2, g0, top, mats[0], skip="z-z+", mats=fm, solid=True)
        if gh < top:
            baked.box(x - T / 2, g0, gh, x + T / 2, g1, top, mats[0], skip="z+y-y+", mats=fm)
        a = g1
    if end > a:
        baked.box(x - T / 2, a, z0, x + T / 2, end, top, mats[0], skip="z-z+", mats=fm, solid=True)


def room(x0, y0, x1, y1, h, floor, ceil="ceiling", roof=True, hole=None):
    """Floor + ceiling for a room (interior extents), plus a roof slab for the bake."""
    e = T / 2
    baked.rect_up(x0 - e, y0 - e, x1 + e, y1 + e, 0, floor)
    if hole is None:
        baked.rect_down(x0 - e, y0 - e, x1 + e, y1 + e, h, ceil)
        if roof:
            blockers.box(x0 - e / 2, y0 - e / 2, h + 0.02, x1 + e / 2, y1 + e / 2, h + 0.4, "dark")
    else:
        hx0, hy0, hx1, hy1 = hole
        for (a0, b0, a1, b1) in ((x0 - e, y0 - e, x1 + e, hy0), (x0 - e, hy1, x1 + e, y1 + e),
                                 (x0 - e, hy0, hx0, hy1), (hx1, hy0, x1 + e, hy1)):
            baked.rect_down(a0, b0, a1, b1, h, ceil)
            blockers.box(a0 + e / 2 * (a0 < x0), b0 + e / 2 * (b0 < y0), h + 0.02, a1 - e / 2 * (a1 > x1), b1 - e / 2 * (b1 > y1), h + 0.4, "dark")


def panels(x0, y0, x1, y1, h, sx=4.0, sy=4.0, m="light_panel", w=1.2, d=0.6):
    """Grid of ceiling light panels."""
    nx = max(1, round((x1 - x0) / sx)); ny = max(1, round((y1 - y0) / sy))
    for i in range(nx):
        for j in range(ny):
            cx = x0 + (x1 - x0) * (i + 0.5) / nx
            cy = y0 + (y1 - y0) * (j + 0.5) / ny
            emit.rect_down(cx - w / 2, cy - d / 2, cx + w / 2, cy + d / 2, h - 0.02, m)


def sign(x, y, z, w, h, facing, color, shop=True):
    """Unreadable shop sign: drawn by the game, but glows in the bake.
    facing: 'n','s','e','w' = direction the sign faces."""
    WORLD["signs"].append({"p": [x, y, z], "w": w, "h": h, "f": facing, "c": list(color)})
    name = "sign_%d" % len(WORLD["signs"])
    mat(name, color, emit=4.0)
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
    hx, hy = (L / 2, 0.25) if along == "x" else (0.25, L / 2)
    props.box(x - hx, y - hy, 0.38, x + hx, y + hy, 0.46, "wood")
    for s in (-0.8, 0.8):
        ox, oy = (s * L / 2 * 0.85, 0) if along == "x" else (0, s * L / 2 * 0.85)
        props.box(x + ox - 0.05, y + oy - 0.2, 0, x + ox + 0.05, y + oy + 0.2, 0.38, "metal", skip="z-z+")
    collide(x - hx, y - hy, x + hx, y + hy)


def planter(x, y, s=0.7, tall=False):
    props.box(x - s, y - s, 0, x + s, y + s, 0.55, "planter", skip="z-")
    if tall:   # indoor palm
        props.cyl(x, y, 0.55, 2.7, 0.09, "wood", segs=8, r_top=0.06)
        for k in range(9):
            a = k * 2 * math.pi / 9 + 0.2
            droop = 0.35 + 0.25 * (k % 2)
            mtx = (Matrix.Translation((x, y, 2.7)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(droop, 4, "Y")
                   @ Matrix.Translation((0.72, 0, 0)) @ Matrix.Diagonal((0.78, 0.17, 0.035, 1)))
            props.blob(mtx, "plant")
    else:
        for k in range(5):
            a = k * 2.4
            props.ball((x + math.cos(a) * s * 0.4, y + math.sin(a) * s * 0.4, 0.75 + 0.12 * (k % 3)), s * 0.55, "plant", subdiv=1, smooth=False)
    collide(x - s, y - s, x + s, y + s)


def shelves_x(x0, x1, y, side, m="shelf"):
    """Shelf unit along X against a wall at y; side=+1 faces north, -1 faces south."""
    d = 0.45
    y0, y1 = (y, y + d) if side > 0 else (y - d, y)
    baked.box(x0, y0, 0, x1, y1, 2.2, "dark", skip="z-" + ("y-" if side > 0 else "y+"),
              mats={("y+" if side > 0 else "y-"): m})
    collide(x0, y0, x1, y1)


def shelves_y(y0, y1, x, side, m="shelf"):
    d = 0.45
    x0, x1 = (x, x + d) if side > 0 else (x - d, x)
    baked.box(x0, y0, 0, x1, y1, 2.2, "dark", skip="z-" + ("x-" if side > 0 else "x+"),
              mats={("x+" if side > 0 else "x-"): m})
    collide(x0, y0, x1, y1)


def table_set(x, y, chairs=4):
    props.cyl(x, y, 0.70, 0.75, 0.55, "white", segs=20, cap_bottom=True)
    props.cyl(x, y, 0.03, 0.70, 0.05, "metal", segs=8, cap_top=False)
    props.cyl(x, y, 0, 0.03, 0.28, "metal", segs=12)
    collide(x - 0.45, y - 0.45, x + 0.45, y + 0.45)
    seats = []
    for k in range(chairs):
        a = k * math.pi / 2
        cx, cy = x + math.cos(a) * 0.85, y + math.sin(a) * 0.85
        props.box(cx - 0.2, cy - 0.2, 0.40, cx + 0.2, cy + 0.2, 0.45, "acc_coral")
        props.cyl(cx, cy, 0, 0.40, 0.03, "metal", segs=6, cap_top=False)
        bx, by = cx + math.cos(a) * 0.2, cy + math.sin(a) * 0.2
        if k % 2 == 0:
            props.box(bx - 0.025, by - 0.2, 0.45, bx + 0.025, by + 0.2, 0.85, "acc_coral")
        else:
            props.box(bx - 0.2, by - 0.025, 0.45, bx + 0.2, by + 0.025, 0.85, "acc_coral")
        seats.append((cx, cy, a + math.pi))     # yaw so the sitter faces the table
    return seats


def rack(x, y, along="x", L=1.8):
    """Clothes rack with hanging garments."""
    dx, dy = (1, 0) if along == "x" else (0, 1)
    for s in (-1, 1):
        px, py = x + dx * s * L / 2, y + dy * s * L / 2
        props.box(px - 0.025, py - 0.025, 0, px + 0.025, py + 0.025, 1.55, "metal", skip="z-")
        props.box(px - (0.03 if dx else 0.3), py - (0.3 if dx else 0.03), 0, px + (0.03 if dx else 0.3), py + (0.3 if dx else 0.03), 0.04, "metal", skip="z-")
    props.box(x - dx * L / 2 - 0.02 * dy, y - dy * L / 2 - 0.02 * dx, 1.50, x + dx * L / 2 + 0.02 * dy, y + dy * L / 2 + 0.02 * dx, 1.54, "metal")
    n = int(L / 0.2)
    for i in range(n):
        t = -L / 2 + 0.15 + i * (L - 0.3) / max(1, n - 1)
        cx, cy = x + dx * t, y + dy * t
        ln = random.uniform(0.6, 0.95)
        m = "cloth_%d" % random.randrange(6)
        if dx:
            props.box(cx - 0.035, cy - 0.24, 1.48 - ln, cx + 0.035, cy + 0.24, 1.48, m)
        else:
            props.box(cx - 0.24, cy - 0.035, 1.48 - ln, cx + 0.24, cy + 0.035, 1.48, m)
    if dx:
        collide(x - L / 2, y - 0.25, x + L / 2, y + 0.25)
    else:
        collide(x - 0.25, y - L / 2, x + 0.25, y + L / 2)


# --------------------------------------------------------------------------
# THE MALL
# --------------------------------------------------------------------------
H_CON, H_STORE, H_COURT = 5.5, 4.0, 9.0
GAP_H = 3.4

# ---- concourse (two arms either side of the centre court) ----------------
for (xa, xb) in ((-46, -11), (11, 46)):
    room(xa, -5, xb, 5, H_CON, "floor_tile")
    baked.rect_up(xa, -1.2, xb, 1.2, 0.01, "floor_teal")          # accent band
    panels(xa + 1, -3.6, xb - 1, 3.6, H_CON, sx=5.0, sy=3.6)
    # neon trim along the bulkheads
    emit.box(xa + 0.5, 5 - T / 2 - 0.05, 4.9, xb - 0.5, 5 - T / 2, 4.98, "neon_pink", skip="y+")
    emit.box(xa + 0.5, -5 + T / 2, 4.9, xb - 0.5, -5 + T / 2 + 0.05, 4.98, "neon_teal", skip="y-")
    for x in (xa + 8.5, xa + 26.5):
        bench(x, 2.4); bench(x, -2.4)
        planter(x + 3.0, 0.0, 0.6)
    WORLD["zones"]["concourse_w" if xa < 0 else "concourse_e"] = [xa, -5, xb, 5]

# ---- shops ----------------------------------------------------------------
SLOTS_W = [(-46, -37.25), (-37.25, -28.5), (-28.5, -19.75), (-19.75, -11)]
SLOTS_E = [(11, 19.75), (19.75, 28.5), (28.5, 37.25), (37.25, 46)]
# (slot, side, kind, accent, floor, sign colour)
SHOPS = [
    (SLOTS_W[0], +1, "open", "mauve", "carpet_mauve", (1.0, 0.25, 0.3)),      # the clothing store: the dream starts here
    (SLOTS_W[1], +1, "gated", "butter", "carpet_blue", (0.3, 0.6, 1.0)),      # books
    (SLOTS_W[2], +1, "open", "peach", "floor_tile", (1.0, 0.6, 0.2)),         # candles (cinnamon)
    (SLOTS_W[3], +1, "gated", "sky", "carpet_blue", (1.0, 0.9, 0.3)),         # records
    (SLOTS_W[0], -1, "gated", "mint", "floor_tile", (0.3, 0.9, 0.6)),
    (SLOTS_W[1], -1, "open", "lavender", "carpet_blue", (0.8, 0.5, 1.0)),     # toys
    (SLOTS_W[2], -1, "gated", "coral", "carpet_mauve", (1.0, 0.4, 0.6)),
    (SLOTS_W[3], -1, "open", "teal", "floor_tile", (0.2, 0.9, 0.9)),          # shoes
    (SLOTS_E[0], +1, "gated", "lavender", "carpet_mauve", (1.0, 0.5, 0.8)),
    (SLOTS_E[3], +1, "open", "mint", "floor_tile", (0.4, 1.0, 0.5)),
    (SLOTS_E[0], -1, "open", "butter", "carpet_blue", (1.0, 0.8, 0.3)),
    (SLOTS_E[1], -1, "gated", "peach", "floor_tile", (1.0, 0.45, 0.2)),
    (SLOTS_E[2], -1, "gated", "sky", "carpet_blue", (0.4, 0.7, 1.0)),
]
front_gaps = {(+1, -1): [], (+1, 1): [], (-1, -1): [], (-1, 1): []}      # (side, arm) -> gaps

for (xa, xb), side, kind, accent, floor, scol in SHOPS:
    arm = -1 if xa < 0 else 1
    cx = (xa + xb) / 2
    yf, yb = 5 * side, 14 * side
    front_gaps[(side, arm)].append((cx - 3, cx + 3, GAP_H))
    room(xa, min(yf, yb), xb, max(yf, yb), H_STORE, floor)
    panels(xa + 0.8, min(yf, yb) + 1, xb - 0.8, max(yf, yb) - 1, H_STORE, sx=3.0, sy=3.0,
           m="light_cool" if kind == "gated" else "light_panel")
    acc = "acc_" + accent
    # back wall, inner face in the shop's accent colour
    first, last = xa in (-46, 11), xb in (-11, 46)
    wall_x(yb, xa, xb, mats=(acc, "wall_ext") if side > 0 else ("wall_ext", acc), ext=(first, last))
    sign(cx, yf - side * (T / 2), GAP_H + 0.75, 4.6, 0.8, "s" if side > 0 else "n", scol)
    # stock
    inner = yb - side * T / 2
    shelves_x(xa + 0.6, xb - 0.6, inner, -side)
    for sx_, sd in ((xa + T / 2, +1), (xb - T / 2, -1)):
        shelves_y(min(yf, yb) + 2.2, max(yf, yb) - 0.8, sx_, sd)
    baked.box(cx - 1.4, (yf + yb) / 2 - 0.5, 0, cx + 1.4, (yf + yb) / 2 + 0.5, 0.8, "counter", skip="z-", solid=True)
    for k in range(6):
        m = "cloth_%d" % random.randrange(6)
        px = cx - 1.1 + k * 0.44
        props.box(px - 0.15, (yf + yb) / 2 - 0.2, 0.8, px + 0.15, (yf + yb) / 2 + 0.2, 0.8 + random.uniform(0.12, 0.3), m, skip="z-")
    if kind == "gated":
        yg = yf + side * 0.05
        gates.poly([(cx - 3, yg, 0), (cx + 3, yg, 0), (cx + 3, yg, GAP_H), (cx - 3, yg, GAP_H)], "gate")
        collide(cx - 3, yf - 0.1, cx + 3, yf + 0.1)

# the movie theatre takes two slots on the north-east arm
front_gaps[(+1, 1)].append((25.5, 31.5, GAP_H))
# the staff door on the south-east arm
front_gaps[(-1, 1)].append((40.4, 41.6, 2.2))

for side in (+1, -1):
    for arm, (xa, xb) in ((-1, (-46, -11)), (1, (11, 46))):
        m = ("wall", "wall") if side > 0 else ("wall", "wall")
        wall_x(5 * side, xa, xb, mats=m, gaps=front_gaps[(side, arm)], ext=(False, False))

# shop dividers (accent colour of the shop on each side)


def acc_at(slot, side):
    for (s, sd, kind, accent, floor, c) in SHOPS:
        if s == slot and sd == side:
            return "acc_" + accent
    return "wall"


for side in (+1, -1):
    for slots in (SLOTS_W, SLOTS_E):
        for i in range(1, 4):
            x = slots[i][0]
            if slots is SLOTS_E and side > 0 and i in (1, 2, 3):
                continue     # theatre walls are built below
            if slots is SLOTS_E and side < 0 and i == 3:
                wall_y(x, -14, -5, mats=(acc_at(slots[2], -1), "wall_ext"), ext=(False, False))
                continue
            y0, y1 = (5, 14) if side > 0 else (-14, -5)
            wall_y(x, y0, y1, mats=(acc_at(slots[i - 1], side), acc_at(slots[i], side)), ext=(False, False))

# ---- centre court with the fountain ---------------------------------------
room(-11, -11, 11, 11, H_COURT, "floor_terrazzo", hole=(-4, -4, 4, 4))
CT = H_COURT + 0.4
wall_y(-11, -11, 11, gaps=[(-5, 5, H_CON)], top=CT)
wall_y(11, -11, 11, gaps=[(-5, 5, H_CON)], top=CT)
wall_x(11, -11, 11, gaps=[(-6, 6, H_CON)], top=CT, ext=(False, False))
wall_x(-11, -11, 11, gaps=[(-5, 5, H_CON)], top=CT, ext=(False, False))
# stub walls where shops run deeper than the court
for x, a_w, a_e in ((-11, acc_at(SLOTS_W[3], +1), "wall_ext"), (11, "wall_ext", acc_at(SLOTS_E[0], +1))):
    wall_y(x, 11, 14, mats=(a_w, a_e), ext=(True, True))
for x, a_w, a_e in ((-11, acc_at(SLOTS_W[3], -1), "wall_ext"), (11, "wall_ext", acc_at(SLOTS_E[0], -1))):
    wall_y(x, -14, -11, mats=(a_w, a_e), ext=(True, True))
# skylight frame (casts a grid of shadow)
for k in range(-4, 5, 2):
    props.box(k - 0.06, -4, H_COURT - 0.05, k + 0.06, 4, H_COURT + 0.25, "white")
    props.box(-4, k - 0.06, H_COURT - 0.05, 4, k + 0.06, H_COURT + 0.25, "white")
glass.rect_down(-4, -4, 4, 4, H_COURT + 0.1, "glass")
# trim band + lights under the court's high ceiling
for (x0, y0, x1, y1, sk) in ((-11 + T / 2, -11 + T / 2, 11 - T / 2, -11 + T / 2 + 0.06, "y-"), (-11 + T / 2, 11 - T / 2 - 0.06, 11 - T / 2, 11 - T / 2, "y+"),
                             (-11 + T / 2, -11 + T / 2, -11 + T / 2 + 0.06, 11 - T / 2, "x-"), (11 - T / 2 - 0.06, -11 + T / 2, 11 - T / 2, 11 - T / 2, "x+")):
    emit.box(x0, y0, 6.2, x1, y1, 6.3, "neon_soft", skip=sk)
for (px, py) in ((-7.5, -7.5), (7.5, -7.5), (-7.5, 7.5), (7.5, 7.5), (0, -7.5), (0, 7.5), (-7.5, 0), (7.5, 0)):
    emit.rect_down(px - 0.6, py - 0.6, px + 0.6, py + 0.6, H_COURT - 0.02, "light_panel")
# fountain
baked.cyl(0, 0, 0, 0.6, 3.2, "stone", segs=40)
emit.cyl(0, 0, 0.60, 0.61, 2.9, "water", segs=40)
baked.cyl(0, 0, 0.6, 1.25, 1.25, "stone", segs=28)
emit.cyl(0, 0, 1.25, 1.26, 1.05, "water", segs=28)
props.cyl(0, 0, 1.25, 2.3, 0.22, "stone", segs=14, r_top=0.14)
props.ball((0, 0, 2.45), 0.3, "stone", subdiv=2)
for a in range(16):       # collider ring approximating the basin
    c, s = math.cos(a * math.pi / 8) * 2.6, math.sin(a * math.pi / 8) * 2.6
    collide(c - 0.7, s - 0.7, c + 0.7, s + 0.7)
collide(-2.3, -2.3, 2.3, 2.3)
for (px, py) in ((-8.6, -8.6), (8.6, -8.6), (-8.6, 8.6), (8.6, 8.6)):
    planter(px, py, 0.8, tall=True)
bench(-6.0, 0, "y"); bench(6.0, 0, "y"); bench(0, -6.0, "x"); bench(0, 6.0, "x")
WORLD["zones"]["court"] = [-11, -11, 11, 11]
WORLD["zones"]["candles"] = [-28.5, 5, -19.75, 14]
WORLD["cards"].append([2.2, -4.4, 1.25])

# ---- food court (north) ---------------------------------------------------
room(-6, 11, 6, 15, H_CON, "floor_terrazzo")           # the neck
wall_y(-6, 11, 15, ext=(False, False)); wall_y(6, 11, 15, ext=(False, False))
panels(-4, 11.5, 4, 14.5, H_CON, sx=4, sy=3)
room(-13, 15, 13, 39, H_CON, "floor_check")
wall_x(15, -13, 13, gaps=[(-6, 6, H_CON)])
wall_x(39, -13, 13, mats=("acc_butter", "wall_ext"))
wall_y(-13, 15, 39, mats=("wall_ext", "wall"), ext=(False, False))
wall_y(13, 15, 39, mats=("wall", "wall_ext"), ext=(False, False))
panels(-11, 16, 11, 34, H_CON, sx=5.5, sy=4.5)
# stalls along the north wall
stall_cols = [(1.0, 0.3, 0.2), (1.0, 0.8, 0.2), (0.3, 0.9, 0.5), (0.4, 0.6, 1.0), (1.0, 0.4, 0.8)]
for i in range(5):
    x0 = -12.5 + i * 5.0
    baked.box(x0 + 0.3, 35.6, 0, x0 + 4.7, 36.4, 1.05, "counter", skip="z-", solid=True)
    baked.box(x0 + 0.3, 35.5, 2.35, x0 + 4.7, 35.7, 3.3, "dark")            # menu board housing
    emit.box(x0 + 0.5, 35.48, 2.45, x0 + 4.5, 35.5, 3.2, "screen_%d" % i, skip="y+z-z+x-x+")
    emit.box(x0 + 0.6, 35.9, 1.75, x0 + 4.4, 36.1, 1.8, "heat_lamp", skip="z+")   # heat lamps
    props.box(x0 + 0.55, 35.85, 1.8, x0 + 4.45, 36.15, 1.86, "metal")
    if i:
        baked.box(x0 - 0.08, 35.6, 0, x0 + 0.08, 39 - T / 2, 3.3, "wall", skip="z-y+", solid=True)
    sign(x0 + 2.5, 35.48, 3.75, 3.6, 0.6, "s", stall_cols[i])
    # food under the lamps
    for k in range(4):
        props.box(x0 + 0.9 + k * 0.9, 35.8, 1.05, x0 + 1.5 + k * 0.9, 36.2, 1.13, "cloth_%d" % (k % 3 + 1), skip="z-")
baked.box(-12.5, 35.5, 3.3, 12.5, 35.9, H_CON, "trim", skip="z+")
FAMILY_TABLE = None
for i, tx in enumerate((-9, -4.5, 0, 4.5, 9)):
    for j, ty in enumerate((19.5, 24, 28.5, 32)):
        if (i + j) % 2 == 1 and j in (0, 3):
            continue
        seats = table_set(tx, ty)
        if (tx, ty) == (-4.5, 28.5):
            FAMILY_TABLE = (tx, ty)
            for (sx_, sy_, yaw) in seats:
                WORLD["family"].append([sx_, sy_, yaw])
for px in (-11.8, 11.8):
    planter(px, 16.6, 0.7, tall=True)
    props.cyl(px, 22, 0, 1.0, 0.3, "trim", segs=12); collide(px - 0.3, 21.7, px + 0.3, 22.3)
WORLD["zones"]["food"] = [-13, 15, 13, 39]
WORLD["zones"]["family"] = [FAMILY_TABLE[0] - 4.5, FAMILY_TABLE[1] - 4.5, FAMILY_TABLE[0] + 4.5, FAMILY_TABLE[1] + 4.5]
WORLD["cards"].append([FAMILY_TABLE[0], FAMILY_TABLE[1], 1.15])

# ---- south wing: the wall of windows --------------------------------------
room(-7, -27, 7, -11, H_CON, "floor_tile")
wall_y(-7, -27, -11, mats=("wall_ext", "wall"), ext=(True, False))
wall_y(7, -27, -11, mats=("wall", "wall_ext"), ext=(True, False))
panels(-5, -22, 5, -12, H_CON, sx=5, sy=5)
SILL, HEAD = 0.5, 4.9
baked.box(-7, -27 - T / 2, 0, 7, -27 + T / 2, SILL, "wall", skip="z-", mats={"y-": "wall_ext"}, solid=True)
baked.box(-7, -27 - T / 2, HEAD, 7, -27 + T / 2, TOP, "wall", skip="z+", mats={"y-": "wall_ext"})
for k in range(8):
    x = -7 + k * 2.0
    props.box(x - 0.07, -27 - 0.1, SILL, x + 0.07, -27 + 0.1, HEAD, "white", skip="z-z+")
glass.poly([(-7, -27, SILL), (7, -27, SILL), (7, -27, HEAD), (-7, -27, HEAD)], "glass")
collide(-7, -27.15, 7, -26.85)
bench(-3.5, -24.0); bench(3.5, -24.0)
planter(-6.0, -12.2, 0.6); planter(6.0, -12.2, 0.6)
WORLD["zones"]["windows"] = [-7, -27, 7, -17]
WORLD["cards"].append([0.0, -25.2, 1.3])

# ---- department store (west anchor) ---------------------------------------
room(-74, -16, -46, 16, 4.5, "carpet_mauve")
wall_y(-46, -16, 16, gaps=[(-4, 4, 3.6)])
wall_y(-74, -16, 16, mats=("wall_ext", "wall"))
wall_x(16, -74, -46, mats=("wall", "wall_ext"), ext=(False, False))
wall_x(-16, -74, -46, mats=("wall_ext", "wall"), ext=(False, False))
baked.rect_up(-72, -1.5, -46, 1.5, 0.01, "floor_aisle")       # tiled aisles
baked.rect_up(-61.5, -14.5, -58.5, -1.5, 0.01, "floor_aisle")
baked.rect_up(-61.5, 1.5, -58.5, 14.5, 0.01, "floor_aisle")
panels(-73, -15, -47, 15, 4.5, sx=4.6, sy=4.5)
sign(-46 + T / 2, 0, 4.45, 7.0, 1.0, "e", (0.95, 0.95, 1.0))
for (cx, cy) in ((-53, -8.5), (-53, 8.5), (-67, -8.5), (-67, 8.5)):
    baked.box(cx - 0.3, cy - 0.3, 0, cx + 0.3, cy + 0.3, 4.5, "white", skip="z-z+", solid=True)   # columns
for (qx0, qx1) in ((-57, -48.5), (-71.5, -63)):
    for (qy0, qy1) in ((3.2, 14), (-14, -3.2)):
        for rx in np.arange(qx0 + 1.2, qx1 - 0.6, 2.6):
            for ry in np.arange(qy0 + 1.2, qy1 - 0.4, 3.0):
                if abs(rx + 53) < 1.3 and abs(abs(ry) - 8.5) < 1.3 or abs(rx + 67) < 1.3 and abs(abs(ry) - 8.5) < 1.3:
                    continue
                rack(float(rx), float(ry), "x" if (int(rx) + int(ry)) % 2 else "y")
baked.box(-73.7, -4, 0, -72.9, 4, 1.0, "counter", skip="z-x-", solid=True)       # checkout
shelves_y(-15, -5, -74 + T / 2, +1); shelves_y(5, 15, -74 + T / 2, +1)
for (px, py) in ((-60, 0), (-49.5, 2.6), (-49.5, -2.6)):
    props.cyl(px, py, 0, 0.25, 1.0, "white", segs=20)                             # display plinths
    collide(px - 0.8, py - 0.8, px + 0.8, py + 0.8)
WORLD["zones"]["dept"] = [-74, -16, -46, 16]
WORLD["cards"].append([-69.5, 0.0, 1.3])
for (mx, my, yaw, pose) in ((-50.5, 6.0, -1.2, 0), (-55.5, -6.5, 0.6, 1), (-58.0, 10.5, 2.4, 0), (-64.0, 5.5, -0.4, 1),
                            (-64.5, -6.0, 1.9, 0), (-70.5, 10.0, -2.0, 1), (-70.0, -11.5, 0.9, 0), (-57.5, -12.0, 0.2, 1),
                            (-66.0, 0.0, 1.57, 0)):
    WORLD["mannequins"].append([mx, my, yaw, pose])
# two in the clothing store, one that should not be out in the concourse
WORLD["mannequins"] += [[-43.5, 7.5, 0.0, 1], [-39.5, 11.5, 0.5, 0], [33.5, -2.6, 3.0, 0], [-24.2, 9.0, 0.3, 1]]

# ---- arcade (east end, dark) ----------------------------------------------
room(46, -9, 62, 9, 3.6, "carpet_arcade", ceil="ceiling_dark")
A = "wall_arcade"
wall_y(46, -14, 14, mats=("wall", A), gaps=[(-3, 3, 3.2)])
wall_y(62, -9, 9, mats=(A, "wall_ext"))
wall_x(9, 46, 62, mats=(A, "wall_ext"), ext=(False, False))
wall_x(-9, 46, 62, mats=("wall_ext", A), ext=(False, False))
sign(46 - T / 2, 0, 4.2, 5.0, 0.9, "w", (0.8, 0.3, 1.0))
for k, y in enumerate((-6, -2, 2, 6)):
    emit.box(47.5, y - 0.04, 3.5, 60.5, y + 0.04, 3.58, "neon_arc_a" if k % 2 else "neon_arc_b", skip="z+")
cab = 0


def cabinet(x, y, facing):
    global cab
    w, d = 0.38, 0.42
    baked.box(x - (d if facing in "ew" else w), y - (w if facing in "ew" else d), 0,
              x + (d if facing in "ew" else w), y + (w if facing in "ew" else d), 1.85, "dark", skip="z-", solid=True)
    s = "screen_%d" % (cab % 5); cab += 1
    e = d + 0.01
    if facing == "s":
        emit.poly([(x - 0.28, y - e, 1.0), (x + 0.28, y - e, 1.0), (x + 0.28, y - e, 1.45), (x - 0.28, y - e, 1.45)], s)
        emit.poly([(x - 0.33, y - e, 1.6), (x + 0.33, y - e, 1.6), (x + 0.33, y - e, 1.78), (x - 0.33, y - e, 1.78)], "neon_yellow")
    elif facing == "n":
        emit.poly([(x + 0.28, y + e, 1.0), (x - 0.28, y + e, 1.0), (x - 0.28, y + e, 1.45), (x + 0.28, y + e, 1.45)], s)
        emit.poly([(x + 0.33, y + e, 1.6), (x - 0.33, y + e, 1.6), (x - 0.33, y + e, 1.78), (x + 0.33, y + e, 1.78)], "neon_pink")
    elif facing == "w":
        emit.poly([(x - e, y + 0.28, 1.0), (x - e, y - 0.28, 1.0), (x - e, y - 0.28, 1.45), (x - e, y + 0.28, 1.45)], s)
        emit.poly([(x - e, y + 0.33, 1.6), (x - e, y - 0.33, 1.6), (x - e, y - 0.33, 1.78), (x - e, y + 0.33, 1.78)], "neon_teal")


for x in np.arange(48.5, 61, 1.5):
    cabinet(float(x), 9 - T / 2 - 0.42, "s")
    cabinet(float(x), -9 + T / 2 + 0.42, "n")
for y in np.arange(-6.5, 7, 1.3):
    if abs(y) > 0.5:
        cabinet(62 - T / 2 - 0.42, float(y), "w")
for x in np.arange(51, 58, 1.5):
    cabinet(float(x), 0.45, "s"); cabinet(float(x), -0.45, "n")
WORLD["zones"]["arcade"] = [46, -9, 62, 9]
WORLD["cards"].append([60.0, -3.4, 1.3])

# ---- movie theatre (north-east) --------------------------------------------
room(19.75, 5, 37.25, 23, H_CON, "carpet_red", ceil="ceiling_dark")
D = "wall_dark"
wall_y(19.75, 5, 23, mats=(acc_at(SLOTS_E[0], +1), D), ext=(False, True))
wall_y(37.25, 5, 23, mats=(D, acc_at(SLOTS_E[3], +1)), ext=(False, True))
wall_x(23, 19.75, 37.25, mats=(D, "wall_ext"), ext=(False, False))
baked.box(19.75 + T / 2, 5 + T / 2, 0, 37.25 - T / 2, 5 + T / 2 + 0.02, TOP - 0.3, D, skip="z-z+y-x-x+")   # dark inner face of the front wall
# marquee
for k in range(13):
    emit.box(25.75 + k * 0.45, 5 - T / 2 - 0.06, 3.55, 25.95 + k * 0.45, 5 - T / 2, 3.75, "light_warm", skip="y+")
sign(28.5, 5 - T / 2, 4.45, 5.6, 0.9, "s", (1.0, 0.85, 0.4))
SCREEN = {"x0": 22.0, "x1": 35.0, "z0": 1.2, "z1": 5.0, "y": 23 - T / 2 - 0.05}
for r, y in enumerate(np.arange(9.0, 19.5, 1.5)):
    for (sx0, sx1) in ((21.0, 27.6), (29.4, 36.0)):
        baked.box(sx0, y, 0, sx1, y + 0.55, 0.45, "seat_red", skip="z-", solid=True)
        baked.box(sx0, y - 0.12, 0.3, sx1, y, 1.0, "seat_red")
for y in (8, 12, 16, 20):
    for x in (19.75 + T / 2 + 0.02, 37.25 - T / 2 - 0.1):
        emit.box(x, y - 0.15, 0.3, x + 0.08, y + 0.15, 0.38, "light_warm")
WORLD["zones"]["theatre"] = [19.75, 5, 37.25, 23]

# ---- staff hallway and the door with daylight around its edges -------------
room(40, -24, 42, -5, 2.8, "floor_vinyl")
S = "wall_staff"
wall_y(39.85, -24, -5, mats=("wall_ext", S), ext=(True, False))
wall_y(42.15, -24, -5, mats=(S, "wall_ext"), ext=(True, False))
DOOR = {"x0": 40.4, "x1": 41.6, "y": -24.0, "h": 2.2}
baked.box(39.85, -24 - T / 2, 0, DOOR["x0"], -24 + T / 2, TOP, S, skip="z-z+", mats={"y-": "wall_ext"}, solid=True)
baked.box(DOOR["x1"], -24 - T / 2, 0, 42.15, -24 + T / 2, TOP, S, skip="z-z+", mats={"y-": "wall_ext"}, solid=True)
baked.box(DOOR["x0"], -24 - T / 2, DOOR["h"], DOOR["x1"], -24 + T / 2, TOP, S, skip="z+x-x+", mats={"y-": "wall_ext"})
# back walls of the south-east shops, either side of the hallway
wall_x(-14, 37.25, 39.85, mats=("wall_ext", "wall_ext"), ext=(False, False))
wall_x(-14, 42.15, 46, mats=("wall_ext", "wall_ext"), ext=(False, True))
for y in (-8.5, -13.5, -18.5):
    emit.rect_down(40.4, y - 0.3, 41.6, y + 0.3, 2.78, "light_cool")
for (x, y) in ((40.0 + 0.03, -11.0), (42.0 - 0.08, -16.5), (40.0 + 0.03, -20.0)):
    baked.box(x, y - 0.45, 0, x + 0.05, y + 0.45, 2.05, "door_staff", skip="z-")
# daylight leaking round the door
g = 0.035
yd = -24 + T / 2 + 0.01
emit.box(DOOR["x0"], yd - 0.02, 0, DOOR["x0"] + g, yd, DOOR["h"], "daylight", skip="y-")
emit.box(DOOR["x1"] - g, yd - 0.02, 0, DOOR["x1"], yd, DOOR["h"], "daylight", skip="y-")
emit.box(DOOR["x0"], yd - 0.02, DOOR["h"] - g, DOOR["x1"], yd, DOOR["h"], "daylight", skip="y-")
emit.box(DOOR["x0"], yd - 0.02, 0, DOOR["x1"], yd, g * 0.7, "daylight", skip="y-")
sign(41.0, -24 + T / 2, 2.5, 0.7, 0.26, "n", (0.3, 1.0, 0.45))
WORLD["zones"]["staff"] = [40, -24, 42, -5]
WORLD["door"] = {"hinge": [DOOR["x0"], -24 + T / 2 - 0.04, 0], "w": DOOR["x1"] - DOOR["x0"], "h": DOOR["h"]}

# ---- outside: beach, ocean, the wave that never arrives --------------------
outdoor.poly([(-600, -57, -0.03), (600, -57, -0.03), (600, -11, -0.03), (-600, -11, -0.03)], "sand")
outdoor.poly([(-2500, -2500, -0.01), (2500, -2500, -0.01), (2500, -57, -0.01), (-2500, -57, -0.01)], "ocean")
outdoor.poly([(-600, -57.7, 0.02), (600, -57.7, 0.02), (600, -56.5, 0.02), (-600, -56.5, 0.02)], "foam")
prof = [(0, 0), (-25, 0.04), (-50, 0.18), (-68, 0.43), (-74, 0.67), (-68, 0.86), (-54, 0.96), (-38, 1.0), (-26, 0.95), (-22, 0.86)]   # (reach, height fraction)
NSEG = 36
WAVE_Y, WAVE_H = -540.0, 175.0


def crest(x):       # the crest is not level: it has been about to break for forty years
    return WAVE_H * (0.74 + 0.26 * math.exp(-((x - 60) / 520) ** 2) + 0.05 * math.sin(x / 130.0) + 0.03 * math.sin(x / 47.0 + 1.0))


for i in range(NSEG):
    xa, xb = -1800 + 3600 * i / NSEG, -1800 + 3600 * (i + 1) / NSEG
    ba, bb = (xa / 1800) ** 2 * 200, (xb / 1800) ** 2 * 200        # the wall bows away at the ends
    ha, hb = crest(xa), crest(xb)
    for k in range(len(prof) - 1):
        (y0, z0), (y1, z1) = prof[k], prof[k + 1]
        v0, v1 = k / (len(prof) - 1), (k + 1) / (len(prof) - 1)
        outdoor.poly([(xa, WAVE_Y + y0 * ha / 105 - ba, z0 * ha), (xb, WAVE_Y + y0 * hb / 105 - bb, z0 * hb),
                      (xb, WAVE_Y + y1 * hb / 105 - bb, z1 * hb), (xa, WAVE_Y + y1 * ha / 105 - ba, z1 * ha)], "wave",
                     uvs=[(i * 1.0, v0), (i + 1.0, v0), (i + 1.0, v1), (i * 1.0, v1)], smooth=True)
# hotel on the shore
outdoor.box(150, -52, 0, 175, -30, 46, "hotel", skip="z-")
outdoor.box(149.9, -52.1, 41, 175.1, -29.9, 44, "hotel_lit", skip="z-z+")
WORLD["beach"] = [-30, -52, 62, -14]
WORLD["trolley"] = {"y": -38.0, "from": 110.0, "stop": 41.0}
# invisible walls round the beach
collide(-30.5, -60, -30, -10); collide(62, -60, 62.5, -5); collide(-40, -52.5, 70, -52)
collide(46, -14.2, 62, -9)       # dead space behind the arcade's south wall

# ---- spawn -----------------------------------------------------------------
WORLD["spawn"] = [-41.6, 1.4, 0.0]      # outside the clothing store; heading 0 = east, down the concourse
WORLD["shoppers"] = [
    [[-40, -3.2], [-14, -3.2], [-14, -2.2], [-40, -2.2]],
    [[14, 3.0], [44, 3.0], [44, 3.8], [14, 3.8]],
    [[-5, 18], [5, 18], [5, 33], [-5, 33]],
]

# --------------------------------------------------------------------------
# things that move: mannequins, the family, the trolley, the door
# --------------------------------------------------------------------------


def figure(name, pose):
    """A jointed shop mannequin, front towards -Y, feet at the origin."""
    g = Geo(name)
    m = "mannequin"
    if pose == "seated":
        hip = 0.50
        knee = [(-0.10, -0.43, hip + 0.02), (0.10, -0.43, hip + 0.02)]
        foot = [(-0.10, -0.45, 0.07), (0.10, -0.45, 0.07)]
        hand = [(-0.20, -0.42, 0.80), (0.20, -0.42, 0.80)]
        elbow = [(-0.27, -0.14, hip + 0.42), (0.27, -0.14, hip + 0.42)]
    else:
        hip = 0.93
        knee = [(-0.10, -0.01, 0.50), (0.10, -0.01, 0.50)]
        foot = [(-0.11, 0.0, 0.07), (0.11, 0.0, 0.07)]
        if pose == "a":
            elbow = [(-0.29, 0.02, hip + 0.25), (0.29, 0.02, hip + 0.25)]
            hand = [(-0.31, -0.06, hip - 0.02), (0.31, -0.06, hip - 0.02)]
        else:      # one arm half raised, as if about to wave
            elbow = [(-0.29, 0.02, hip + 0.25), (0.36, -0.06, hip + 0.33)]
            hand = [(-0.31, -0.06, hip - 0.02), (0.38, -0.22, hip + 0.56)]
    sh = hip + 0.52
    g.ball((0, 0, hip + 0.02), 0.16, m, scale=(1.05, 0.72, 0.8))                 # pelvis
    g.limb((0, 0, hip + 0.02), (0, 0, hip + 0.30), 0.13, 0.115, m, segs=14)      # waist
    g.ball((0, 0, hip + 0.40), 0.19, m, scale=(1.0, 0.66, 0.95))                 # chest
    g.limb((0, 0, sh + 0.04), (0, 0, sh + 0.16), 0.048, 0.042, m)                # neck
    g.ball((0, -0.01, sh + 0.27), 0.115, m, scale=(0.86, 0.98, 1.12))            # head
    for s in (0, 1):
        sx = -0.21 if s == 0 else 0.21
        g.ball((sx, 0, sh), 0.062, m, subdiv=1)
        g.limb((sx, 0, sh), elbow[s], 0.05, 0.042, m)
        g.ball(elbow[s], 0.046, m, subdiv=1)
        g.limb(elbow[s], hand[s], 0.04, 0.03, m)
        g.ball(hand[s], 0.045, m, subdiv=1, scale=(0.7, 1.0, 1.2))
        hx = -0.10 if s == 0 else 0.10
        g.ball((hx, 0, hip - 0.02), 0.085, m, subdiv=1)
        g.limb((hx, 0, hip - 0.02), knee[s], 0.08, 0.058, m)
        g.ball(knee[s], 0.06, m, subdiv=1)
        g.limb(knee[s], (foot[s][0], foot[s][1], 0.09), 0.055, 0.04, m)
        g.ball((foot[s][0], foot[s][1] - 0.06, 0.045), 0.06, m, subdiv=1, scale=(0.75, 1.9, 0.7))
    ob = g.build()
    ob.hide_render = True
    return ob


figure("mannequin_a", "a")
figure("mannequin_b", "b")
figure("seated", "seated")

# trolley: nose towards -X (it drives in from the east), doors on the +Y side
tr = Geo("trolley")
tr.box(-3.2, -1.15, 0.45, 3.2, 1.15, 1.35, "trolley_red")
tr.box(-3.2, -1.15, 1.35, 3.2, 1.15, 2.75, "trolley_cream")
tr.box(-3.45, -1.3, 2.75, 3.45, 1.3, 2.9, "trolley_red")
tr.box(-2.6, -0.8, 2.9, 2.6, 0.8, 3.08, "trolley_cream")
for k in range(5):
    x = -2.75 + k * 1.2
    for sy in (-1.16, 1.16):
        if sy > 0 and k == 2:
            continue
        tr.box(x, sy - 0.01, 1.5, x + 0.95, sy + 0.01, 2.45, "trolley_window")
tr.box(-0.35, 1.15, 0.5, 0.6, 1.17, 2.55, "dark")                       # open doorway
tr.box(-3.22, -0.8, 1.5, -3.2, 0.8, 2.45, "trolley_window")             # windscreen
tr.box(3.2, -0.8, 1.5, 3.22, 0.8, 2.45, "trolley_window")
tr.box(-3.3, -0.25, 0.75, -3.2, 0.25, 0.95, "trolley_window")           # headlamp
for x in (-2.1, 2.1):
    for y in (-1.0, 0.82):
        tr.cyl(x, 0.42, y, y + 0.18, 0.42, "dark", segs=14, cap_bottom=True, axis="y")
tr.limb((1.2, 0, 3.08), (2.9, 0, 4.2), 0.03, 0.02, "dark", segs=6)       # trolley pole
tr_ob = tr.build(); tr_ob.hide_render = True

dr = Geo("door")
w, h = WORLD["door"]["w"], WORLD["door"]["h"]
dr.box(0.02, -0.03, 0.02, w - 0.02, 0.03, h - 0.02, "door_exit")
dr.box(0.15, 0.03, 1.0, w - 0.15, 0.09, 1.06, "metal")                   # push bar
door_ob = dr.build()
door_ob.location = WORLD["door"]["hinge"]

# cinema screen (the game projects the player's own view onto it)
sc = Geo("screen")
sc.poly([(SCREEN["x0"], SCREEN["y"], SCREEN["z0"]), (SCREEN["x1"], SCREEN["y"], SCREEN["z0"]),
         (SCREEN["x1"], SCREEN["y"], SCREEN["z1"]), (SCREEN["x0"], SCREEN["y"], SCREEN["z1"])], "movie",
        uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
screen_ob = sc.build()

# --------------------------------------------------------------------------
# build objects
# --------------------------------------------------------------------------
baked_ob = baked.build()
props_ob = props.build()
emit_ob = emit.build()
outdoor_ob = outdoor.build()
gates_ob = gates.build()
glass_ob = glass.build()
block_ob = blockers.build()
ghost_ob = ghost.build()
glass_ob.hide_render = True
gates_ob.hide_render = True
print("baked faces:", len(baked_ob.data.polygons), " props faces:", len(props_ob.data.polygons), " emit faces:", len(emit_ob.data.polygons), " colliders:", len(COLLIDERS))

# lightmap UVs
t0 = time.time()
lm = baked_ob.data.uv_layers.new(name="lm")
baked_ob.data.uv_layers.active = lm
bpy.context.view_layer.objects.active = baked_ob
baked_ob.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0016, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
print("lightmap unwrap: %.1fs" % (time.time() - t0))

# world + sun
world = bpy.data.worlds.new("sky")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.72, 0.84, 1.0, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun_d = bpy.data.lights.new("sun", "SUN")
sun_d.energy = 4.5
sun_d.color = (1.0, 0.90, 0.74)
sun_d.angle = math.radians(2.0)
sun = bpy.data.objects.new("sun", sun_d)
scene.collection.objects.link(sun)
SUN_ELEV, SUN_AZ = math.radians(47), math.radians(205)      # from the south-south-west
to_sun = Vector((math.sin(SUN_AZ) * math.cos(SUN_ELEV), math.cos(SUN_AZ) * math.cos(SUN_ELEV), math.sin(SUN_ELEV)))
sun.rotation_euler = to_sun.to_track_quat("Z", "Y").to_euler()
WORLD["sun"] = [to_sun.x, to_sun.z, -to_sun.y]

# --------------------------------------------------------------------------
# bake
# --------------------------------------------------------------------------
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
    """Run the lightmap through OpenImageDenoise (compositor Denoise node)."""
    res = rgb.shape[0]
    src = bpy.data.images.new("lm_noisy", res, res, float_buffer=True, alpha=False)
    src.pixels.foreach_set(np.dstack([rgb, np.ones((res, res), np.float32)]).ravel())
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
    ds.render.resolution_x = ds.render.resolution_y = res
    ds.render.resolution_percentage = 100
    ds.render.image_settings.file_format = "OPEN_EXR"
    ds.render.image_settings.color_depth = "32"
    ds.render.filepath = os.path.join(CACHE, "lightmap_denoised.exr")
    bpy.ops.render.render(write_still=True, scene=ds.name)
    out = bpy.data.images.load(ds.render.filepath)
    px = np.empty(res * res * 4, np.float32)
    out.pixels.foreach_get(px)
    for datablock, coll in ((out, bpy.data.images), (src, bpy.data.images), (cam, bpy.data.objects), (ds, bpy.data.scenes), (tree, bpy.data.node_groups)):
        coll.remove(datablock)
    return np.maximum(px.reshape(res, res, 4)[..., :3], 0)


if BAKE:
    img = bpy.data.images.new("lightmap", RES, RES, float_buffer=True, alpha=False)
    for m in baked_ob.data.materials:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.name = "BAKE"
        n.image = img
        m.node_tree.nodes.active = n
    bpy.ops.object.select_all(action="DESELECT")
    baked_ob.select_set(True)
    bpy.context.view_layer.objects.active = baked_ob
    scene.render.bake.margin = max(4, RES // 512)
    t0 = time.time()
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, margin=scene.render.bake.margin)
    print("bake %dpx @ %d samples: %.1fs" % (RES, SAMPLES, time.time() - t0))
    px = np.empty(RES * RES * 4, np.float32)
    img.pixels.foreach_get(px)
    rgb = np.minimum(px.reshape(RES, RES, 4)[..., :3], 16.0)      # clamp fireflies
    print("lightmap mean %.3f  p99 %.3f" % (rgb.mean(), np.percentile(rgb, 99)))
    rgb = denoise(rgb)
    # Faces buried inside walls bake pure black, and show as dark hairlines
    # through sub-pixel cracks between wall pieces. Give them a neutral value.
    me = baked_ob.data
    lmuv = me.uv_layers["lm"].data
    buried = 0
    for p in me.polygons:
        us = [lmuv[i].uv.x for i in p.loop_indices]; vs = [lmuv[i].uv.y for i in p.loop_indices]
        u0, u1 = int(min(us) * RES), int(math.ceil(max(us) * RES)); v0, v1 = int(min(vs) * RES), int(math.ceil(max(vs) * RES))
        if u1 > u0 and v1 > v0 and rgb[v0:v1, u0:u1].max() < 0.02:
            m_ = max(4, RES // 512)
            rgb[max(0, v0 - m_):v1 + m_, max(0, u0 - m_):u1 + m_] = np.maximum(rgb[max(0, v0 - m_):v1 + m_, max(0, u0 - m_):u1 + m_], 0.45)
            buried += 1
    print("buried faces filled:", buried)
    enc = np.clip(rgb / LM_RANGE, 0, 1)
    enc = np.where(enc <= 0.0031308, enc * 12.92, 1.055 * np.power(enc, 1 / 2.4) - 0.055)     # sRGB encode
    for res, fname in ((RES, "lightmap.webp"), (RES // 2, "lightmap_2k.webp")):
        e = enc if res == RES else enc.reshape(res, 2, res, 2, 3).mean(axis=(1, 3))
        out = bpy.data.images.new("lm_out_%d" % res, res, res, alpha=False)
        out.pixels.foreach_set(np.dstack([e, np.ones((res, res), np.float32)]).ravel())
        out.filepath_raw = os.path.join(OUT, fname)
        out.file_format = "WEBP"
        scene.render.image_settings.quality = 92
        out.save(quality=92)
        print("wrote", fname, os.path.getsize(out.filepath_raw) // 1024, "KiB")
    for m in baked_ob.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes["BAKE"])

    # small props: bake the same lighting straight into vertex colours
    col = props_ob.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    props_ob.data.color_attributes.active_color = col
    props_ob.data.color_attributes.render_color_index = 0
    bpy.ops.object.select_all(action="DESELECT")
    props_ob.select_set(True)
    bpy.context.view_layer.objects.active = props_ob
    scene.cycles.samples = 768
    t0 = time.time()
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
    vc = np.empty(len(col.data) * 4, np.float32)
    col.data.foreach_get("color", vc)
    vc = vc.reshape(-1, 4)
    print("props vertex bake: %.1fs  mean %.3f" % (time.time() - t0, vc[:, :3].mean()))
    vc[:, :3] = np.clip(vc[:, :3] / LM_RANGE, 0, 1)
    vc[:, 3] = 1
    col.data.foreach_set("color", vc.ravel())

# --------------------------------------------------------------------------
# export
# --------------------------------------------------------------------------
baked_ob.data.uv_layers.active = baked_ob.data.uv_layers["uv0"]
baked_ob.data.uv_layers["uv0"].active_render = True
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", "mall.blend"), compress=True)

for ob in (block_ob, ghost_ob, sun):
    ob.select_set(False)
bpy.ops.object.select_all(action="DESELECT")
for ob in scene.objects:
    if ob not in (block_ob, ghost_ob, sun):
        ob.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "mall.glb"), export_format="GLB", use_selection=True,
    export_apply=True, export_texcoords=True, export_normals=True, export_yup=True,
    export_image_format="WEBP", export_image_quality=88, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False,
    export_cameras=False, export_lights=False,
)
print("wrote mall.glb", os.path.getsize(os.path.join(OUT, "mall.glb")) // 1024, "KiB")


def P(x, y, z=0.0):
    return [round(x, 3), round(z, 3), round(-y, 3)]


def R(r):        # [x0,y0,x1,y1] -> three.js [x0,z0,x1,z1]
    return [round(r[0], 3), round(-r[3], 3), round(r[2], 3), round(-r[1], 3)]


face_yaw = {"s": 0.0, "n": math.pi, "e": math.pi / 2, "w": -math.pi / 2}      # three.js rotation.y for a +Z-facing plane
out = {
    "lmRange": LM_RANGE,
    "sun": [round(v, 4) for v in WORLD["sun"]],
    "spawn": P(WORLD["spawn"][0], WORLD["spawn"][1]) + [WORLD["spawn"][2] - math.pi / 2],
    "colliders": [R(c) for c in COLLIDERS],
    "zones": {k: R(v) for k, v in WORLD["zones"].items()},
    "beach": R(WORLD["beach"]),
    "cards": [P(*c) for c in WORLD["cards"]],
    "mannequins": [P(m[0], m[1]) + [m[2], m[3]] for m in WORLD["mannequins"]],
    "family": [P(f[0], f[1]) + [f[2] + math.pi / 2] for f in WORLD["family"]],
    "familyTable": P(FAMILY_TABLE[0], FAMILY_TABLE[1]),
    "shoppers": [[[p[0], -p[1]] for p in path] for path in WORLD["shoppers"]],
    "signs": [{"p": P(*s["p"]), "w": s["w"], "h": s["h"], "yaw": face_yaw[s["f"]], "c": s["c"]} for s in WORLD["signs"]],
    "door": {"hinge": P(*WORLD["door"]["hinge"]), "w": WORLD["door"]["w"], "h": WORLD["door"]["h"]},
    "trolley": {"z": -WORLD["trolley"]["y"], "from": WORLD["trolley"]["from"], "stop": WORLD["trolley"]["stop"]},
    "screen": {"c": P((SCREEN["x0"] + SCREEN["x1"]) / 2, SCREEN["y"], (SCREEN["z0"] + SCREEN["z1"]) / 2)},
}
with open(os.path.join(OUT, "world.json"), "w") as f:
    json.dump(out, f, separators=(",", ":"))
print("wrote world.json")
