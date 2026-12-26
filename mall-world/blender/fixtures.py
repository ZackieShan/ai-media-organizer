# List the light fixtures in the build (connected pieces of the emissive meshes), for the native version's real-time lights.
import json, struct, sys, collections
import numpy as np
path = sys.argv[1]
d = open(path, 'rb').read()
clen, _ = struct.unpack_from('<II', d, 12)
g = json.loads(d[20:20 + clen]); bstart = 20 + clen + 8
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def acc(i):
    a = g['accessors'][i]; bv = g['bufferViews'][a['bufferView']]
    off = bstart + bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    n = NC[a['type']]
    return np.frombuffer(d, CT[a['componentType']], a['count'] * n, off).reshape(-1, n)
out = {}
stats = collections.Counter()
for node in g['nodes']:
    name = node['name']
    if not name.endswith('__emit'): continue
    zone = name[:-6]
    mesh = g['meshes'][node['mesh']]
    lights = []
    for p in mesh['primitives']:
        mat = g['materials'][p['material']]
        mname = mat['name']
        P = acc(p['attributes']['POSITION']).astype(np.float64); I = acc(p['indices']).reshape(-1, 3).astype(np.int64)
        # weld by position, then connected components
        key = np.round(P * 1000).astype(np.int64)
        _, inv = np.unique(key, axis=0, return_inverse=True)
        inv = inv.ravel()
        parent = np.arange(inv.max() + 1)
        def find(x):
            while parent[x] != x:
                parent[x] = parent[parent[x]]; x = parent[x]
            return x
        for t in I:
            a, b, c = find(inv[t[0]]), find(inv[t[1]]), find(inv[t[2]])
            parent[b] = a; parent[c] = a
        comp = np.array([find(inv[t[0]]) for t in I])
        e = mat.get('emissiveFactor', [0, 0, 0]); s = mat.get('extensions', {}).get('KHR_materials_emissive_strength', {}).get('emissiveStrength', 1.0)
        for cid in np.unique(comp):
            T = I[comp == cid]
            a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
            n = np.cross(b - a, c - a); ar = np.linalg.norm(n, axis=1) / 2
            cen = ((a + b + c) / 3 * ar[:, None]).sum(0) / max(ar.sum(), 1e-9)
            pts = P[np.unique(T)]
            lo, hi = pts.min(0), pts.max(0)
            # the face that shows: the biggest one by area-weighted normal direction
            nn = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
            # dominant axis by area
            best = None
            for ax in range(3):
                for sg in (-1, 1):
                    m = (nn[:, ax] * sg) > 0.9
                    A = ar[m].sum()
                    if best is None or A > best[0]: best = (A, ax, sg)
            A, ax, sg = best
            nrm = [0, 0, 0]; nrm[ax] = sg
            lights.append({'m': mname, 'p': [round(float(v), 3) for v in cen], 'lo': [round(float(v), 3) for v in lo], 'hi': [round(float(v), 3) for v in hi],
                           'a': round(float(A), 4), 'n': nrm, 'c': [round(float(v), 3) for v in e], 's': round(float(s), 2), 'tex': 'emissiveTexture' in mat})
            stats[(zone, mname)] += 1
    out[zone] = lights
json.dump(out, open(sys.argv[2], 'w'), separators=(',', ':'))
tot = 0
for (z, m), c in sorted(stats.items()):
    ls = [l for l in out[z] if l['m'] == m]
    print('%-10s %-16s n=%3d  area %.2f..%.2f  n %s  y %.2f..%.2f' % (z, m, c, min(l['a'] for l in ls), max(l['a'] for l in ls), ls[0]['n'], min(l['p'][1] for l in ls), max(l['p'][1] for l in ls)))
    tot += c
print('total', tot)
