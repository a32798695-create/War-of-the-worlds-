"""Fewer triangles with Blender's collapse decimator, keeping uvs, weights and marked places."""
import bpy
import numpy as np


def _clear():
    for block in (bpy.data.objects, bpy.data.meshes):
        for item in list(block):
            block.remove(item)


def reduce(verts, tris, uvs, tri_uvs, weights, target, keep=None, extras=None, strength=1.0):
    """Return (verts, tris, corner_uvs (n,3,2), weights, extras) with about `target` triangles.

    keep: per vertex 0..1, higher keeps more detail; strength: how much that counts. extras: (n, k) more numbers per vertex to carry along.
    """
    _clear()
    mesh = bpy.data.meshes.new("part")
    mesh.vertices.add(len(verts))
    mesh.vertices.foreach_set("co", np.asarray(verts, np.float32).ravel())
    mesh.loops.add(len(tris) * 3)
    mesh.loops.foreach_set("vertex_index", np.asarray(tris, np.int32).ravel())
    mesh.polygons.add(len(tris))
    mesh.polygons.foreach_set("loop_start", np.arange(0, len(tris) * 3, 3, dtype=np.int32))
    mesh.polygons.foreach_set("use_smooth", np.ones(len(tris), bool))
    layer = mesh.uv_layers.new(name="uv")
    layer.uv.foreach_set("vector", np.asarray(uvs[tri_uvs], np.float32).ravel())
    channels = weights if extras is None else np.concatenate([weights, extras], 1)
    for k in range(channels.shape[1]):
        a = mesh.attributes.new("c%d" % k, "FLOAT", "POINT")
        a.data.foreach_set("value", channels[:, k].astype(np.float32))
    mesh.update()
    mesh.validate(clean_customdata=False)
    item = bpy.data.objects.new("part", mesh)
    bpy.context.scene.collection.objects.link(item)
    if keep is not None:
        group = item.vertex_groups.new(name="keep")
        # At 1 a point is never given up; only the finest level can afford that.
        levels = np.round(np.clip(keep, 0, 1 if strength >= 1 else 0.9) * 20).astype(int)
        for value in np.unique(levels):
            group.add(np.where(levels == value)[0].tolist(), float(value) / 20.0, "REPLACE")
    if target < len(tris):
        modifier = item.modifiers.new("less", "DECIMATE")
        modifier.ratio = target / len(tris)
        modifier.use_collapse_triangulate = True
        if keep is not None:
            modifier.vertex_group = "keep"
            modifier.invert_vertex_group = True
            modifier.vertex_group_factor = strength
    graph = bpy.context.evaluated_depsgraph_get()
    result = item.evaluated_get(graph).to_mesh()
    result.calc_loop_triangles()
    n, m = len(result.vertices), len(result.loop_triangles)
    v = np.empty(n * 3, np.float32)
    result.vertices.foreach_get("co", v)
    t, loops = np.empty(m * 3, np.int32), np.empty(m * 3, np.int32)
    result.loop_triangles.foreach_get("vertices", t)
    result.loop_triangles.foreach_get("loops", loops)
    uv = np.empty(len(result.loops) * 2, np.float32)
    result.uv_layers["uv"].uv.foreach_get("vector", uv)
    out = np.empty((n, channels.shape[1]), np.float32)
    for k in range(channels.shape[1]):
        column = np.empty(n, np.float32)
        result.attributes["c%d" % k].data.foreach_get("value", column)
        out[:, k] = column
    w = np.maximum(out[:, :weights.shape[1]], 0.0)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    return v.reshape(-1, 3).astype(np.float64), t.reshape(-1, 3).astype(np.int64), uv.reshape(-1, 2)[loops].reshape(-1, 3, 2), w, out[:, weights.shape[1]:]
