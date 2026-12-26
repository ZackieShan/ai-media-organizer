#!/usr/bin/env python3
"""
people.py - the people of the Mall World: ordinary shoppers with no faces.

Builds six rigged, clothed, animated humans from the MakeHuman base mesh
(CC0, https://github.com/makehumancommunity/makehuman) and exports them as
GLB for three.js:

    python3 blender/people.py --mh /path/to/makehuman [--only man_a,girl]
                              [--preview DIR] [--out assets/people]

What it does, per character:
  * morphs the base mesh with MakeHuman's macro targets (gender/age/weight)
  * cuts the face out and replaces it with a faired (thin-plate) skin patch
  * derives clothes from the "tights"/"skirt" helper meshes (loosened,
    draped, hemmed), shoes from the feet, hair from a shell around the skull
  * deletes all skin hidden by clothes
  * folds MakeHuman's 163-bone rig into 21 bones
  * bakes ambient occlusion into vertex colours
  * writes procedural animation clips (idle, walk, browse, sit, eat,
    stand_up, applaud, drive) straight into the GLB

Needs only `bpy` (pip) and numpy.
"""
import argparse
import collections
import json
import math
import os
import struct
import sys
import time

import numpy as np

import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__))

# ----------------------------------------------------------------------------
# bones
# ----------------------------------------------------------------------------
BONES = ["root", "hips", "spine1", "spine2", "spine3", "neck", "head",
         "clavicle_L", "upperarm_L", "forearm_L", "hand_L",
         "clavicle_R", "upperarm_R", "forearm_R", "hand_R",
         "thigh_L", "shin_L", "foot_L",
         "thigh_R", "shin_R", "foot_R"]
BI = {b: i for i, b in enumerate(BONES)}
PARENT = {"root": None, "hips": "root", "spine1": "hips", "spine2": "spine1", "spine3": "spine2",
          "neck": "spine3", "head": "neck",
          "clavicle_L": "spine3", "upperarm_L": "clavicle_L", "forearm_L": "upperarm_L", "hand_L": "forearm_L",
          "clavicle_R": "spine3", "upperarm_R": "clavicle_R", "forearm_R": "upperarm_R", "hand_R": "forearm_R",
          "thigh_L": "hips", "shin_L": "thigh_L", "foot_L": "shin_L",
          "thigh_R": "hips", "shin_R": "thigh_R", "foot_R": "shin_R"}


def fold_bone(name):
    """MakeHuman default-rig bone -> one of ours."""
    side = "_L" if name.endswith(".L") else "_R" if name.endswith(".R") else ""
    n = name[:-2] if side else name
    if n in ("root", "pelvis", "spine05"):
        return "hips"
    if n in ("spine04", "spine03"):
        return "spine1"
    if n in ("spine02", "breast"):
        return "spine2"
    if n == "spine01":
        return "spine3"
    if n.startswith("neck"):
        return "neck"
    if n in ("clavicle", "shoulder01"):
        return "clavicle" + side
    if n.startswith("upperarm"):
        return "upperarm" + side
    if n.startswith("lowerarm"):
        return "forearm" + side
    if n.startswith(("wrist", "finger", "metacarpal")):
        return "hand" + side
    if n.startswith("upperleg"):
        return "thigh" + side
    if n.startswith("lowerleg"):
        return "shin" + side
    if n.startswith(("foot", "toe")):
        return "foot" + side
    return "head"          # head, jaw and every face bone


# joints (MakeHuman joint names) that define our bones: head, tail
BONE_JOINTS = {
    "hips": ("spine05____head", "spine04____head"),
    "spine1": ("spine04____head", "spine02____head"),
    "spine2": ("spine02____head", "spine01____head"),
    "spine3": ("spine01____head", "neck01____head"),
    "neck": ("neck01____head", "head____head"),
    "head": ("head____head", "head____tail"),
}
for _s, _S in (("L", "_L"), ("R", "_R")):
    BONE_JOINTS["clavicle" + _S] = (f"clavicle.{_s}____head", f"upperarm01.{_s}____head")
    BONE_JOINTS["upperarm" + _S] = (f"upperarm01.{_s}____head", f"lowerarm01.{_s}____head")
    BONE_JOINTS["forearm" + _S] = (f"lowerarm01.{_s}____head", f"wrist.{_s}____head")
    BONE_JOINTS["hand" + _S] = (f"wrist.{_s}____head", f"finger3-1.{_s}____head")
    BONE_JOINTS["thigh" + _S] = (f"upperleg01.{_s}____head", f"lowerleg01.{_s}____head")
    BONE_JOINTS["shin" + _S] = (f"lowerleg01.{_s}____head", f"foot.{_s}____head")
    BONE_JOINTS["foot" + _S] = (f"foot.{_s}____head", f"toe2-1.{_s}____head")

NBODY = 13380            # body vertices come first in base.obj


# ----------------------------------------------------------------------------
# MakeHuman data
# ----------------------------------------------------------------------------
class MH:
    def __init__(self, root):
        self.data = os.path.join(root, "makehuman", "data")
        if not os.path.isdir(self.data):
            self.data = os.path.join(root, "data")
        V = []
        groups = collections.OrderedDict()
        cur = None
        for line in open(os.path.join(self.data, "3dobjs", "base.obj")):
            if line.startswith("v "):
                V.append([float(x) for x in line.split()[1:4]])
            elif line.startswith("g "):
                cur = line.split()[1]
                groups.setdefault(cur, [])
            elif line.startswith("f "):
                groups[cur].append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
        self.V = np.array(V)
        self.groups = groups
        sk = json.load(open(os.path.join(self.data, "rigs", "default.mhskel")))
        self.joints = sk["joints"]
        w = json.load(open(os.path.join(self.data, "rigs", "default_weights.mhw")))["weights"]
        W = np.zeros((len(V), len(BONES)), np.float64)
        for b, lst in w.items():
            k = BI[fold_bone(b)]
            for i, x in lst:
                W[i, k] += x
        s = W.sum(1, keepdims=True)
        s[s == 0] = 1
        self.W = W / s
        self._t = {}

    def target(self, name):
        if name not in self._t:
            idx, d = [], []
            p = os.path.join(self.data, "targets", "macrodetails", name + ".target")
            for line in open(p):
                if line.startswith("#") or not line.strip():
                    continue
                q = line.split()
                idx.append(int(q[0]))
                d.append((float(q[1]), float(q[2]), float(q[3])))
            self._t[name] = (np.array(idx, int), np.array(d).reshape(-1, 3))
        return self._t[name]

    def macro(self, gender, ages, weight=0.0, muscle=0.0, height=0.0, race=None):
        """Macro morph the way MakeHuman combines its targets (base units: dm, Y up, +Z front)."""
        V = self.V.copy()

        def add(name, w):
            if abs(w) < 1e-6:
                return
            idx, d = self.target(name)
            if len(idx):
                V[idx] += d * w

        race = race or {"caucasian": 1.0}
        three = lambda v, lo, hi: {lo: max(0.0, -v), "average": 1 - abs(v), hi: max(0.0, v)}
        mus = three(muscle, "min", "max")
        wgt = three(weight, "min", "max")
        for a, aw in ages.items():
            for r, rw in race.items():
                add(f"{r}-{gender}-{a}", rw * aw)
            for mk, mv in mus.items():
                for wk, wv in wgt.items():
                    add(f"universal-{gender}-{a}-{mk}muscle-{wk}weight", aw * mv * wv)
                    if height:
                        add(f"height/{gender}-{a}-{mk}muscle-{wk}weight-{'max' if height > 0 else 'min'}height",
                            aw * mv * wv * abs(height))
        return V

    def joint(self, V, name):
        return V[self.joints[name]].mean(0)


# ----------------------------------------------------------------------------
# small mesh toolkit (numpy; faces are lists of 3 or 4 indices)
# ----------------------------------------------------------------------------
class Piece:
    """A chunk of mesh: positions (n,3), skin weights (n,NB), faces, material name."""

    def __init__(self, P, W, faces, mat):
        self.sharp = set()               # rim edges that should shade as a crease
        self.P = np.array(P, float)
        self.W = np.array(W, float)
        self.faces = [list(f) for f in faces]
        self.mat = mat

    @staticmethod
    def sub(P, W, faces, mat):
        used = sorted({i for f in faces for i in f})
        re = {v: i for i, v in enumerate(used)}
        pc = Piece(P[used], W[used], [[re[i] for i in f] for f in faces], mat)
        pc.src = np.array(used)
        return pc

    def tris(self):
        t = []
        for f in self.faces:
            for k in range(1, len(f) - 1):
                t.append((f[0], f[k], f[k + 1]))
        return np.array(t, int).reshape(-1, 3)

    def normals(self):
        return vertex_normals(self.P, self.tris())

    def add_verts(self, P, W):
        n = len(self.P)
        self.P = np.vstack([self.P, P])
        self.W = np.vstack([self.W, W])
        return np.arange(n, n + len(P))

    def bvh(self):
        return BVHTree.FromPolygons([tuple(p) for p in self.P], [tuple(f) for f in self.faces])

    def compact(self):
        used = sorted({i for f in self.faces for i in f})
        re = {v: i for i, v in enumerate(used)}
        self.P = self.P[used]
        self.W = self.W[used]
        self.faces = [[re[i] for i in f] for f in self.faces]
        return np.array(used)


def vertex_normals(P, T):
    n = np.zeros_like(P)
    fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    for k in range(3):
        np.add.at(n, T[:, k], fn)
    l = np.linalg.norm(n, axis=1, keepdims=True)
    l[l == 0] = 1
    return n / l


def edges_of(faces):
    e = set()
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            e.add((a, b) if a < b else (b, a))
    return np.array(sorted(e), int).reshape(-1, 2)


def boundary_loops(faces):
    """Ordered boundary loops (each a list of vertex ids, in face winding order)."""
    cnt = collections.Counter()
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            cnt[(a, b)] += 1
    nxt = {}
    for (a, b), n in cnt.items():
        if (b, a) not in cnt:
            nxt[a] = b
    loops = []
    seen = set()
    for s in list(nxt):
        if s in seen:
            continue
        loop = [s]
        seen.add(s)
        v = nxt[s]
        while v != s and v not in seen and v in nxt:
            loop.append(v)
            seen.add(v)
            v = nxt[v]
        loops.append(loop)
    return loops


def smooth(P, faces, iters=1, lam=0.5, mask=None, pin=None):
    """Umbrella smoothing. Boundary vertices only slide along their boundary."""
    E = edges_of(faces)
    n = len(P)
    bl = boundary_loops(faces)
    bset = np.zeros(n, bool)
    bnb = {}
    for loop in bl:
        for i, v in enumerate(loop):
            bset[v] = True
            bnb[v] = (loop[i - 1], loop[(i + 1) % len(loop)])
    deg = np.zeros(n)
    np.add.at(deg, E[:, 0], 1)
    np.add.at(deg, E[:, 1], 1)
    deg[deg == 0] = 1
    w = np.full(n, lam) if mask is None else lam * np.asarray(mask, float)
    if pin is not None:
        w = w.copy()
        w[pin] = 0
    P = P.copy()
    bi = np.array(sorted(bnb), int)
    ba = np.array([bnb[v][0] for v in bi], int)
    bb = np.array([bnb[v][1] for v in bi], int)
    for _ in range(iters):
        s = np.zeros_like(P)
        np.add.at(s, E[:, 0], P[E[:, 1]])
        np.add.at(s, E[:, 1], P[E[:, 0]])
        avg = s / deg[:, None]
        if len(bi):
            avg[bi] = 0.5 * (P[ba] + P[bb])
        P += (avg - P) * w[:, None]
    return P


def rot_axis(axis, ang):
    axis = np.asarray(axis, float)
    axis = axis / np.linalg.norm(axis)
    x, y, z = axis
    c, s = math.cos(ang), math.sin(ang)
    C = 1 - c
    return np.array([[c + x * x * C, x * y * C - z * s, x * z * C + y * s],
                     [y * x * C + z * s, c + y * y * C, y * z * C - x * s],
                     [z * x * C - y * s, z * y * C + x * s, c + z * z * C]])


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def point_in_poly(x, y, poly):
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


