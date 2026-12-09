"""Writes the grass clump OBJs (from export_clumps.py) as GLB files for Open Cloud upload.
Usage: python3 export_glb.py DIR  (reads GrassClump_k.obj, writes GrassClump_k.glb)"""
import json, struct, sys, glob, os

def load_obj(path):
    V, VT, VN, out_pos, out_nrm, out_uv, idx, cache = [], [], [], [], [], [], [], {}
    for line in open(path):
        p = line.split()
        if not p: continue
        if p[0] == "v": V.append(tuple(map(float, p[1:4])))
        elif p[0] == "vt": VT.append(tuple(map(float, p[1:3])))
        elif p[0] == "vn": VN.append(tuple(map(float, p[1:4])))
        elif p[0] == "f":
            for c in p[1:4]:
                if c not in cache:
                    a, b, n = (int(x) - 1 for x in c.split("/"))
                    cache[c] = len(out_pos)
                    out_pos.append(V[a]); out_nrm.append(VN[n])
                    u, v = VT[b]; out_uv.append((u, 1 - v))  # glTF UV origin is top-left
                idx.append(cache[c])
    return out_pos, out_nrm, out_uv, idx

def glb(pos, nrm, uv, idx):
    bp = b"".join(struct.pack("<3f", *p) for p in pos)
    bn = b"".join(struct.pack("<3f", *p) for p in nrm)
    bu = b"".join(struct.pack("<2f", *p) for p in uv)
    bi = b"".join(struct.pack("<I", i) for i in idx)
    blob = bp + bn + bu + bi
    o = [0, len(bp), len(bp) + len(bn), len(bp) + len(bn) + len(bu)]
    mn = [min(p[i] for p in pos) for i in range(3)]; mx = [max(p[i] for p in pos) for i in range(3)]
    n = len(pos)
    gltf = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": "GrassClump"}],
        "meshes": [{"name": "GrassClump", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(blob)}],
        "bufferViews": [
            {"buffer": 0, "byteOffset": o[0], "byteLength": len(bp), "target": 34962},
            {"buffer": 0, "byteOffset": o[1], "byteLength": len(bn), "target": 34962},
            {"buffer": 0, "byteOffset": o[2], "byteLength": len(bu), "target": 34962},
            {"buffer": 0, "byteOffset": o[3], "byteLength": len(bi), "target": 34963}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": n, "type": "VEC3", "min": mn, "max": mx},
            {"bufferView": 1, "componentType": 5126, "count": n, "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": n, "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": len(idx), "type": "SCALAR"}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    blob += b"\0" * ((4 - len(blob) % 4) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob
    return struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body

d = sys.argv[1]
for f in sorted(glob.glob(os.path.join(d, "GrassClump_*.obj"))):
    data = glb(*load_obj(f))
    open(f[:-4] + ".glb", "wb").write(data)
    print(os.path.basename(f), len(data))
