"""Minimal binary glTF writer: parentless joints, several skins and meshes."""
import json
import struct

import numpy as np

FLOAT, I16, U8, U16, U32 = 5126, 5122, 5121, 5123, 5125
# Extra channels travel as 16-bit fractions; harrow_hull.gdshader undoes this.
EXTRA_SCALE = np.array([64.0, 64.0, 128.0, 128.0, 128.0, 1.0])
EXTRA_BIAS = np.array([1.0, 1.0, 64.0, 64.0, 64.0, 0.0])


class Glb:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accessors = [], []

    def add(self, a, kind, ctype, target=None, minmax=False, normalized=False):
        a = np.ascontiguousarray(a)
        while len(self.bin) % 4:
            self.bin.append(0)
        view = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": a.nbytes}
        if target:
            view["target"] = target
        width = {"VEC2": 2, "VEC3": 3, "VEC4": 4}.get(kind, 0) * a.itemsize
        if target == 34962 and width != a.itemsize * a.shape[1]:
            view["byteStride"] = a.itemsize * a.shape[1]  # padded rows
        self.bin += a.tobytes()
        self.views.append(view)
        acc = {"bufferView": len(self.views) - 1, "componentType": ctype, "count": len(a), "type": kind}
        if kind == "SCALAR":
            acc["count"] = a.size
        if minmax:
            acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
        if normalized:
            acc["normalized"] = True
        self.accessors.append(acc)
        return len(self.accessors) - 1


def write(path, joints, skins, meshes, nodes_in, material="Harrow"):
    """joints: [(name, origin xyz, yaw)] in rig space.
    skins: {name: [(joint name, bind origin)]}, bind origin in mesh space.
    meshes: {name: arrays} with pos, nrm, tan (n,4), uv, uv2, color (n,4),
    extra (n,6), ja, jb, wb, idx. nodes_in: [(node name, mesh name, skin name)]."""
    g = Glb()
    f32 = lambda a: np.asarray(a, np.float32)
    nodes = [{"name": "Rig", "children": list(range(1, len(joints) + 1))}]
    index = {}
    for name, o, yaw in joints:
        index[name] = len(nodes)
        nodes.append({"name": name, "translation": [float(v) for v in o], "rotation": [0.0, float(np.sin(yaw / 2)), 0.0, float(np.cos(yaw / 2))]})
    out_skins, skin_id = [], {}
    for name, binds in skins.items():
        inv = np.tile(np.eye(4), (len(binds), 1, 1))
        inv[:, 3, :3] = -np.array([b[1] for b in binds])  # column-major translation
        skin_id[name] = len(out_skins)
        out_skins.append({"name": name, "joints": [index[b[0]] for b in binds], "inverseBindMatrices": g.add(f32(inv.reshape(-1, 16)), "MAT4", FLOAT)})
    out_meshes, mesh_id = [], {}
    for name, m in meshes.items():
        n = len(m["pos"])
        j = np.zeros((n, 4), np.uint8)
        j[:, 0], j[:, 1] = m["ja"], np.where(m["wb"] > 0, m["jb"], 0)
        w = np.zeros((n, 4), np.uint8)
        w[:, 1] = np.round(m["wb"] * 255)
        w[:, 0] = 255 - w[:, 1]
        attr = {
            "POSITION": g.add(f32(m["pos"]), "VEC3", FLOAT, 34962, True),
            "NORMAL": g.add(np.pad(np.round(m["nrm"] * 32767), ((0, 0), (0, 1))).astype(np.int16), "VEC3", I16, 34962, normalized=True),
            "TANGENT": g.add(np.round(m["tan"] * 32767).astype(np.int16), "VEC4", I16, 34962, normalized=True),
            "TEXCOORD_0": g.add(f32(m["uv"]), "VEC2", FLOAT, 34962),
            "TEXCOORD_1": g.add(np.round(np.clip(m["uv2"], 0, 1) * 65535).astype(np.uint16), "VEC2", U16, 34962, normalized=True),
            "COLOR_0": g.add(np.round(np.clip(m["color"], 0, 1) * 255).astype(np.uint8), "VEC4", U8, 34962, normalized=True),
            "JOINTS_0": g.add(j, "VEC4", U8, 34962),
            "WEIGHTS_0": g.add(w, "VEC4", U8, 34962, normalized=True),
        }
        extra = np.round(np.clip((m["extra"] + EXTRA_BIAS) / EXTRA_SCALE, 0, 1) * 65535).astype(np.uint16)
        for i in range(3):  # sets 2..4 arrive in Godot as CUSTOM0.xy, .zw, CUSTOM1.xy
            attr["TEXCOORD_%d" % (i + 2)] = g.add(extra[:, i * 2:i * 2 + 2], "VEC2", U16, 34962, normalized=True)
        idx = m["idx"].ravel()
        idx = g.add(idx.astype(np.uint32), "SCALAR", U32, 34963) if n > 65535 else g.add(idx.astype(np.uint16), "SCALAR", U16, 34963)
        mesh_id[name] = len(out_meshes)
        out_meshes.append({"name": name, "primitives": [{"attributes": attr, "indices": idx, "material": 0}]})
    for name, mesh, skin in nodes_in:
        nodes.append({"name": name, "mesh": mesh_id[mesh], "skin": skin_id[skin]})
    doc = {
        "asset": {"version": "2.0", "generator": "Hollow Ground tools/tripod"},
        "extensionsUsed": ["KHR_mesh_quantization"],
        "scene": 0, "scenes": [{"nodes": [0] + list(range(len(joints) + 1, len(nodes)))}],
        "nodes": nodes, "meshes": out_meshes, "skins": out_skins, "materials": [{"name": material}],
        "accessors": g.accessors, "bufferViews": g.views, "buffers": [{"byteLength": len(g.bin)}],
    }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(g.bin) % 4:
        g.bin.append(0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(g.bin)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(g.bin), 0x004E4942) + bytes(g.bin))