# ----------------------------------------------------------------------------
# the face: cut it out, fill the hole, fair the fill
# ----------------------------------------------------------------------------
class FaceCut:
    """Computed once on the unmorphed base mesh, so every character shares the topology."""

    def __init__(self, mh, cx=0.0, cy=7.0, a=0.66, b=0.9, power=2.8, zmin=0.85, zchin=1.22, ychin=6.55,
                 spacing=0.085):
        V = mh.V
        body = mh.groups["body"]
        x, y, z = V[:NBODY, 0], V[:NBODY, 1], V[:NBODY, 2]
        inside = (np.abs((x - cx) / a) ** power + np.abs((y - cy) / b) ** power < 1.0) & (z > zmin)
        # keep the underside of the jaw up to just behind the chin, so a soft chin survives
        inside &= ~((y < ychin) & (z < zchin))
        keep = [f for f in body if not all(inside[i] for i in f)]
        # drop everything that is no longer attached to the body (mouth bag, eye sockets)
        par = list(range(NBODY))

        def find(i):
            while par[i] != i:
                par[i] = par[par[i]]
                i = par[i]
            return i
        for f in keep:
            r = find(f[0])
            for i in f[1:]:
                q = find(i)
                if q != r:
                    par[q] = r
        cnt = collections.Counter(find(f[0]) for f in keep)
        main = cnt.most_common(1)[0][0]
        keep = [f for f in keep if find(f[0]) == main]
        loops = boundary_loops(keep)
        loops.sort(key=len, reverse=True)
        loop = loops[0]
        if len(loops) > 1:
            # tiny secondary holes: close them with fans later (should not happen)
            print("  face cut: extra loops", [len(l) for l in loops[1:]])
        self.extra_loops = loops[1:]
        self.keep_faces = keep
        self.loop = loop
        # triangulate the hole in the front (x,y) projection, with interior points on a hex grid
        # (the rim is laid out on an ellipse by arc length, so the outline can never fold over itself)
        L3 = V[loop]
        seg = np.linalg.norm(np.roll(L3, -1, 0) - L3, axis=1)
        arc = np.concatenate([[0], np.cumsum(seg)[:-1]]) / seg.sum()
        a0 = math.atan2((L3[0, 1] - cy) / b, (L3[0, 0] - cx) / a)
        sgn = 1.0
        q = len(loop) // 4
        a1 = math.atan2((L3[q, 1] - cy) / b, (L3[q, 0] - cx) / a)
        if math.sin(a1 - a0) < 0:
            sgn = -1.0
        ang = a0 + sgn * 2 * math.pi * arc
        L2 = np.stack([cx + a * np.cos(ang), cy + b * np.sin(ang)], 1)
        pts = [tuple(p) for p in L2]
        nl = len(loop)
        ys = np.arange(L2[:, 1].min(), L2[:, 1].max(), spacing * 0.866)
        extra = []
        for r, yy in enumerate(ys):
            for xx in np.arange(L2[:, 0].min() + (spacing / 2 if r % 2 else 0), L2[:, 0].max(), spacing):
                if point_in_poly(xx, yy, L2) and np.min(np.hypot(L2[:, 0] - xx, L2[:, 1] - yy)) > spacing * 0.7:
                    extra.append((xx, yy))
        allp = [Vector(p) for p in pts + extra]
        edges = [(i, (i + 1) % nl) for i in range(nl)]
        vo, eo, fo, ov, oe, of = delaunay_2d_cdt(allp, edges, [list(range(nl))], 1, 1e-6)
        assert len(vo) == len(allp), "CDT changed the vertex set"
        # map CDT verts back to our indices
        back = [o[0] for o in ov]
        tris = []
        for f in fo:
            f = [back[i] for i in f]
            for k in range(1, len(f) - 1):
                tris.append((f[0], f[k], f[k + 1]))
        self.n_new = len(extra)
        self.tris = np.array(tris, int)          # indices: < nl -> loop[i], else new vertex (i - nl)
        self.uv_new = np.array(extra).reshape(-1, 2)
        # orientation: the loop runs in the winding order of the kept faces, the patch must run opposite
        T = self.tris
        P2 = np.array(pts + extra)
        e1 = P2[T[:, 1]] - P2[T[:, 0]]
        e2 = P2[T[:, 2]] - P2[T[:, 0]]
        area = (e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum()
        # front faces look towards +Z, so the projected winding must be counter-clockwise
        if area < 0:
            self.tris = T[:, ::-1].copy()
        # rings of body vertices around the hole: the first is re-faired with the fill,
        # the outer ones are the fixed support that gives the fill its tangents
        adj = collections.defaultdict(set)
        for f in keep:
            for i in range(len(f)):
                adj[f[i]].add(f[(i + 1) % len(f)])
                adj[f[(i + 1) % len(f)]].add(f[i])
        ring = set(loop)
        front = set(loop)
        rings = []
        for _ in range(4):
            nf = set()
            for v in front:
                nf |= adj[v]
            front = nf - ring
            ring |= front
            rings.append(sorted(front))
        self.soft = rings[0]
        self.support = rings[1] + rings[2] + rings[3]
        self.support_faces = [f for f in keep if all(i in ring for i in f)]
        print(f"  face cut: loop {nl}, new verts {self.n_new}, tris {len(self.tris)}")

    def fill(self, V, bulge=0.0):
        """Thin-plate fairing of the fill for a morphed mesh V.
        Returns (positions of the new vertices, {body vertex: new position} for the re-faired rim)."""
        nl = len(self.loop)
        nn = self.n_new
        ids = list(self.loop) + [-1 - i for i in range(nn)] + list(self.soft) + list(self.support)
        loc = {g: i for i, g in enumerate(ids)}
        n = len(ids)
        A = np.zeros((n, n))

        def link(a, b):
            A[a, b] = 1
            A[b, a] = 1
        for t in self.tris:
            g = [self.loop[i] if i < nl else -1 - (i - nl) for i in t]
            for k in range(3):
                link(loc[g[k]], loc[g[(k + 1) % 3]])
        for f in self.support_faces:
            for k in range(len(f)):
                link(loc[f[k]], loc[f[(k + 1) % len(f)]])
        deg = A.sum(1)
        deg[deg == 0] = 1
        L = np.eye(n) - A / deg[:, None]
        L2 = L @ L
        nfree = nl + nn + len(self.soft)
        I = np.arange(0, nfree)
        Bn = np.arange(nfree, n)
        X = np.zeros((n, 3))
        X[Bn] = V[self.support]
        rhs = -L2[np.ix_(I, Bn)] @ X[Bn]
        XI = np.linalg.solve(L2[np.ix_(I, I)], rhs)
        if bulge:
            # a little extra fullness in the middle, falling to zero at the rim
            Lm = L[np.ix_(I, I)]
            d = np.linalg.solve(Lm, np.ones(len(I)))
            d = np.clip(d / d.max(), 0, 1) ** 1.5
            XI[:, 2] += bulge * d
        moved = {}
        for k, g in enumerate(self.loop):
            moved[g] = XI[k]
        for k, g in enumerate(self.soft):
            moved[g] = XI[nl + nn + k]
        return XI[nl:nl + nn], moved


# ----------------------------------------------------------------------------
# Blender glue
# ----------------------------------------------------------------------------
def to_bl(P):
    """MakeHuman (dm, Y up, +Z front) -> Blender (m, Z up, -Y front)."""
    P = np.asarray(P, float)
    return np.stack([P[..., 0], -P[..., 2], P[..., 1]], -1) * 0.1


MATS = {
    "skin": ((0.80, 0.60, 0.49), 0.62),
    "hair": ((0.10, 0.07, 0.05), 0.55),
    "top": ((0.72, 0.74, 0.78), 0.85),
    "bottom": ((0.16, 0.19, 0.27), 0.88),
    "shoes": ((0.08, 0.07, 0.07), 0.6),
}


def material(name, color=None):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        col, rough = MATS[name]
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = 0.0
        # vertex colour (AO) multiplies the base colour, the way three.js applies COLOR_0
        nt = m.node_tree
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[6].default_value = (*col, 1)
        nt.links.new(attr.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], b.inputs["Base Color"])
        m["mix"] = mix.name
    if color is not None:
        m.node_tree.nodes[m["mix"]].inputs[6].default_value = (*color, 1)
    return m


def piece_object(name, pc, ground=0.0):
    """Blender mesh object from a Piece (converted to Blender space), with vertex groups."""
    P = to_bl(pc.P)
    P[:, 2] -= ground
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in P], [], pc.faces)
    me.update()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    if pc.sharp:
        for e in me.edges:
            a, b = e.vertices
            if ((a, b) if a < b else (b, a)) in pc.sharp:
                e.use_edge_sharp = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material(pc.mat))
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    ao = getattr(pc, "ao", None)
    vals = np.ones((len(P), 4), np.float32)
    if ao is not None:
        vals[:, :3] = ao[:, None]
    col.data.foreach_set("color", vals.ravel())
    for b in BONES:
        ob.vertex_groups.new(name=b)
    if pc.sharp:     # hems, cuffs and necklines keep every vertex when the piece is reduced
        ob.vertex_groups.new(name="_rim").add(sorted({int(i) for e in pc.sharp for i in e}), 1.0, "REPLACE")
    W = pc.W
    for k, b in enumerate(BONES):
        idx = np.nonzero(W[:, k] > 1e-4)[0]
        vg = ob.vertex_groups[b]
        for i in idx:
            vg.add([int(i)], float(W[i, k]), "REPLACE")
    return ob


