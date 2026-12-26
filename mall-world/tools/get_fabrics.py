#!/usr/bin/env python3
"""Fetch the photographed cloth and leather the people in the office wear, from Poly Haven (CC0), at 1K,
into assets/people/fabric.   python3 tools/get_fabrics.py"""
import json, os, urllib.request

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "people", "fabric")
FABRICS = ["wool_boucle", "poly_wool_herringbone", "cotton_jersey", "brown_leather"]


def fetch(url, path=None):
    req = urllib.request.Request(url, headers={"User-Agent": "mall-world-build"})
    data = urllib.request.urlopen(req, timeout=120).read()
    if path:
        open(path, "wb").write(data)
    return data


os.makedirs(OUT, exist_ok=True)
for name in FABRICS:
    files = json.loads(fetch("https://api.polyhaven.com/files/" + name))
    for key, alts in (("diff", ("Diffuse", "diff", "coll1")), ("nor", ("nor_gl",)), ("rough", ("Rough", "rough"))):
        for a in alts:
            if a in files and "1k" in files[a]:
                path = os.path.join(OUT, "%s_%s.jpg" % (name, key))
                if not os.path.exists(path):
                    fetch(files[a]["1k"]["jpg"]["url"], path)
                break
    print("got", name, flush=True)
