"""Writes the grass clump meshes as OBJ files (same generator as GrassController.buildVariant).
Usage: python3 export_clumps.py OUT_DIR"""
import json, math, random, sys

BLADES = (22, 30); SPREAD = 0.85; HEIGHT = (1.9, 2.9); WIDTH = (0.09, 0.15); LEAN = 0.35; SEG = 2; STYLES = 4

def norm(v):
    l = math.sqrt(sum(c * c for c in v)) or 1
    return tuple(c / l for c in v)

def clump(rng):
    V, VT, VN, F = [], [], [], []
    mn, mx = [1e9] * 3, [-1e9] * 3
    for _ in range(rng.randint(*BLADES)):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random()) * SPREAD
        root = (math.cos(a) * r, 0.0, math.sin(a) * r)
        outward = norm((root[0], 0, root[2])) if r > 0.05 else (math.cos(a), 0, math.sin(a))
        h = rng.uniform(*HEIGHT); w = rng.uniform(*WIDTH); lean = LEAN * rng.uniform(0.4, 1.3)
        la = rng.uniform(0, 2 * math.pi)
        outward = norm((outward[0] * 0.4 + math.cos(la) * 0.6, 0, outward[2] * 0.4 + math.sin(la) * 0.6))
        face = rng.uniform(0, math.pi); side = (math.cos(face), 0, math.sin(face))
        col = rng.randrange(STYLES); u0, u1 = (col + 0.06) / STYLES, (col + 0.94) / STYLES
        left, right = [], []
        for s in range(SEG + 1):
            t = s / SEG
            c = tuple(root[i] + (h * t if i == 1 else 0) + outward[i] * lean * t * t for i in range(3))
            half = w * 0.5 * (1 - t) ** 0.8
            left.append(tuple(c[i] - side[i] * half for i in range(3)))
            right.append(tuple(c[i] + side[i] * half for i in range(3)))
            for p in (left[-1], right[-1]):
                for i in range(3): mn[i] = min(mn[i], p[i]); mx[i] = max(mx[i], p[i])
        for flip in (False, True):
            n = norm(tuple((0.8 if i == 1 else 0) + outward[i] * (-0.35 if flip else 0.35) for i in range(3)))
            VN.append(n); ni = len(VN)
            vl, vr, tl, tr = [], [], [], []
            for s in range(SEG + 1):
                t = s / SEG
                V.append(left[s]); vl.append(len(V))
                VT.append(((u0 + u1) / 2 if s == SEG else u0, t)); tl.append(len(VT))
                if s == SEG:
                    vr.append(vl[-1]); tr.append(tl[-1])
                else:
                    V.append(right[s]); vr.append(len(V))
                    VT.append((u1, t)); tr.append(len(VT))
            def tri(a, b, c):
                if flip: b, c = c, b
                F.append((a, b, c, ni))
            for s in range(SEG):
                if s + 1 == SEG:
                    tri((vl[s], tl[s]), (vr[s], tr[s]), (vl[s + 1], tl[s + 1]))
                else:
                    tri((vl[s], tl[s]), (vr[s], tr[s]), (vr[s + 1], tr[s + 1]))
                    tri((vl[s], tl[s]), (vr[s + 1], tr[s + 1]), (vl[s + 1], tl[s + 1]))
    lines = ["# grass clump"]
    lines += ["v %.5f %.5f %.5f" % p for p in V]
    lines += ["vt %.5f %.5f" % p for p in VT]
    lines += ["vn %.5f %.5f %.5f" % p for p in VN]
    lines += ["f %d/%d/%d %d/%d/%d %d/%d/%d" % (a[0], a[1], n, b[0], b[1], n, c[0], c[1], n) for a, b, c, n in F]
    center = [(mn[i] + mx[i]) / 2 for i in range(3)]
    return "\n".join(lines) + "\n", center, len(F)

if __name__ == "__main__":
    out = sys.argv[1]
    rng = random.Random(7)
    meta = []
    for k in range(1, 7):
        text, center, tris = clump(rng)
        open(f"{out}/GrassClump_{k}.obj", "w").write(text)
        meta.append({"File": f"GrassClump_{k}.obj", "Offset": center, "Triangles": tris})
    open(f"{out}/offsets.json", "w").write(json.dumps(meta, indent=1))
    print(json.dumps(meta))