def setup_render(res=(640, 900), samples=32):
    import addon_utils
    sc = bpy.context.scene
    addon_utils.enable("cycles")
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 3
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.80, 0.82, 0.84, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 2.6
    sun.angle = 0.35
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(52), 0, math.radians(-38))
    me = bpy.data.meshes.new("floor")
    me.from_pydata([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new("floor", me)
    sc.collection.objects.link(fl)
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.55, 0.53, 1)
    me.materials.append(fm)
    cam = bpy.data.cameras.new("cam")
    co = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    return co


def shoot(cam, path, pos, target, lens=60, res=None):
    sc = bpy.context.scene
    if res:
        sc.render.resolution_x, sc.render.resolution_y = res
    cam.data.lens = lens
    cam.location = pos
    d = Vector(target) - Vector(pos)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# ----------------------------------------------------------------------------
# characters
# ----------------------------------------------------------------------------
# sleeve / leg cut-offs are in "limb units": 0 = shoulder (hip), 1 = elbow (knee), 2 = wrist (ankle)
CHARS = collections.OrderedDict([
    ("man_a", dict(
        gender="male", ages={"young": 0.85, "old": 0.15}, weight=0.05, muscle=0.0, height=0.0,
        top=dict(kind="shirt", sleeve=1.9, tucked=True, ease=0.10, ease_sleeve=0.16, drape=0.55, collar=0.28,
                 neck_up=0.06),
        bottom=dict(kind="trousers", cut=1.97, ease=0.12, ease_leg=0.22, hem_r=0.92),
        hair=dict(style="side_part", thick=0.17),
        colors=dict(skin=(0.78, 0.59, 0.48), hair=(0.11, 0.08, 0.06), top=(0.80, 0.84, 0.90),
                    bottom=(0.33, 0.30, 0.25), shoes=(0.14, 0.09, 0.06)))),
    ("man_b", dict(
        gender="male", ages={"young": 0.5, "old": 0.5}, weight=0.55, muscle=-0.2, height=-0.1,
        top=dict(kind="polo", sleeve=0.58, tucked=False, ease=0.12, ease_sleeve=0.22, drape=0.8, collar=0.24,
                 neck_up=0.06),
        bottom=dict(kind="trousers", cut=1.97, ease=0.12, ease_leg=0.2, hem_r=0.95),
        hair=dict(style="receding", thick=0.09),
        colors=dict(skin=(0.74, 0.55, 0.45), hair=(0.34, 0.32, 0.30), top=(0.42, 0.16, 0.14),
                    bottom=(0.20, 0.27, 0.40), shoes=(0.75, 0.74, 0.70)))),
    ("woman_a", dict(
        gender="female", ages={"young": 1.0}, weight=0.0, muscle=0.0, height=0.0,
        top=dict(kind="blouse", sleeve=1.88, tucked=True, ease=0.12, ease_sleeve=0.24, drape=0.9, collar=0.0,
                 neck_up=0.0, neck_tilt=30),
        bottom=dict(kind="trousers", cut=1.95, ease=0.11, ease_leg=0.2, hem_r=0.82, high_waist=0.05),
        hair=dict(style="bob", thick=0.26),
        colors=dict(skin=(0.80, 0.62, 0.52), hair=(0.20, 0.11, 0.06), top=(0.86, 0.80, 0.66),
                    bottom=(0.22, 0.22, 0.30), shoes=(0.10, 0.08, 0.08)))),
    ("woman_b", dict(
        gender="female", ages={"young": 0.5, "old": 0.5}, weight=0.3, muscle=-0.2, height=-0.15,
        top=dict(kind="cardigan", sleeve=1.85, tucked=False, ease=0.14, ease_sleeve=0.22, drape=0.9, collar=0.0,
                 neck_up=0.05, neck_tilt=28),
        bottom=dict(kind="skirt", cut=0.93, ease=0.12),
        hair=dict(style="perm", thick=0.30),
        colors=dict(skin=(0.79, 0.62, 0.54), hair=(0.55, 0.52, 0.50), top=(0.45, 0.50, 0.42),
                    bottom=(0.36, 0.25, 0.22), shoes=(0.16, 0.13, 0.11)))),
    ("boy", dict(
        gender="male", ages={"child": 1.0}, weight=0.0, muscle=0.0, height=-0.15,
        top=dict(kind="tee", sleeve=0.6, tucked=False, ease=0.12, ease_sleeve=0.2, drape=0.85, collar=0.0,
                 neck_up=0.12),
        bottom=dict(kind="shorts", cut=0.72, ease=0.12, ease_leg=0.24),
        hair=dict(style="bowl", thick=0.17),
        colors=dict(skin=(0.80, 0.61, 0.50), hair=(0.25, 0.16, 0.09), top=(0.72, 0.20, 0.16),
                    bottom=(0.22, 0.28, 0.42), shoes=(0.80, 0.80, 0.78)))),
    ("girl", dict(
        gender="female", ages={"child": 1.0}, weight=-0.05, muscle=0.0, height=0.15,
        top=dict(kind="tee", sleeve=0.55, tucked=False, ease=0.11, ease_sleeve=0.2, drape=0.85, collar=0.0,
                 neck_up=0.12),
        bottom=dict(kind="trousers", cut=1.93, ease=0.11, ease_leg=0.18, hem_r=0.66),
        hair=dict(style="long_fringe", thick=0.2),
        colors=dict(skin=(0.81, 0.63, 0.53), hair=(0.42, 0.28, 0.13), top=(0.86, 0.72, 0.30),
                    bottom=(0.50, 0.33, 0.46), shoes=(0.82, 0.80, 0.80)))),
])


def limb_param(P, a, b, c):
    """0 at a, 1 at b, 2 at c along the two-segment limb a-b-c."""
    ab, bc = b - a, c - b
    t1 = ((P - a) @ ab) / (ab @ ab)
    t2 = ((P - b) @ bc) / (bc @ bc)
    return np.where(t2 > 0, 1 + t2, np.minimum(t1, 1.0))


def limb_shift(P, s, target, a, b, c):
    """Slide points along the limb so their parameter becomes `target`."""
    ab, bc = b - a, c - b
    seg = np.where((s > 1)[:, None], bc[None], ab[None])
    return P + (target - s)[:, None] * seg


def add_lip(pc, loop, bvh, offset=0.02, slide=None):
    """Close the gap at an opening: a ring from the rim to the surface underneath."""
    newP = []
    for v in loop:
        p = Vector(pc.P[v] if slide is None else pc.P[v] + slide)
        loc, nrm, idx, dist = bvh.find_nearest(p)
        newP.append(np.array(loc) + np.array(nrm) * offset)
    ids = pc.add_verts(np.array(newP), pc.W[loop])
    n = len(loop)
    for i in range(n):
        a, b = loop[i], loop[(i + 1) % n]
        pc.faces.append([b, a, int(ids[i]), int(ids[(i + 1) % n])])
        pc.sharp.add((min(a, b), max(a, b)))
    return ids


def add_lip_axis(pc, loop, a, b, factor=0.4, inset=0.12):
    """Close a sleeve/leg opening with a disc that shrinks towards the limb axis a->b, set back a little."""
    ax = unit(b - a)
    rel = pc.P[loop] - a
    along = rel @ ax
    rad = rel - np.outer(along, ax)
    newP = a + np.outer(along - inset, ax) + rad * factor
    ids = pc.add_verts(newP, pc.W[loop])
    n = len(loop)
    for i in range(n):
        u, v = loop[i], loop[(i + 1) % n]
        pc.faces.append([v, u, int(ids[i]), int(ids[(i + 1) % n])])
        pc.sharp.add((min(u, v), max(u, v)))
    return ids


def push_out(P, N, bvh, clearance, strength=1.0):
    P = P.copy()
    for i in range(len(P)):
        r = bvh.find_nearest(Vector(P[i]))
        if r[0] is None:
            continue
        loc, nrm = np.array(r[0]), np.array(r[1])
        sd = (P[i] - loc) @ nrm
        if sd < clearance:
            P[i] = P[i] + nrm * (clearance - sd) * strength
    return P


def drape(P, mask, axis_xz, top_y, amount, bins=40):
    """Cloth below `top_y` hangs from whatever sticks out above it (per direction around the body)."""
    idx = np.nonzero(mask & (P[:, 1] < top_y + 0.6))[0]
    if not len(idx):
        return P
    P = P.copy()
    dx = P[idx, 0] - axis_xz[0]
    dz = P[idx, 2] - axis_xz[1]
    th = np.arctan2(dx, dz)
    r = np.hypot(dx, dz)
    b = ((th + math.pi) / (2 * math.pi) * bins).astype(int) % bins
    order = np.argsort(-P[idx, 1])
    cur = np.zeros(bins)
    for k in order:
        bb = b[k]
        R = max(cur[bb], 0.5 * (cur[(bb - 1) % bins] + cur[(bb + 1) % bins]))
        if r[k] > cur[bb]:
            cur[bb] = r[k]
        if P[idx[k], 1] < top_y and R > r[k]:
            rn = r[k] + amount * (R - r[k])
            P[idx[k], 0] = axis_xz[0] + dx[k] / r[k] * rn
            P[idx[k], 2] = axis_xz[1] + dz[k] / r[k] * rn
    return P


class Character:
    def __init__(self, mh, fc, name, spec):
        self.mh, self.fc, self.name, self.spec = mh, fc, name, spec
        V = mh.macro(spec["gender"], spec["ages"], spec.get("weight", 0), spec.get("muscle", 0),
                     spec.get("height", 0))
        self.Vorig = V.copy()
        self.V = V
        J = lambda n: mh.joint(V, n)
        self.rig = {b: (J(h), J(t)) for b, (h, t) in BONE_JOINTS.items()}
        self.ground = V[:NBODY, 1].min()
        W = mh.W
        self.armw = {s: W[:, BI["upperarm_" + s]] + W[:, BI["forearm_" + s]] + W[:, BI["hand_" + s]] for s in "LR"}
        self.legw = {s: W[:, BI["thigh_" + s]] + W[:, BI["shin_" + s]] + W[:, BI["foot_" + s]] for s in "LR"}
        r = self.rig
        self.sarm = {s: limb_param(V, r["upperarm_" + s][0], r["forearm_" + s][0], r["hand_" + s][0]) for s in "LR"}
        self.sleg = {s: limb_param(V, r["thigh_" + s][0], r["shin_" + s][0], r["foot_" + s][0]) for s in "LR"}
        hip_y = r["thigh_L"][0][1]
        neck_y = r["neck"][0][1]
        self.torso = neck_y - hip_y
        self.waist_y = hip_y + (0.20 + spec["bottom"].get("high_waist", 0.0)) * self.torso
        self.scale = (V[:NBODY, 1].max() - self.ground) / 17.5
        # the neckline: a plane through the base of the neck, lower at the front
        al = math.radians(spec["top"].get("neck_tilt", 25))
        self.neck_n = np.array([0, math.cos(al), math.sin(al)])
        self.neck_p = r["neck"][0] + np.array([0, spec["top"].get("neck_up", 0.08) * self.scale, 0.0])
        self.body_full = Piece(V[:NBODY], W[:NBODY], mh.groups["body"], "skin")
        self.body_bvh = self.body_full.bvh()
        self.covered = np.zeros(NBODY, bool)
        self.pieces = []

    # -- garments ----------------------------------------------------------
    def arm_mask(self, idx, thr=0.5):
        return {s: self.armw[s][idx] > thr for s in "LR"}

    def leg_mask(self, idx, thr=0.5):
        return {s: self.legw[s][idx] > thr for s in "LR"}

    def make_top(self):
        sp = self.spec["top"]
        mh, V, r = self.mh, self.V, self.rig
        tf = mh.groups["helper-tights"]
        tucked = sp["tucked"]
        hip_y = r["thigh_L"][0][1]
        hem_y = self.waist_y - 0.55 if tucked else hip_y - sp.get("length", 0.12) * self.torso
        self.top_hem_y = hem_y
        nv = len(V)
        am = {s: self.armw[s] > 0.5 for s in "LR"}
        anyarm = am["L"] | am["R"]
        keep = (V[:, 1] > hem_y) | anyarm
        for s in "LR":
            keep &= ~(am[s] & (self.sarm[s] > sp["sleeve"]))
        keep &= ((V - self.neck_p) @ self.neck_n) < 0
        pc = Piece.sub(V, mh.W, [f for f in tf if all(keep[i] for i in f)], "top")
        src = pc.src
        P = pc.P
        # snap the rims to clean lines
        loops = boundary_loops(pc.faces)
        tag = {}
        for loop in loops:
            g = src[loop]
            if am["L"][g].mean() > 0.6:
                tag["cuff_L"] = loop
            elif am["R"][g].mean() > 0.6:
                tag["cuff_R"] = loop
            elif P[loop, 1].mean() < hem_y + 0.8 * self.scale:
                tag["hem"] = loop
            else:
                tag["neck"] = loop
        for s in "LR":
            lp = tag["cuff_" + s]
            P[lp] = limb_shift(P[lp], self.sarm[s][src[lp]], sp["sleeve"],
                               r["upperarm_" + s][0], r["forearm_" + s][0], r["hand_" + s][0])
        P[tag["hem"], 1] = hem_y
        lp = tag["neck"]
        P[lp] -= np.outer((P[lp] - self.neck_p) @ self.neck_n, self.neck_n)
        # loosen
        aw = np.clip(self.armw["L"][src] + self.armw["R"][src], 0, 1)
        N = pc.normals()
        ease = sp["ease"] + (sp["ease_sleeve"] - sp["ease"]) * aw
        if tucked:   # stay close to the body where the trousers go over it
            ease = ease * np.clip((P[:, 1] - (self.waist_y - 0.2)) / 0.8, 0.25, 1.0)
        ease = ease * self.scale
        rim = np.zeros(len(P), bool)
        rim[tag["neck"]] = True
        P = P + N * ease[:, None] * np.where(rim, 0.45, 1.0)[:, None]
        armpit_y = r["upperarm_L"][0][1] - 0.75 * self.scale
        torso_mask = aw < 0.35
        axis = (0.0, float(np.mean([r["spine1"][0][2], r["spine3"][0][2]])))
        if not tucked:
            P = drape(P, torso_mask, axis, armpit_y, sp["drape"])
        else:
            lim = np.clip((P[:, 1] - self.waist_y) / (0.25 * self.torso), 0, 1)
            Pd = drape(P, torso_mask, axis, armpit_y, sp["drape"])
            P = P + (Pd - P) * lim[:, None]
            if sp["kind"] == "blouse":      # blouses billow a little over the waistband
                bl = np.exp(-((P[:, 1] - (self.waist_y + 0.55)) / 0.45) ** 2) * torso_mask
                dx, dz = P[:, 0] - axis[0], P[:, 2] - axis[1]
                rr = np.hypot(dx, dz) + 1e-9
                P[:, 0] += dx / rr * 0.16 * bl * self.scale
                P[:, 2] += dz / rr * 0.16 * bl * self.scale
        pin = np.zeros(len(P), bool)
        for lp in tag.values():
            pin[lp] = True
        P = smooth(P, pc.faces, 5, 0.5, pin=np.nonzero(pin)[0])
        P = smooth(P, pc.faces, 2, 0.4)
        pc.P = P
        N = pc.normals()
        P = push_out(P, N, self.body_bvh, 0.045 * self.scale)
        if sp["kind"] in ("polo", "tee"):   # short sleeves stand off the arm
            for s in "LR":
                sa = self.sarm[s][src]
                f = np.clip((sa - 0.15) / (sp["sleeve"] - 0.15), 0, 1) * (self.armw[s][src] > 0.5)
                ax = unit(r["forearm_" + s][0] - r["upperarm_" + s][0])
                rel = P - r["upperarm_" + s][0]
                rad = rel - np.outer(rel @ ax, ax)
                rl = np.linalg.norm(rad, axis=1, keepdims=True) + 1e-9
                P += rad / rl * (0.14 * self.scale * f)[:, None]
        pc.P = P
        if not tucked:
            # the hem was cut along a staircase of quads and then levelled: even out its weights too,
            # and let it follow the legs only part of the way
            lowm = P[:, 1] < self.waist_y + 1.2
            Wn = np.clip(smooth(pc.W, pc.faces, 10, 0.5, mask=lowm), 0, None)
            legs = [BI[b] for b in ("thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R")]
            moved = Wn[:, legs] * 0.35
            Wn[:, legs] -= moved
            Wn[:, BI["hips"]] += moved.sum(1)
            pc.W = Wn / Wn.sum(1, keepdims=True)
        self.top, self.top_tag = pc, tag
        return pc

    def finish_top(self):
        """Collar, cuffs and hem, once the bottom garment exists."""
        sp = self.spec["top"]
        pc, tag, r = self.top, self.top_tag, self.rig
        if not sp["tucked"]:
            # hang outside the bottom garment
            bb = self.bottom.bvh()
            hem = tag["hem"]
            clr = 0.16 * max(self.scale, 0.8)
            az = float(np.mean([r["spine1"][0][2], r["hips"][0][2]]))
            low = np.nonzero(pc.P[:, 1] < self.waist_y + 0.6)[0]

            def clear(P):
                # measured straight out from the body's axis, so the hem stays a clean line
                for i in low:
                    d = np.array([P[i, 0], 0.0, P[i, 2] - az])
                    rr = np.linalg.norm(d)
                    d /= rr
                    hit = bb.ray_cast(Vector((d[0] * 8, P[i, 1], az + d[2] * 8)), Vector(-d), 8.0)
                    if hit[0] is not None and rr < 8.0 - hit[3] + clr:
                        P[i] = np.array([0.0, P[i, 1], az]) + d * (8.0 - hit[3] + clr)
                return P

            P = pc.P
            P[hem, 1] = self.top_hem_y
            P = clear(P)
            n = len(hem)
            for _ in range(3):      # even out the hem line
                rr = np.hypot(P[hem, 0], P[hem, 2] - az)
                r2 = 0.25 * np.roll(rr, 1) + 0.5 * rr + 0.25 * np.roll(rr, -1)
                k = np.maximum(r2, rr * 0.985) / rr
                P[hem, 0] *= k
                P[hem, 2] = az + (P[hem, 2] - az) * k
            P = smooth(P, pc.faces, 3, 0.4, mask=np.isin(np.arange(len(P)), low), pin=np.array(hem))
            pc.P = clear(P)
            add_lip_axis(pc, hem, np.array([0.0, self.top_hem_y + 1.0, az]), np.array([0.0, self.top_hem_y, az]),
                         0.82, 0.3 * self.scale)
        for s in "LR":
            if sp["sleeve"] > 1:
                add_lip_axis(pc, tag["cuff_" + s], r["forearm_" + s][0], r["hand_" + s][0], 0.45, 0.1 * self.scale)
            else:
                add_lip_axis(pc, tag["cuff_" + s], r["upperarm_" + s][0], r["forearm_" + s][0], 0.5, 0.25 * self.scale)
        lp = tag["neck"]
        if sp.get("collar", 0) > 0:
            up = unit(r["head"][0] - r["neck"][0])
            c = pc.P[lp].mean(0)
            rel = pc.P[lp] - c
            rad = rel - np.outer(rel @ up, up)
            rl = np.linalg.norm(rad, axis=1, keepdims=True) + 1e-9
            front = np.clip((rad / rl)[:, 2], 0, 1) ** 4          # 1 at the throat
            h = sp["collar"] * self.scale * (1 - 0.85 * front)
            newP = pc.P[lp] + np.outer(h, up) - rad / rl * 0.03 * self.scale
            ids = pc.add_verts(newP, pc.W[lp])
            n = len(lp)
            for i in range(n):
                a, b = lp[i], lp[(i + 1) % n]
                pc.faces.append([b, a, int(ids[i]), int(ids[(i + 1) % n])])
            lp = [int(i) for i in ids]
        add_lip(pc, lp, self.body_bvh, 0.012, slide=-0.1 * self.scale * self.neck_n)
        self.pieces.append(pc)
        # skin hidden by the top
        V = self.V[:NBODY]
        am = {s: self.armw[s][:NBODY] > 0.5 for s in "LR"}
        lg = (self.legw["L"][:NBODY] > 0.5) | (self.legw["R"][:NBODY] > 0.5)
        tors = ~(am["L"] | am["R"]) & ~lg & (V[:, 1] > self.top_hem_y + 0.3) & \
            (((V - self.neck_p) @ self.neck_n) < -0.22 * self.scale)
        self.covered |= tors
        for s in "LR":
            self.covered |= am[s] & (self.sarm[s][:NBODY] < sp["sleeve"] - 0.14)

    def make_bottom(self):
        sp = self.spec["bottom"]
        mh, V, r = self.mh, self.V, self.rig
        kind = sp["kind"]
        lm = {s: self.legw[s] > 0.5 for s in "LR"}
        anyarm = (self.armw["L"] > 0.5) | (self.armw["R"] > 0.5)
        waist = self.waist_y
        if kind == "skirt":
            sf = mh.groups["helper-skirt"]
            knee_y = r["shin_L"][0][1]
            ank_y = r["foot_L"][0][1]
            hem_y = knee_y - (sp["cut"] - 1.0) * (knee_y - ank_y)
            keep = (V[:, 1] > hem_y) & (V[:, 1] < waist + 0.25)
            pc = Piece.sub(V, mh.W, [f for f in sf if all(keep[i] for i in f)], "bottom")
            src, P = pc.src, pc.P
            loops = sorted(boundary_loops(pc.faces), key=lambda l: -P[l, 1].mean())
            tag = {"waist": loops[0], "hem": loops[-1]}
            P[tag["hem"], 1] = hem_y
            pin = np.nonzero(np.isin(np.arange(len(P)), tag["hem"]))[0]
            P = smooth(P, pc.faces, 3, 0.4, pin=pin)
            pc.P = P
            P = push_out(P, None, self.body_bvh, 0.1 * self.scale)
            P = smooth(P, pc.faces, 2, 0.4, pin=pin)
            P = push_out(P, None, self.body_bvh, 0.07 * self.scale)
            pc.P = P
            self.bottom_hem_y = hem_y
            # weights: the pelvis above the hip joints, the thighs below, handed over smoothly across
            # the middle so the hem swings as one piece between the legs
            hj = r["thigh_L"][0]
            sgn = 1.0 if hj[0] > 0 else -1.0
            down = np.clip((hj[1] - P[:, 1]) / (0.30 * (hj[1] - knee_y)), 0, 1)
            down = down * down * (3 - 2 * down)
            u = np.clip(0.5 + 0.5 * sgn * P[:, 0] / (0.9 * abs(hj[0])), 0, 1)
            u = u * u * (3 - 2 * u)
            Wn = pc.W.copy()
            for b in ("thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R"):
                Wn[:, BI[b]] = 0
            Wn[Wn.sum(1) < 1e-6, BI["hips"]] = 1
            Wn /= Wn.sum(1, keepdims=True)
            Wn *= (1 - down)[:, None]
            Wn[:, BI["thigh_L"]] += down * u
            Wn[:, BI["thigh_R"]] += down * (1 - u)
            pc.W = Wn
        else:
            tf = mh.groups["helper-tights"]
            keep = (V[:, 1] < waist) & ~anyarm
            for s in "LR":
                keep &= ~(lm[s] & (self.sleg[s] > sp["cut"]))
            pc = Piece.sub(V, mh.W, [f for f in tf if all(keep[i] for i in f)], "bottom")
            src, P = pc.src, pc.P
            tag = {}
            for loop in boundary_loops(pc.faces):
                g = src[loop]
                if lm["L"][g].mean() > 0.6 and P[loop, 1].mean() < waist - 1.0:
                    tag["hem_L"] = loop
                elif lm["R"][g].mean() > 0.6 and P[loop, 1].mean() < waist - 1.0:
                    tag["hem_R"] = loop
                else:
                    tag["waist"] = loop
            for s in "LR":
                lp = tag["hem_" + s]
                P[lp] = limb_shift(P[lp], self.sleg[s][src[lp]], sp["cut"],
                                   r["thigh_" + s][0], r["shin_" + s][0], r["foot_" + s][0])
            P[tag["waist"], 1] = waist
            N = pc.normals()
            lw = np.clip(self.legw["L"][src] + self.legw["R"][src], 0, 1)
            sl = np.where(self.legw["L"][src] > self.legw["R"][src], self.sleg["L"][src], self.sleg["R"][src])
            ease = sp["ease"] + (sp["ease_leg"] - sp["ease"]) * lw * np.clip((sl - 0.1) / 0.6, 0, 1)
            P = P + N * (ease * self.scale)[:, None]
            # straight legs: below the knee the cloth keeps a minimum radius around the shin
            for s in "LR":
                a, b, c = r["thigh_" + s][0], r["shin_" + s][0], r["foot_" + s][0]
                m = (self.legw[s][src] > 0.5)
                ss = self.sleg[s][src]
                if kind == "trousers":
                    ax = unit(c - b)
                    rel = P - b
                    rad = rel - np.outer(rel @ ax, ax)
                    rl = np.linalg.norm(rad, axis=1) + 1e-9
                    rmin = sp["hem_r"] * self.scale * np.clip(0.80 + 0.2 * (ss - 0.9), 0.8, 1.0)
                    f = np.clip((ss - 0.85) / 0.3, 0, 1) * m
                    grow = np.maximum(rmin - rl, 0) * f
                    P += rad / rl[:, None] * grow[:, None]
                else:   # shorts flare a little
                    ax = unit(b - a)
                    rel = P - a
                    rad = rel - np.outer(rel @ ax, ax)
                    rl = np.linalg.norm(rad, axis=1) + 1e-9
                    f = np.clip((ss - 0.2) / max(sp["cut"] - 0.2, 0.1), 0, 1) * m
                    P += rad / rl[:, None] * (0.22 * self.scale * f)[:, None]
            pin = np.zeros(len(P), bool)
            for lp in tag.values():
                pin[lp] = True
            P = smooth(P, pc.faces, 4, 0.5, pin=np.nonzero(pin)[0])
            P = smooth(P, pc.faces, 2, 0.35)
            pc.P = P
            P = push_out(P, None, self.body_bvh, 0.05 * self.scale)
            pc.P = P
        # a tucked shirt lies under the waistband
        if self.spec["top"]["tucked"]:
            tb = self.top.bvh()
            lp = tag["waist"]
            near = pc.P[:, 1] > waist - 1.0
            Pn = push_out(pc.P, None, tb, 0.05 * self.scale)
            pc.P[near] = Pn[near]
            add_lip(pc, lp, tb, 0.012)
        else:
            add_lip(pc, tag["waist"], self.body_bvh, 0.012)
        if kind == "skirt":
            # close the skirt just inside the hem; the legs pass through this shadowed panel
            lp = tag["hem"]
            c = pc.P[lp].mean(0)
            prev = lp
            for up, sc_ in ((0.07, 0.96), (0.13, 0.45)):
                ring = c + (pc.P[lp] - c) * sc_ + np.array([0, up * self.scale, 0])
                ids = [int(i) for i in pc.add_verts(ring, pc.W[lp])]
                n = len(lp)
                for i in range(n):
                    a, b = prev[i], prev[(i + 1) % n]
                    pc.faces.append([b, a, ids[i], ids[(i + 1) % n]])
                    if prev is lp:
                        pc.sharp.add((min(a, b), max(a, b)))
                prev = ids
            cid = int(pc.add_verts((c + np.array([0, 0.14 * self.scale, 0]))[None], pc.W[lp].mean(0)[None])[0])
            for i in range(len(prev)):
                pc.faces.append([prev[(i + 1) % len(prev)], prev[i], cid])
        else:
            for s in "LR":
                if sp["cut"] > 1:
                    add_lip_axis(pc, tag["hem_" + s], r["shin_" + s][0], r["foot_" + s][0], 0.35, 0.12 * self.scale)
                else:
                    add_lip_axis(pc, tag["hem_" + s], r["thigh_" + s][0], r["shin_" + s][0], 0.5, 0.3 * self.scale)
        self.bottom, self.bottom_tag = pc, tag
        self.pieces.append(pc)
        # skin hidden by it
        Vb = self.V[:NBODY]
        lmb = {s: self.legw[s][:NBODY] > 0.5 for s in "LR"}
        armb = (self.armw["L"][:NBODY] > 0.5) | (self.armw["R"][:NBODY] > 0.5)
        if kind == "skirt":
            self.covered |= ~armb & (Vb[:, 1] < waist - 0.1) & (Vb[:, 1] > self.bottom_hem_y + 1.0 * self.scale)
        else:
            pel = ~armb & ~(lmb["L"] | lmb["R"]) & (Vb[:, 1] < waist - 0.1)
            self.covered |= pel
            for s in "LR":
                self.covered |= lmb[s] & (self.sleg[s][:NBODY] < sp["cut"] - 0.12)
        return pc

    # -- shoes -------------------------------------------------------------
    def make_shoes(self):
        V, r = self.V, self.rig
        W = self.mh.W
        sole = 0.14 * self.scale
        for s in "LR":
            ank = r["foot_" + s][0]
            top_y = ank[1] + 0.12 * self.scale
            idx = np.nonzero((W[:NBODY, BI["foot_" + s]] + W[:NBODY, BI["shin_" + s]] > 0.6) &
                             (V[:NBODY, 1] < top_y) & (np.sign(V[:NBODY, 0]) == (1 if s == "L" else -1)))[0]
            pts = V[idx].copy()
            c = pts.mean(0)
            # a shoe is a little longer and wider than the foot, with a flat sole under it
            pts[:, 0] = c[0] + (pts[:, 0] - c[0]) * 1.10
            pts[:, 2] = c[2] + (pts[:, 2] - c[2]) * 1.05 + 0.04 * self.scale
            low = pts[:, 1] < self.ground + 0.35 * self.scale
            pts[low, 1] = self.ground - sole
            bm = bmesh.new()
            for p in pts:
                bm.verts.new(tuple(p))
            res = bmesh.ops.convex_hull(bm, input=bm.verts)
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new("tmp_shoe")
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new("tmp_shoe", me)
            bpy.context.scene.collection.objects.link(ob)
            m = ob.modifiers.new("r", "REMESH")
            m.mode = "VOXEL"
            m.voxel_size = 0.085 * self.scale
            m.use_smooth_shade = True
            dg = bpy.context.evaluated_depsgraph_get()
            em = ob.evaluated_get(dg).to_mesh()
            P = np.array([tuple(v.co) for v in em.vertices])
            faces = [list(p.vertices) for p in em.polygons]
            ob.evaluated_get(dg).to_mesh_clear()
            bpy.data.objects.remove(ob)
            bpy.data.meshes.remove(me)
            Wp = np.zeros((len(P), len(BONES)))
            Wp[:, BI["foot_" + s]] = 1
            pc = Piece(P, Wp, faces, "shoes")
            # round it off, keep the sole flat
            flat = P[:, 1] < self.ground - sole + 0.03
            pc.P = smooth(pc.P, pc.faces, 6, 0.5)
            N = pc.normals()
            pc.P += N * 0.05 * self.scale
            pc.P[flat, 1] = self.ground - sole
            pc.P[:, 1] = np.maximum(pc.P[:, 1], self.ground - sole)
            pc.shoe = True
            self.pieces.append(pc)
            self.covered |= (W[:NBODY, BI["foot_" + s]] > 0.5) & (V[:NBODY, 1] < ank[1] - 0.1 * self.scale) & \
                (np.sign(V[:NBODY, 0]) == (1 if s == "L" else -1))
        self.sole = sole

    # -- skin --------------------------------------------------------------
    def make_skin(self):
        fc, V = self.fc, self.V
        new, moved = fc.fill(V, bulge=0.10 * self.scale)
        for g, p in moved.items():
            V[g] = p
        nl = len(fc.loop)
        P = np.vstack([V[:NBODY], new])
        Wn = np.zeros((len(new), len(BONES)))
        Wn[:, BI["head"]] = 1
        W = np.vstack([self.mh.W[:NBODY], Wn])
        cov = self.covered
        faces = [list(f) for f in fc.keep_faces if not all(cov[i] for i in f)]
        faces += [[fc.loop[i] if i < nl else NBODY + (i - nl) for i in t] for t in fc.tris]
        pc = Piece.sub(P, W, faces, "skin")
        # soften what is left of the features around the rim
        head = pc.W[:, BI["head"]] > 0.9
        front = np.isin(pc.src, np.array(list(fc.loop) + fc.soft + fc.support)) | (pc.src >= NBODY)
        pc.P = smooth(pc.P, pc.faces, 4, 0.5, mask=(head & front).astype(float))
        self.skin = pc
        self.pieces.insert(0, pc)
        return pc


    # -- hair --------------------------------------------------------------
    HAIR = {
        # knots over |azimuth| (degrees from the front): hairline elevation seen from the middle of the
        # skull, and how far (dm) the hair hangs below ear level
        #              0     40    62    80   100   125   150   180
        "side_part": dict(hem=[34, 33, 18, 3, 15, -26, -44, -48], drop=[0] * 8),
        "receding": dict(hem=[47, 44, 20, 5, 15, -26, -43, -47], drop=[0] * 8),
        "bowl": dict(hem=[15, 14, 9, 0, 8, -26, -42, -45], drop=[0] * 8),
        "perm": dict(hem=[30, 28, 10, -8, -5, -32, -48, -52], drop=[0] * 8),
        "bob": dict(hem=[31, 27, 9, -5, -5, -5, -5, -5], drop=[0, 0, 0, 0.9, 1.05, 1.1, 1.15, 1.15]),
        "long_fringe": dict(hem=[13, 12, 8, -5, -5, -5, -5, -5], drop=[0, 0, 0, 1.3, 1.7, 2.0, 2.4, 2.5]),
    }
    KNOTS = [0, 40, 62, 80, 100, 125, 150, 180]

    def make_hair(self):
        sp = self.spec["hair"]
        st = self.HAIR[sp["style"]]
        V, r = self.V, self.rig
        hw = self.mh.W[:NBODY, BI["head"]] > 0.95
        hv = V[:NBODY][hw]
        top = hv[:, 1].max()
        k = (top - r["head"][0][1]) / 1.52                  # head size relative to the base mesh
        Cy = top - 0.85 * k
        upper = hv[hv[:, 1] > Cy - 0.1 * k]
        Cz = 0.5 * (upper[:, 2].min() + upper[:, 2].max()) - 0.03 * k
        C = np.array([0.0, Cy, Cz])
        bvh = self.body_bvh
        # hair that reaches the shoulders has to clear the clothes as well as the body
        top = self.top
        both = BVHTree.FromPolygons([tuple(q) for q in np.vstack([self.body_full.P, top.P])],
                                    [tuple(f) for f in self.body_full.faces] +
                                    [tuple(i + NBODY for i in f) for f in top.faces])
        T0 = sp["thick"] * k
        style = sp["style"]
        NT, M = 60, 12
        phi0 = math.radians(-5)

        def skull(d):
            o = C + d * 4.0
            hit = bvh.ray_cast(Vector(o), Vector(-d), 4.0)
            return (4.0 - hit[3]) if hit[0] is not None else 0.8 * k

        def body_r(th, y):
            d = np.array([math.sin(th), 0.0, math.cos(th)])
            o = np.array([0, y, Cz]) + d * 4.0
            hit = both.ray_cast(Vector(o), Vector(-d), 4.0)
            return (4.0 - hit[3]) if hit[0] is not None else 0.0

        def thick(th, ph, tip):
            a = abs(math.degrees(th))
            t = T0 * (0.6 + 0.4 * min(1.0, max(0.0, math.degrees(ph) / 50.0)))
            t *= 1 + 0.10 * math.sin(3 * th + 1.3) * math.sin(2.3 * ph + 0.7) + 0.06 * math.sin(5 * th - 0.4)
            if style in ("side_part", "bob"):
                part = math.radians(34)
                groove = math.exp(-((th - part) / math.radians(7)) ** 2) * min(1.0, max(0.0, (math.degrees(ph) - 28) / 12))
                swept = math.exp(-((th - math.radians(-20)) / math.radians(45)) ** 2) * min(1.0, max(0.0, (math.degrees(ph) - 15) / 25))
                t *= (1 - 0.55 * groove) * (1 + 0.35 * swept)
            if style == "perm":
                t *= 1 + 0.16 * math.sin(9 * th + 0.5) * math.sin(8 * ph) + 0.10 * math.sin(14 * th) * math.sin(11 * ph + 1)
            if style == "bowl":
                t *= 1 + 0.25 * math.exp(-(a / 70.0) ** 2) * (1 - min(1.0, max(0.0, math.degrees(ph) / 50.0)))
            if style == "receding":
                t *= 0.75 + 0.25 * min(1.0, a / 90.0)
            return t * (0.3 + 0.7 * min(1.0, tip / 0.3))        # thin out towards the hairline

        P = [C + np.array([0, 1, 0]) * (skull(np.array([0.0, 1.0, 0.0])) + T0)]
        hang = np.zeros((NT, M), bool)
        for i in range(NT):
            th = -math.pi + 2 * math.pi * i / NT
            a = abs(math.degrees(th))
            hem = math.radians(np.interp(a, self.KNOTS, st["hem"]))
            dr = float(np.interp(a, self.KNOTS, st["drop"])) * k
            if style in ("side_part",) and th < 0:
                hem -= math.radians(3) * math.exp(-((a - 50) / 25.0) ** 2)
            end = max(hem, phi0) if dr > 0 else hem
            R = 0.9 * k
            S_sph = R * (math.pi / 2 - end)
            S = S_sph + dr
            d_end = np.array([math.sin(th) * math.cos(end), math.sin(end), math.cos(th) * math.cos(end)])
            p_end = C + d_end * (skull(d_end) + thick(th, end, 1.0 if dr > 0 else 0.0))
            rho0 = math.hypot(p_end[0], p_end[2] - Cz)
            for j in range(1, M + 1):
                sarc = S * j / M
                tip = 1 - j / M
                if sarc <= S_sph + 1e-9:
                    ph = math.pi / 2 - sarc / R
                    d = np.array([math.sin(th) * math.cos(ph), math.sin(ph), math.cos(th) * math.cos(ph)])
                    P.append(C + d * (skull(d) + thick(th, ph, 1.0 if dr > 0 else tip)))
                else:
                    u = (sarc - S_sph) / max(dr, 1e-6)
                    y = p_end[1] - (sarc - S_sph)
                    rho = max(rho0 * (1 - 0.10 * u * u), body_r(th, y) + T0 * 0.55)
                    P.append(np.array([math.sin(th) * rho, y, Cz + math.cos(th) * rho]))
                    hang[i, j - 1] = True
        P = np.array(P)
        vid = lambda i, j: 1 + (i % NT) * M + (j - 1)
        faces = []
        for i in range(NT):
            faces.append([0, vid(i + 1, 1), vid(i, 1)])
            for j in range(1, M):
                faces.append([vid(i, j), vid(i + 1, j), vid(i + 1, j + 1), vid(i, j + 1)])
        Wp = np.zeros((len(P), len(BONES)))
        Wp[:, BI["head"]] = 1
        pc = Piece(P, Wp, faces, "hair")
        # make sure it faces outwards
        N = pc.normals()
        if ((P - C) * N).sum() < 0:
            pc.faces = [f[::-1] for f in pc.faces]
        hem_loop = boundary_loops(pc.faces)[0]
        pin = np.array(hem_loop)
        pc.P = smooth(pc.P, pc.faces, 2, 0.45, pin=pin)
        pc.P = push_out(pc.P, None, both, 0.035 * k)
        # long hair moves a little with the neck and shoulders
        hm = np.zeros(len(P))
        hm[1:] = hang.reshape(-1)
        if hm.any():
            low = np.clip((r["head"][0][1] + 0.2 * k - pc.P[:, 1]) / (1.2 * k), 0, 1) * hm
            pc.W[:, BI["head"]] = 1 - 0.6 * low
            pc.W[:, BI["neck"]] = 0.35 * low
            pc.W[:, BI["spine3"]] = 0.25 * low
        add_lip(pc, hem_loop, both, 0.012)
        self.hair = pc
        self.pieces.append(pc)
        return pc


# ----------------------------------------------------------------------------
# poses and clips (armature space: metres, +X = the character's left, -Y = forward, +Z = up)
# ----------------------------------------------------------------------------
X_, Y_, Z_ = np.eye(3)
FWD = -Y_
SIDES = (("L", 1.0), ("R", -1.0))
rad = math.radians


def Rx(a):
    return rot_axis(X_, a)


def Ry(a):
    return rot_axis(Y_, a)


def Rz(a):
    return rot_axis(Z_, a)


def frame(d, n):
    d = unit(d)
    n = unit(n - (n @ d) * d)
    return np.stack([d, n, np.cross(d, n)], 1)


def aim(d0, n0, d1, n1):
    return frame(d1, n1) @ frame(d0, n0).T


def two_bone(a, target, l1, l2, pole):
    """Mid joint and the two directions for a 2-bone chain from a to target."""
    v = target - a
    d = np.linalg.norm(v)
    d = min(max(d, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9985)
    e = unit(v)
    x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(l1 * l1 - x * x, 0.0))
    n = unit(pole - (pole @ e) * e)
    mid = a + e * x + n * h
    end = a + e * d
    return unit(mid - a), unit(end - mid)


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def mquat(M):
    return Matrix(M.tolist()).to_quaternion()


def qmat(q):
    return np.array(q.to_matrix())


def mslerp(A, B, w):
    return qmat(mquat(A).slerp(mquat(B), w))


class Skel:
    def __init__(self, heads):
        self.h = {b: np.array(v, float) for b, v in heads.items()}
        h = self.h
        self.u0, self.f0, self.n0, self.la = {}, {}, {}, {}
        self.t0, self.s0, self.k0t, self.k0s, self.ll = {}, {}, {}, {}, {}
        for s, sg in SIDES:
            sh, el, wr = h["upperarm_" + s], h["forearm_" + s], h["hand_" + s]
            self.u0[s], self.f0[s] = unit(el - sh), unit(wr - el)
            self.n0[s] = unit(np.cross(self.u0[s], self.f0[s]))
            self.la[s] = (np.linalg.norm(el - sh), np.linalg.norm(wr - el))
            hp, kn, an = h["thigh_" + s], h["shin_" + s], h["foot_" + s]
            self.t0[s], self.s0[s] = unit(kn - hp), unit(an - kn)
            self.k0t[s] = unit(X_ - (X_ @ self.t0[s]) * self.t0[s])
            self.k0s[s] = unit(X_ - (X_ @ self.s0[s]) * self.s0[s])
            self.ll[s] = (np.linalg.norm(kn - hp), np.linalg.norm(an - kn))
        self.ankle_h = h["foot_L"][2]
        self.ankle_y = h["foot_L"][1]
        self.hipc = 0.5 * (h["thigh_L"] + h["thigh_R"])
        self.hipx = abs(h["thigh_L"][0])
        self.leg = self.ll["L"][0] + self.ll["L"][1]
        self.sc = self.leg / 0.80           # size relative to an average adult


TORSO = ("hips", "spine1", "spine2", "spine3", "neck", "head")


class Pose:
    def __init__(self, sk):
        self.sk = sk
        self.t = np.zeros(3)
        self.R = {b: np.eye(3) for b in TORSO}                 # relative to the parent
        self.clav = {s: np.eye(3) for s in "LR"}
        self.arm = {}                                          # side -> (u, f, relative-to-chest?)
        self.armik = {}                                        # side -> (wrist target, pole)
        self.hand = {s: np.eye(3) for s in "LR"}
        self.twist = {s: 0.0 for s in "LR"}                    # turn of the forearm about its own length
        self.leg = {}                                          # side -> dict(ankle, pitch, yaw, pole)

    def torso(self):
        sk = self.sk
        h = sk.h
        D, p = {"root": np.eye(3)}, {"root": np.zeros(3)}
        D["hips"] = self.R["hips"]
        p["hips"] = h["hips"] + self.t
        for b in TORSO[1:]:
            par = PARENT[b]
            D[b] = D[par] @ self.R[b]
            p[b] = p[par] + D[par] @ (h[b] - h[par])
        for s in "LR":
            c = "clavicle_" + s
            D[c] = D["spine3"] @ self.clav[s]
            p[c] = p["spine3"] + D["spine3"] @ (h[c] - h["spine3"])
            p["upperarm_" + s] = p[c] + D[c] @ (h["upperarm_" + s] - h[c])
            p["thigh_" + s] = p["hips"] + D["hips"] @ (h["thigh_" + s] - h["hips"])
        return D, p

    def solve(self):
        sk = self.sk
        h = sk.h
        D, p = self.torso()
        for s, sg in SIDES:
            ua, fa, hd = "upperarm_" + s, "forearm_" + s, "hand_" + s
            if s in self.armik:
                tgt, pole = self.armik[s]
                u, f = two_bone(p[ua], tgt, sk.la[s][0], sk.la[s][1], pole)
            else:
                u, f, rel = self.arm[s]
                if rel:
                    u, f = D["spine3"] @ u, D["spine3"] @ f
            u, f = unit(u), unit(f)
            n1 = np.cross(u, f)
            if np.linalg.norm(n1) < 0.05:
                n1 = D["clavicle_" + s] @ sk.n0[s]
            D[ua] = aim(sk.u0[s], sk.n0[s], u, n1)
            p[fa] = p[ua] + u * sk.la[s][0]
            D[fa] = aim(sk.f0[s], sk.n0[s], f, n1)
            p[hd] = p[fa] + f * sk.la[s][1]
            tw = rot_axis(sk.f0[s], self.twist[s] * 0.5)
            D[fa] = D[fa] @ tw
            D[hd] = D[fa] @ tw @ self.hand[s]
            th, sh, ft = "thigh_" + s, "shin_" + s, "foot_" + s
            lg = self.leg[s]
            t1, s1 = two_bone(p[th], lg["ankle"], sk.ll[s][0], sk.ll[s][1], lg.get("pole", FWD))
            k1 = np.cross(t1, s1)
            if np.linalg.norm(k1) < 0.03:
                k1 = X_
            D[th] = aim(sk.t0[s], sk.k0t[s], t1, k1)
            p[sh] = p[th] + t1 * sk.ll[s][0]
            D[sh] = aim(sk.s0[s], sk.k0s[s], s1, k1)
            p[ft] = p[sh] + s1 * sk.ll[s][1]
            D[ft] = Rz(lg.get("yaw", 0.0)) @ Rx(lg.get("pitch", 0.0))
        self.D, self.p = D, p
        return D, p

    def snapshot(self):
        """Everything needed to blend two solved poses."""
        D, p = self.solve()
        arms = {}
        for s in "LR":
            u = unit(p["forearm_" + s] - p["upperarm_" + s])
            f = unit(p["hand_" + s] - p["forearm_" + s])
            arms[s] = (u, f)
        return dict(t=self.t.copy(), R={b: self.R[b].copy() for b in TORSO},
                    clav=dict(self.clav), arms=arms, hand=dict(self.hand), twist=dict(self.twist),
                    leg={s: dict(self.leg[s]) for s in "LR"})

    @staticmethod
    def blend(sk, A, B, w):
        P = Pose(sk)
        P.t = A["t"] * (1 - w) + B["t"] * w
        for b in TORSO:
            P.R[b] = mslerp(A["R"][b], B["R"][b], w)
        for s in "LR":
            P.clav[s] = mslerp(A["clav"][s], B["clav"][s], w)
            P.hand[s] = mslerp(A["hand"][s], B["hand"][s], w)
            P.twist[s] = A["twist"][s] * (1 - w) + B["twist"][s] * w
            ua, fa = A["arms"][s]
            ub, fb = B["arms"][s]
            P.arm[s] = (unit(ua * (1 - w) + ub * w), unit(fa * (1 - w) + fb * w), False)
            la, lb = A["leg"][s], B["leg"][s]
            P.leg[s] = dict(ankle=la["ankle"] * (1 - w) + lb["ankle"] * w,
                            pitch=la.get("pitch", 0) * (1 - w) + lb.get("pitch", 0) * w,
                            yaw=la.get("yaw", 0) * (1 - w) + lb.get("yaw", 0) * w,
                            pole=unit(la.get("pole", FWD) * (1 - w) + lb.get("pole", FWD) * w))
        return P


def lbs(V, W, sk, D, p):
    """Linear blend skinning of rest vertices V (n,3) with weights W (n,NB)."""
    out = np.zeros_like(V)
    for b, k in BI.items():
        w = W[:, k]
        nz = w > 0
        if not nz.any():
            continue
        out[nz] += w[nz, None] * ((V[nz] - sk.h[b]) @ D[b].T + p[b])
    return out


# -- the clips ---------------------------------------------------------------
def hang_arm(sg, swing=0.0, flex=rad(17), abd=rad(8)):
    u = Rx(-swing) @ unit(np.array([sg * math.sin(abd), 0.03, -math.cos(abd)]))
    f = Rx(-flex) @ u + np.array([-sg * 0.04, 0, 0])
    return unit(u), unit(f), True


def stand(sk):
    P = Pose(sk)
    P.t = np.array([0, 0, -0.012 * sk.sc])
    for s, sg in SIDES:
        P.leg[s] = dict(ankle=np.array([sg * 0.82 * sk.hipx, sk.ankle_y, sk.ankle_h]), yaw=sg * rad(7), pole=FWD)
        P.arm[s] = hang_arm(sg)
    return P


def clip_idle(sk, t, T=4.0):
    ph = 2 * math.pi * t / T
    P = stand(sk)
    P.t[0] += 0.007 * sk.sc * math.sin(ph)
    P.R["hips"] = Ry(rad(0.7) * math.sin(ph))
    P.R["spine1"] = Ry(-rad(0.7) * math.sin(ph))
    P.R["spine3"] = Rx(rad(0.7) * math.sin(ph + 1.0))
    P.R["head"] = Rz(rad(2.2) * math.sin(ph + 0.6)) @ Rx(rad(0.8) * math.sin(2 * ph))
    for s, sg in SIDES:
        P.arm[s] = hang_arm(sg, swing=rad(1.2) * math.sin(ph + 0.4 * sg), abd=rad(8 + 0.5 * math.sin(ph + 1)))
    return P


def walk_setup(sk, T):
    stride = 1.27 * sk.leg
    return dict(stride=stride, T=T, speed=stride / T)


def walk_foot(sk, p, stride):
    """Ankle (forward, up) and foot pitch for gait phase p in [0,1); 0 = heel strike."""
    stance = 0.62
    ah = sk.ankle_h
    dh, db = 0.050 * sk.sc, 0.125 * sk.sc
    x0 = 0.5 * stride * stance - 0.065 * sk.sc      # the foot lands a little ahead of the hip, leaves well behind

    def planted(q):
        xf = x0 - stride * q
        if q < 0.09:
            psi = rad(-14) * (1 - smoothstep(0, 0.09, q))
        elif q < 0.40:
            psi = 0.0
        else:
            psi = rad(50) * ((q - 0.40) / (stance - 0.40)) ** 1.6
        c, s = math.cos(psi), math.sin(psi)
        if psi < 0:
            return xf - dh + c * dh + s * ah, -s * dh + c * ah, psi
        return xf + db - c * db + s * ah, s * db + c * ah, psi

    p = p % 1.0
    if p <= stance:
        return planted(p)
    e = (p - stance) / (1 - stance)
    f0, u0, s0 = planted(stance)
    f1, u1, s1 = planted(0.0)
    m = -stride * (1 - stance)
    h00, h10 = 2 * e ** 3 - 3 * e ** 2 + 1, e ** 3 - 2 * e ** 2 + e
    h01, h11 = -2 * e ** 3 + 3 * e ** 2, e ** 3 - e ** 2
    f = h00 * f0 + h10 * m + h01 * f1 + h11 * m * 0.45
    ee = e * e * (3 - 2 * e)
    u = u0 + (u1 - u0) * ee + 0.035 * sk.sc * math.sin(math.pi * e ** 0.85) ** 1.5
    psi = s0 + (s1 - s0) * smoothstep(0.0, 0.85, e)
    return f, u, psi


def walk_height(sk, stride):
    """Pelvis height over the gait cycle: as high as the planted legs allow, smoothed (cached)."""
    key = round(stride, 4)
    cache = sk.__dict__.setdefault("_walk_h", {})
    if key not in cache:
        n = 64
        hip_h = sk.hipc[2] - sk.ankle_h
        top = np.zeros(n)
        for k in range(n):
            lim = sk.hipc[2] - 0.012 * sk.sc
            for off in (0.0, 0.5):
                f, u, psi = walk_foot(sk, (k / n + off) % 1.0, stride)
                if (k / n + off) % 1.0 <= 0.66:
                    reach = (sk.leg * 0.988) ** 2 - f * f - (0.25 * sk.hipx) ** 2
                    lim = min(lim, u + math.sqrt(max(reach, 1e-6)))
            top[k] = lim
        sm = top.copy()
        for _ in range(8):       # round the corners without ever asking a leg to over-reach
            sm = np.minimum(top, 0.25 * np.roll(sm, 1) + 0.5 * sm + 0.25 * np.roll(sm, -1))
        cache[key] = sm - sk.hipc[2]
    return cache[key]


def clip_walk(sk, t, T=1.1):
    w = walk_setup(sk, T)
    pL = (t / T) % 1.0
    hz = walk_height(sk, w["stride"])
    x = pL * len(hz)
    i0 = int(x) % len(hz)
    dz = hz[i0] + (hz[(i0 + 1) % len(hz)] - hz[i0]) * (x - int(x))
    P = Pose(sk)
    c1 = math.cos(2 * math.pi * (pL - 0.31))
    yaw = -rad(4.0) * math.cos(2 * math.pi * pL)
    roll = -rad(2.0) * c1
    P.t = np.array([0.015 * sk.sc * c1, 0.0, dz])
    P.R["hips"] = Rz(yaw) @ Ry(roll) @ Rx(rad(1.5))
    P.R["spine1"] = Rz(-yaw * 0.7) @ Ry(-roll * 0.8) @ Rx(rad(1.0))
    P.R["spine2"] = Rz(-yaw * 0.7)
    P.R["spine3"] = Rz(-yaw * 0.6) @ Ry(-roll * 0.3)
    P.R["neck"] = Rz(yaw * 0.5) @ Rx(rad(-1.0))
    P.R["head"] = Rz(yaw * 0.5)
    for s, sg in SIDES:
        ps = pL if s == "L" else pL + 0.5
        f, u, psi = walk_foot(sk, ps, w["stride"])
        P.leg[s] = dict(ankle=np.array([sg * 0.62 * sk.hipx, sk.ankle_y - f, u]), pitch=psi, yaw=sg * rad(6),
                        pole=FWD)
        a = -math.cos(2 * math.pi * ps)                      # +1 when this arm is forward
        swing = rad(2 + 16 * a) if a > 0 else rad(2 + 13 * a)
        flex = rad(15 + 12 * (0.5 + 0.5 * a))
        P.arm[s] = hang_arm(sg, swing=swing, flex=flex, abd=rad(7))
    return P


def seat_dims(sk):
    lt, ls = sk.ll["L"]
    fwd = 0.84 * lt
    hz = sk.ankle_h + math.sqrt(max(ls * ls - (lt - fwd) ** 2, 1e-6))
    return fwd, hz


def seated(sk, lean=rad(-7)):
    P = Pose(sk)
    fwd, hz = seat_dims(sk)
    P.R["hips"] = Rx(lean)
    P.R["spine1"] = Rx(rad(3.5))
    P.R["spine2"] = Rx(rad(3.0))
    P.R["spine3"] = Rx(rad(2.0))
    P.R["neck"] = Rx(rad(1.0))
    hc = sk.hipc - sk.h["hips"]
    P.t = np.array([0, 0, hz]) - (sk.h["hips"] + P.R["hips"] @ hc)
    for s, sg in SIDES:
        P.leg[s] = dict(ankle=np.array([sg * 0.9 * sk.hipx, sk.ankle_y - fwd, sk.ankle_h]), yaw=sg * rad(5),
                        pole=unit(FWD + 0.25 * Z_ + sg * 0.08 * X_))
        P.armik[s] = (np.array([sg * 1.05 * sk.hipx, -0.50 * sk.ll["L"][0], hz + 0.115 * sk.sc]),
                      np.array([sg * 0.7, 0.75, -0.2]))
        P.hand[s] = Rx(rad(-12))
    return P


def clip_sit(sk, t, T=4.0):
    ph = 2 * math.pi * t / T
    P = seated(sk)
    P.R["spine3"] = Rx(rad(2.0) + rad(0.7) * math.sin(ph))
    P.R["head"] = Rz(rad(2.0) * math.sin(ph + 0.5)) @ Rx(rad(1.0) * math.sin(2 * ph + 1))
    return P


def table_h(sk):
    """Height of the wrists when they rest on the table the seated clips imply."""
    fwd, hz = seat_dims(sk)
    return hz + 0.215 * sk.sc


def clip_eat(sk, t, T=3.0):
    P = seated(sk, lean=rad(-2))
    fwd, hz = seat_dims(sk)
    th = table_h(sk)
    e = smoothstep(0.25, 1.05, t) * (1 - smoothstep(1.5, 2.35, t))
    P.R["spine2"] = Rx(rad(3.0 + 5.0 * e))
    P.R["neck"] = Rx(rad(4 + 5 * e))
    P.R["head"] = Rx(rad(8 - 3 * e))
    D, p = P.torso()
    mouth = p["head"] + D["head"] @ (np.array([-0.025, -0.165, -0.075]) * sk.sc)
    plate = np.array([-0.10 * sk.sc, -0.33 * sk.sc, th])
    lift = math.sin(math.pi * e) * 0.03 * sk.sc
    P.armik["R"] = (plate + (mouth - plate) * e + np.array([0, 0, lift]), np.array([-0.8, 0.3, -0.9]))
    P.twist["R"] = rad(55) * e
    P.armik["L"] = (np.array([0.15 * sk.sc, -0.30 * sk.sc, th]), np.array([0.8, 0.5, -0.4]))
    P.hand["R"] = Rx(rad(-10 * (1 - e)))
    P.hand["L"] = Rx(rad(-10))
    return P


def clip_applaud(sk, t, T=0.5):
    ph = 2 * math.pi * t / T
    P = seated(sk, lean=rad(-5))
    D, p = P.torso()
    c = p["spine3"] + np.array([0, -0.25 * sk.sc, -0.10 * sk.sc])
    op = (0.5 - 0.5 * math.cos(ph)) ** 1.3
    gap = (0.052 + 0.060 * op) * sk.sc
    for s, sg in SIDES:
        P.armik[s] = (c + np.array([sg * gap, 0, sg * 0.004 * sk.sc]), np.array([sg * 0.55, 0.45, -0.7]))
        P.twist[s] = -sg * rad(80)
        P.hand[s] = Rz(sg * rad(12) * (1 - op))
    P.R["head"] = Rx(rad(1.5) * math.sin(ph))
    return P


def clip_drive(sk, t, T=3.0):
    ph = 2 * math.pi * t / T
    P = seated(sk, lean=rad(-9))
    fwd, hz = seat_dims(sk)
    turn = rad(5) * math.sin(ph)
    c = np.array([0, -0.40 * sk.sc, hz + 0.27 * sk.sc])
    rr = 0.165 * sk.sc
    for s, sg in SIDES:
        a = rad(58) * sg + turn
        P.armik[s] = (c + np.array([math.sin(a) * rr, 0.03 * sk.sc * math.cos(a), math.cos(a) * rr * 0.9]),
                      np.array([sg * 0.6, 0.3, -0.75]))
        P.hand[s] = Rx(rad(-18))
    P.leg["R"]["ankle"] = P.leg["R"]["ankle"] + np.array([0, -0.07 * sk.sc, 0.015 * sk.sc])
    P.leg["R"]["pitch"] = rad(12)
    P.R["head"] = Rz(rad(1.5) * math.sin(ph + 0.4))
    return P


def stand_advance(sk):
    """How far forward of the seat the character ends up after standing."""
    fwd, hz = seat_dims(sk)
    return fwd


def clip_stand_up(sk, t, T=1.2):
    adv = stand_advance(sk)
    A = seated(sk).snapshot()
    Bp = clip_idle(sk, 0.0)
    Bp.t = Bp.t + np.array([0, -adv, 0])
    for s in "LR":
        Bp.leg[s]["ankle"] = Bp.leg[s]["ankle"] + np.array([0, -adv, 0])
    B = Bp.snapshot()
    # feet stay where they were: only spread/turn changes, so move them with the blend
    x = t / T
    w = smoothstep(0.12, 1.0, x)
    P = Pose.blend(sk, A, B, w)
    # lean into it, then straighten
    lean = math.sin(math.pi * min(1.0, x / 0.8)) ** 1.2
    P.R["hips"] = P.R["hips"] @ Rx(rad(22) * lean)
    P.R["spine2"] = P.R["spine2"] @ Rx(rad(6) * lean)
    P.R["head"] = P.R["head"] @ Rx(rad(-12) * lean)
    # the pelvis travels forward early and rises late
    # the pelvis swings up and over the knees: it rises first and comes forward late
    wa = smoothstep(0.08, 0.97, x) * math.pi / 2
    wf, wz = 1 - math.cos(wa), math.sin(wa)
    P.t[1] = A["t"][1] * (1 - wf) + B["t"][1] * wf
    P.t[2] = A["t"][2] * (1 - wz) + B["t"][2] * wz
    return P


def clip_browse(sk, t, T=6.0):
    P = clip_idle(sk, 0.0)
    D, p = P.torso()
    sh = p["upperarm_R"]
    shelf = sh + np.array([0.04 * sk.sc, -0.37 * sk.sc, -0.10 * sk.sc])
    chest = p["spine3"] + np.array([-0.07 * sk.sc, -0.25 * sk.sc, -0.10 * sk.sc])
    reach1 = smoothstep(0.7, 1.6, t) * (1 - smoothstep(2.1, 2.8, t))
    hold = smoothstep(2.1, 2.9, t) * (1 - smoothstep(4.0, 4.6, t))
    reach2 = smoothstep(4.0, 4.7, t) * (1 - smoothstep(5.0, 5.7, t))
    reach = reach1 + reach2
    act = max(reach, hold)
    # resting right arm, as wrist position
    Ps = clip_idle(sk, 0.0)
    Ps.solve()
    rest = Ps.p["hand_R"]
    tgt = rest + (shelf - rest) * reach + (chest - rest) * hold
    if act > 1e-3:
        P.armik["R"] = (tgt, unit(np.array([-0.6, 0.5, -0.6])))
        P.hand["R"] = Rx(rad(-15) * hold)
        P.twist["R"] = rad(40) * hold
        restL = Ps.p["hand_L"]
        tl = restL + (chest + np.array([0.14 * sk.sc, 0.02, -0.02]) - restL) * hold
        if hold > 1e-3:
            P.armik["L"] = (tl, unit(np.array([0.6, 0.5, -0.6])))
    P.R["spine2"] = Rx(rad(3) * reach) @ Rz(rad(-3) * reach)
    P.R["neck"] = Rx(rad(-4) * reach + rad(9) * hold)
    P.R["head"] = Rx(rad(-6) * reach + rad(16) * hold) @ Rz(rad(-8) * reach - rad(4) * hold)
    P.t[0] += 0.004 * sk.sc * math.sin(2 * math.pi * t / T)
    return P


CLIPS = collections.OrderedDict([
    # name: (function, duration, sample rate, loops)
    ("idle", (clip_idle, 4.0, 7.5, True)),
    ("walk", (clip_walk, 1.1, 30.0, True)),
    ("browse", (clip_browse, 6.0, 10.0, True)),
    ("sit", (clip_sit, 4.0, 5.0, True)),
    ("eat", (clip_eat, 3.0, 12.0, True)),
    ("stand_up", (clip_stand_up, 1.2, 25.0, False)),
    ("applaud", (clip_applaud, 0.5, 32.0, True)),
    ("drive", (clip_drive, 3.0, 6.0, True)),
])


def clip_pose(sk, name, t, T=None):
    fn, dur, rate, loop = CLIPS[name]
    return fn(sk, t, T or dur)


# ----------------------------------------------------------------------------
# assembly: Blender objects, decimation, armature, ambient occlusion
# ----------------------------------------------------------------------------
def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def decimate(ob, target):
    n = tri_count(ob.data)
    m = ob.modifiers.new("tri", "TRIANGULATE")
    new = None
    if n > target:
        d = ob.modifiers.new("dec", "DECIMATE")
        if "_rim" in ob.vertex_groups:
            d.vertex_group = "_rim"
            d.invert_vertex_group = True
            d.vertex_group_factor = 2.0
        ratio = target / n
        for _ in range(5):          # the ratio is only approximate once a vertex group is involved
            d.ratio = ratio
            if new is not None:
                bpy.data.meshes.remove(new)
            dg = bpy.context.evaluated_depsgraph_get()
            new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
            got = tri_count(new)
            if abs(got - target) < 0.03 * target:
                break
            ratio = min(1.0, max(0.01, ratio * target / got))
    else:
        dg = bpy.context.evaluated_depsgraph_get()
        new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    ob.modifiers.clear()
    if "_rim" in ob.vertex_groups:
        ob.vertex_groups.remove(ob.vertex_groups["_rim"])
    old = ob.data
    ob.data = new
    bpy.data.meshes.remove(old)
    new.polygons.foreach_set("use_smooth", [True] * len(new.polygons))
    return tri_count(new)


def make_armature(name, ch, ground):
    arm = bpy.data.armatures.new(name + "_rig")
    ob = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    g = np.array([0, 0, ground])
    for b in BONES:
        eb = arm.edit_bones.new(b)
        if b == "root":
            eb.head, eb.tail = (0, 0, 0), (0, 0, 0.1)
        else:
            h, t = ch.rig[b]
            eb.head = tuple(to_bl(h) - g)
            eb.tail = tuple(to_bl(t) - g)
            eb.parent = arm.edit_bones[PARENT[b]]
            eb.use_connect = False
        eb.align_roll(Vector((0, 0, 1)) if b.startswith("foot") else Vector((0, -1, 0)))
    heads = {b: np.array(arm.edit_bones[b].head) for b in BONES}
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob, heads


def mesh_arrays(ob):
    me = ob.data
    n = len(me.vertices)
    V = np.zeros(n * 3)
    me.vertices.foreach_get("co", V)
    V = V.reshape(-1, 3)
    me.calc_loop_triangles()
    T = np.zeros(len(me.loop_triangles) * 3, int)
    me.loop_triangles.foreach_get("vertices", T)
    T = T.reshape(-1, 3)
    names = [g.name for g in ob.vertex_groups]
    W = np.zeros((n, len(BONES)))
    for v in me.vertices:
        for g in v.groups:
            k = BI.get(names[g.group])
            if k is not None:
                W[v.index, k] = g.weight
    s = W.sum(1, keepdims=True)
    s[s == 0] = 1
    return V, T, W / s


_AO_DIRS = None


def ambient_occlusion(V, T, rays=40, reach=0.32):
    """Per-vertex ambient occlusion by ray casting (cosine weighted hemisphere)."""
    global _AO_DIRS
    if _AO_DIRS is None or len(_AO_DIRS) != rays:
        rng = np.random.RandomState(7)
        u1 = (np.arange(rays) + rng.rand(rays)) / rays
        u2 = rng.permutation(rays) / rays + rng.rand(rays) / rays
        r = np.sqrt(u1)
        _AO_DIRS = np.stack([r * np.cos(2 * np.pi * u2), r * np.sin(2 * np.pi * u2), np.sqrt(1 - u1)], 1)
    N = vertex_normals(V, T)
    bvh = BVHTree.FromPolygons([tuple(p) for p in V], [tuple(t) for t in T])
    ao = np.ones(len(V))
    for i in range(len(V)):
        n = N[i]
        a = np.array([1.0, 0, 0]) if abs(n[0]) < 0.9 else np.array([0, 1.0, 0])
        t = unit(np.cross(n, a))
        b = np.cross(n, t)
        dirs = _AO_DIRS[:, 0:1] * t + _AO_DIRS[:, 1:2] * b + _AO_DIRS[:, 2:3] * n
        o = Vector(V[i] + n * 0.004)
        occ = 0.0
        for d in dirs:
            hit = bvh.ray_cast(o, Vector(d), reach)
            if hit[0] is not None:
                occ += 1.0 - hit[3] / reach
        ao[i] = 1.0 - occ / rays
    return ao


def apply_pose(arm_ob, P):
    D, p = P.solve()
    bones = arm_ob.data.bones
    for b in BONES[1:]:
        pb = arm_ob.pose.bones[b]
        B = np.array(bones[b].matrix_local.to_3x3())
        L = B.T @ D[PARENT[b]].T @ D[b] @ B
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = mquat(L)
        pb.location = (0, 0, 0)
    B = np.array(bones["hips"].matrix_local.to_3x3())
    arm_ob.pose.bones["hips"].location = tuple(B.T @ P.t)
    bpy.context.view_layer.update()
    return D, p


# ----------------------------------------------------------------------------
# GLB: export the skinned mesh from Blender, then write the clips into the file
# ----------------------------------------------------------------------------
def glb_read(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF"
    off = 12
    js, binb = None, b""
    while off < len(data):
        ln, kind = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + ln]
        if kind == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
        elif kind == 0x004E4942:
            binb = bytes(chunk)
        off += 8 + ln
    return js, bytearray(binb)


def glb_write(path, js, binb):
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    binb = bytes(binb) + b"\0" * ((4 - len(binb) % 4) % 4)
    js["buffers"][0]["byteLength"] = len(binb)
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    total = 12 + 8 + len(jb) + 8 + len(binb)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(binb), 0x004E4942))
        f.write(binb)
    return total


