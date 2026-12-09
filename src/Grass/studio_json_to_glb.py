"""Writes GLB clump meshes from a JSON dump of the Studio clump generator
([{P, N, U, T, Offset}], UVs top-left origin, 0-based triangles).
Usage: python3 studio_json_to_glb.py DUMP.json OUT_DIR"""
import json, os, struct, sys

def glb(pos, nrm, uv, idx):
    parts = [b"".join(struct.pack("<3f", *p) for p in pos), b"".join(struct.pack("<3f", *p) for p in nrm),
             b"".join(struct.pack("<2f", *p) for p in uv), b"".join(struct.pack("<I", i) for i in idx)]
    offs, blob = [], b""
    for p in parts:
        offs.append(len(blob)); blob += p
    mn = [min(p[i] for p in pos) for i in range(3)]; mx = [max(p[i] for p in pos) for i in range(3)]
    n = len(pos)
    gltf = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": "GrassClump"}],
        "meshes": [{"name": "GrassClump", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(blob)}],
        "bufferViews": [{"buffer": 0, "byteOffset": o, "byteLength": len(p), "target": 34963 if k == 3 else 34962} for k, (o, p) in enumerate(zip(offs, parts))],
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

raw = json.load(open(sys.argv[1]))
if isinstance(raw, list) and raw and isinstance(raw[0], dict) and raw[0].get("type") == "text":
    raw = json.loads(raw[0]["text"])
out = sys.argv[2]; os.makedirs(out, exist_ok=True)
meta = []
for k, v in enumerate(raw, 1):
    data = glb(v["P"], v["N"], v["U"], [i for t in v["T"] for i in t])
    open(f"{out}/GrassClump_{k}.glb", "wb").write(data)
    ys = [p[1] for p in v["P"]]
    meta.append({"File": f"GrassClump_{k}.glb", "Offset": v["Offset"], "Triangles": len(v["T"]), "Height": max(ys) - min(ys), "Bytes": len(data)})
open(f"{out}/offsets.json", "w").write(json.dumps(meta, indent=1))
print(json.dumps(meta))