def node_matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    M = np.eye(4)
    if "rotation" in n:
        x, y, z, w = n["rotation"]
        M[:3, :3] = qmat(Quaternion((w, x, y, z)))
    if "scale" in n:
        M[:3, :3] = M[:3, :3] @ np.diag(n["scale"])
    if "translation" in n:
        M[:3, 3] = n["translation"]
    return M


BL2GL = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])


def inject(path, sk, colors, clip_T):
    """Fix the materials and write the animation clips into an exported GLB."""
    js, binb = glb_read(path)
    nodes = js["nodes"]
    idx = {n.get("name"): i for i, n in enumerate(nodes)}
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i

    def world(i):
        M = node_matrix(nodes[i])
        return world(parent[i]) @ M if i in parent else M
    W0 = {b: world(idx[b]) for b in BONES}
    for b in BONES:
        assert np.abs(W0[b][:3, 3] - BL2GL @ sk.h[b]).max() < 2e-4, ("rest mismatch", b)

    def add_accessor(arr, kind, minmax=False):
        arr = np.ascontiguousarray(arr, np.float32)
        while len(binb) % 4:
            binb.append(0)
        off = len(binb)
        binb.extend(arr.tobytes())
        js["bufferViews"].append({"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes})
        acc = {"bufferView": len(js["bufferViews"]) - 1, "componentType": 5126, "count": len(arr), "type": kind}
        if minmax:
            acc["min"], acc["max"] = [float(arr.min())], [float(arr.max())]
        js["accessors"].append(acc)
        return len(js["accessors"]) - 1

    anims = []
    for name, (fn, dur, rate, loop) in CLIPS.items():
        T = clip_T.get(name, dur)
        nk = max(2, int(round(T * rate))) + 1
        times = np.linspace(0, T, nk)
        rot = {b: [] for b in BONES[1:]}
        tr = []
        for k, t in enumerate(times):
            P = fn(sk, 0.0 if (loop and k == nk - 1) else float(t), T)
            D, p = P.solve()
            M = {"root": W0["root"]}
            for b in BONES[1:]:
                Mb = np.eye(4)
                Mb[:3, :3] = (BL2GL @ D[b] @ BL2GL.T) @ W0[b][:3, :3]
                Mb[:3, 3] = BL2GL @ p[b]
                M[b] = Mb
            for b in BONES[1:]:
                Nl = np.linalg.inv(M[PARENT[b]]) @ M[b]
                q = mquat(Nl[:3, :3])
                q = np.array([q.x, q.y, q.z, q.w])
                if rot[b] and np.dot(rot[b][-1], q) < 0:
                    q = -q
                rot[b].append(q)
                if b == "hips":
                    tr.append(Nl[:3, 3].copy())
        t_all = add_accessor(times, "SCALAR", True)
        t_two = None
        samplers, channels = [], []

        def channel(node, pathname, values, kind):
            nonlocal t_two
            values = np.array(values)
            if np.abs(values - values[0]).max() < 1e-5:
                if t_two is None:
                    t_two = add_accessor(np.array([0.0, T]), "SCALAR", True)
                tin, values = t_two, values[[0, 0]]
            else:
                tin = t_all
            samplers.append({"input": tin, "output": add_accessor(values, kind), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": idx[node], "path": pathname}})
        for b in BONES[1:]:
            channel(b, "rotation", rot[b], "VEC4")
        channel("hips", "translation", tr, "VEC3")
        anims.append({"name": name, "samplers": samplers, "channels": channels})
    js["animations"] = anims
    for m in js.get("materials", []):
        nm = m.get("name")
        if nm in MATS:
            col = colors.get(nm, MATS[nm][0])
            m["pbrMetallicRoughness"] = {"baseColorFactor": [float(c) for c in col] + [1.0],
                                         "metallicFactor": 0.0, "roughnessFactor": MATS[nm][1]}
            m["doubleSided"] = False
            m.pop("extensions", None)
    js.pop("extensionsUsed", None) if not any("extensions" in m for m in js.get("materials", [])) else None
    js["asset"]["generator"] = "The Mall World people.py (Blender glTF exporter)"
    return glb_write(path, js, binb)


# ----------------------------------------------------------------------------
# one character, end to end
# ----------------------------------------------------------------------------
def build_character(mh, fc, name, spec, out_dir, preview=None, hook=None):
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ch = Character(mh, fc, name, spec)
    ch.make_top()
    ch.make_bottom()
    ch.finish_top()
    ch.make_shoes()
    ch.make_skin()
    ch.make_hair()
    ground = (ch.ground - ch.sole) * 0.1
    bare_arms = spec["top"]["sleeve"] < 1.2
    bare_legs = spec["bottom"]["cut"] < 1.5
    budget = {"skin": 2650 + (380 if bare_arms else 0) + (420 if bare_legs else 0),
              "top": 2600, "bottom": 2100, "hair": 1000 if max(ch.HAIR[spec["hair"]["style"]]["drop"]) == 0 else 1150}
    obs = []
    for k, pc in enumerate(ch.pieces):
        ob = piece_object(f"{name}_{pc.mat}_{k}", pc, ground)
        decimate(ob, 230 if pc.mat == "shoes" else budget[pc.mat])
        obs.append(ob)
    for m, col in spec["colors"].items():
        material(m, col)
    with bpy.context.temp_override(active_object=obs[0], selected_editable_objects=obs, selected_objects=obs,
                                   object=obs[0]):
        bpy.ops.object.join()
    mesh = obs[0]
    mesh.name = name + "_mesh"
    mesh.data.name = name + "_mesh"
    arm, heads = make_armature(name, ch, ground)
    sk = Skel(heads)
    mesh.parent = arm
    mod = mesh.modifiers.new("armature", "ARMATURE")
    mod.object = arm

    # ambient occlusion in the rest pose and standing with the arms down, averaged
    V, T, W = mesh_arrays(mesh)
    P = clip_idle(sk, 0.0)
    D, p = P.solve()
    Vi = lbs(V, W, sk, D, p)
    ao = 0.5 * (ambient_occlusion(V, T) + ambient_occlusion(Vi, T))
    # shoes: a darker sole line
    col = 0.30 + 0.70 * np.clip(ao, 0, 1) ** 1.25
    me = mesh.data
    ca = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    vals = np.ones((len(V), 4), np.float32)
    vals[:, :3] = col[:, None]
    ca.data.foreach_set("color", vals.ravel())
    me.color_attributes.active_color = ca
    me.update()

    # numbers the game needs
    T_walk = 1.1 if sk.sc > 0.85 else 0.95
    clip_T = {"walk": T_walk}
    w = walk_setup(sk, T_walk)
    Ps = clip_sit(sk, 0.0)
    D, p = Ps.solve()
    Vs = lbs(V, W, sk, D, p)
    fwd, hz = seat_dims(sk)
    under = (W[:, BI["hips"]] + W[:, BI["thigh_L"]] + W[:, BI["thigh_R"]] > 0.6) & (Vs[:, 1] > -0.75 * fwd) & \
        (Vs[:, 1] < 0.06) & (Vs[:, 2] < hz)
    seat = float(np.percentile(Vs[under, 2], 4)) if under.any() else hz - 0.09 * sk.sc
    info = dict(height=round(float(V[:, 2].max()), 3), walkSpeed=round(w["speed"], 3),
                seatHeight=round(seat, 3), tris=int(len(T)),
                standUpAdvance=round(stand_advance(sk), 3), tableHeight=round(table_h(sk) - 0.02 * sk.sc, 3),
                headHeight=round(float(sk.h["head"][2] + 0.09 * sk.sc), 3),
                clips={n: round(clip_T.get(n, c[1]), 3) for n, c in CLIPS.items()},
                loops={n: c[3] for n, c in CLIPS.items()},
                colors={m: [round(c, 3) for c in col_] for m, col_ in spec["colors"].items()})

    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    for o in bpy.context.scene.objects:
        o.select_set(o in (arm, mesh))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_skins=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_normals=True, export_texcoords=False, export_tangents=False,
                              export_materials="EXPORT", export_morph=False)
    size = inject(path, sk, spec["colors"], clip_T)
    info["bytes"] = size
    print(f"{name}: {info['tris']} tris, {size / 1024:.0f} KB, height {info['height']} m, "
          f"walk {info['walkSpeed']} m/s, seat {info['seatHeight']} m  ({time.time() - t0:.1f}s)")
    if preview:
        previews(name, arm, mesh, sk, info, preview)
    if hook:
        hook(name, arm, mesh, sk, info)
    return info


def previews(name, arm, mesh, sk, info, out):
    os.makedirs(out, exist_ok=True)
    cam = setup_render((480, 760), 28)
    H = info["height"]
    D = 4.3 * H / 1.75

    def pose(clip, t):
        P = clip_pose(sk, clip, t, info["clips"][clip])
        apply_pose(arm, P)

    pose("idle", 0.0)
    shoot(cam, f"{out}/{name}_idle_front.png", (0, -D, H * 0.55), (0, 0, H * 0.5), 70)
    shoot(cam, f"{out}/{name}_idle_34.png", (D * 0.62, -D * 0.78, H * 0.6), (0, 0, H * 0.5), 70)
    shoot(cam, f"{out}/{name}_idle_side.png", (D, 0, H * 0.55), (0, 0, H * 0.5), 70)
    shoot(cam, f"{out}/{name}_idle_back.png", (-D * 0.5, D * 0.87, H * 0.6), (0, 0, H * 0.5), 70)
    shoot(cam, f"{out}/{name}_head.png", (0.55 * H / 1.75, -0.95 * H / 1.75, H - 0.04), (0, 0, H - 0.13), 70,
          (520, 600))
    pose("walk", 0.03 * info["clips"]["walk"])
    shoot(cam, f"{out}/{name}_walk_side.png", (D, 0, H * 0.55), (0, 0, H * 0.5), 70, (480, 760))
    pose("walk", 0.30 * info["clips"]["walk"])
    shoot(cam, f"{out}/{name}_walk_34.png", (D * 0.62, -D * 0.78, H * 0.6), (0, 0, H * 0.5), 70)
    pose("browse", 1.8)
    shoot(cam, f"{out}/{name}_browse.png", (D * 0.8, -D * 0.6, H * 0.6), (0, -0.1, H * 0.55), 70)
    fwd = info["standUpAdvance"]
    for clip, t in (("sit", 0.0), ("eat", 1.25), ("applaud", 0.0), ("drive", 0.5)):
        pose(clip, t)
        shoot(cam, f"{out}/{name}_{clip}.png", (D * 0.7, -D * 0.72, H * 0.52), (0, -fwd * 0.5, H * 0.36), 70)
    pose("sit", 0.0)
    shoot(cam, f"{out}/{name}_sit_side.png", (D, 0, H * 0.45), (0, -fwd * 0.5, H * 0.36), 70)
    pose("stand_up", 0.55)
    shoot(cam, f"{out}/{name}_standup.png", (D, 0, H * 0.5), (0, -fwd * 0.5, H * 0.42), 70)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--mh", required=True, help="path to a checkout of makehumancommunity/makehuman")
    ap.add_argument("--out", default=os.path.join(HERE, "..", "assets", "people"))
    ap.add_argument("--only", default="", help="comma separated character names")
    ap.add_argument("--preview", default="", help="directory for Cycles preview stills")
    argv = sys.argv[1:]
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    a = ap.parse_args(argv)
    out = os.path.abspath(a.out)
    mh = MH(a.mh)
    fc = FaceCut(mh)
    names = [n for n in a.only.split(",") if n] or list(CHARS)
    jpath = os.path.join(out, "people.json")
    info = json.load(open(jpath)) if (a.only and os.path.exists(jpath)) else {}
    for n in names:
        info[n] = build_character(mh, fc, n, CHARS[n], out, a.preview or None)
    info = {n: info[n] for n in CHARS if n in info}
    with open(jpath, "w") as f:
        json.dump(info, f, indent=1)
    print("wrote", jpath)


if __name__ == "__main__":
    main()
