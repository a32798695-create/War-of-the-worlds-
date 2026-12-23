"""Model the piece of valley behind the main menu.

  build_backdrop.py         writes scenes/ui/models/{field,roadside,house,tree_a,tree_b,tuft}.glb

Seen at dusk against the storm, so outlines matter more than surfaces: a farm
track, a fence, leaning wooden poles, a farmhouse, wind-shaped trees, hills.
Units are metres. +Y is forward here and becomes -Z in the engine.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_props as props  # noqa: E402

OUT = os.path.join(props.ROOT, "scenes/ui/models")


def lattice(seed, n=64):
    return np.random.default_rng(seed).random((n, n))


def noise(x, y, size, seed):
    """Smooth value noise, -1..1."""
    grid = lattice(seed)
    n = len(grid)
    u, v = np.asarray(x) / size, np.asarray(y) / size
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, g = u - i, v - j
    f, g = f * f * f * (f * (f * 6 - 15) + 10), g * g * g * (g * (g * 6 - 15) + 10)
    a = grid[j % n, i % n] * (1 - f) + grid[j % n, (i + 1) % n] * f
    b = grid[(j + 1) % n, i % n] * (1 - f) + grid[(j + 1) % n, (i + 1) % n] * f
    return (a * (1 - g) + b * g) * 2 - 1


def track_x(y):
    """Centre line of the farm track."""
    return -4.0 + 9.0 * np.sin(np.asarray(y) / 58.0 + 0.2) - np.asarray(y) * 0.10


def height(x, y):
    x, y = np.asarray(x, float), np.asarray(y, float)
    r = np.hypot(x, y)
    h = 1.5 * noise(x, y, 64, 1) + 0.45 * noise(x, y, 19, 2) + 0.10 * noise(x, y, 4.3, 3) + 0.035 * noise(x, y, 1.3, 4)
    # Hills close the valley at the sides and leave the middle open for the sky.
    bearing = np.arctan2(x, np.maximum(y, 1e-3))
    gap = 1 - np.exp(-(bearing / 0.42) ** 2) * 0.72
    ridge = 0.55 + 0.45 * noise(x, y, 620, 5) + 0.30 * noise(x, y, 240, 6) + 0.10 * noise(x, y, 80, 7)
    h += np.clip((r - 230) / 1500, 0, 1) ** 1.35 * 190 * ridge * gap
    h += np.clip((r - 1700) / 1800, 0, 1) * 170 * (0.6 + 0.4 * noise(x, y, 900, 8)) * gap
    away = np.abs(x - track_x(y))
    flat = np.exp(-(away / 3.4) ** 2)
    ruts = 0.10 * (np.exp(-((away - 0.78) / 0.26) ** 2)) * (r < 260)
    return h - flat * (0.10 * noise(x, y, 4.3, 3) + 0.06) - ruts


def grid_mesh(name, xs, ys, z, colors, material):
    """A mesh over rows of points; xs, ys, z are arrays of one shape."""
    rows, cols = xs.shape
    verts = np.stack([xs, ys, z], -1).reshape(-1, 3)
    i = np.arange(rows * cols).reshape(rows, cols)
    faces = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    me.loops.add(faces.size)
    me.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    me.polygons.add(len(faces))
    me.polygons.foreach_set("loop_start", np.arange(0, faces.size, 4, dtype=np.int32))
    me.update(calc_edges=True)
    layer = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", colors.reshape(-1, 4).astype(np.float32).ravel())
    me.color_attributes.active_color = layer
    me.materials.append(material)
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=bool))
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def field():
    """Ground in front of the camera, in rings that grow wider with distance. There
    is nothing behind it: a phone draws all of this in every picture."""
    props.reset()
    radii = np.concatenate([np.linspace(0.6, 9, 26), np.geomspace(9.35, 3600, 96)])
    # Most points where the ruts of the track run into the distance.
    t = np.linspace(-1, 1, 129)
    angles = math.radians(-3) + math.radians(74) * (0.28 * t + 0.72 * t ** 3)
    rr, aa = np.meshgrid(radii, angles, indexing="ij")
    x, y = np.sin(aa) * rr, np.cos(aa) * rr
    z = height(x, y)
    away = np.abs(x - track_x(y))
    bare = np.exp(-(np.abs(away - 0.78) / 0.42) ** 2) * (0.75 + 0.25 * noise(x, y, 1.9, 9)) * (rr < 420)
    crown = np.exp(-(away / 1.9) ** 4) * (rr < 420)
    colors = np.stack([np.clip(bare, 0, 1), np.clip(crown, 0, 1), 0.5 + 0.5 * noise(x, y, 38, 10), np.ones_like(x)], -1)
    grid_mesh("Field", x, y, z, colors, props.material("field", (0.10, 0.11, 0.05), 0.95, plain=True))
    props.export("field", OUT)


def tube(name, path, radii, mat, sides=8):
    """A tube along a path with its own radius at every point."""
    path = [Vector(p) for p in path]
    verts, faces = [], []
    up = Vector((0.13, 0.31, 0.94))
    for k, p in enumerate(path):
        ahead = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
        side = ahead.cross(up)
        side = (side if side.length > 0.05 else ahead.cross(Vector((1, 0, 0)))).normalized()
        other = ahead.cross(side)
        for i in range(sides):
            a = 2 * math.pi * i / sides
            verts.append(tuple(p + (side * math.cos(a) + other * math.sin(a)) * radii[k]))
    for k in range(len(path) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i))
    faces.append(tuple(range(sides)))
    faces.append(tuple(reversed(range((len(path) - 1) * sides, len(path) * sides))))
    return props.mesh(name, verts, faces, mat, 50)


def roadside():
    """Fence and poles along the track, wires hanging between the poles."""
    props.reset()
    rng = np.random.default_rng(31)
    wood = props.material("old_wood", (0.115, 0.098, 0.080), 0.88, 0, 0.6)
    metal = props.material("wire", (0.055, 0.052, 0.050), 0.82, 0.0, 0.2)
    glass = props.material("insulator", (0.10, 0.16, 0.14), 0.18, 0, 0.1)
    parts = []
    # Fence on the right of the track: split posts, every one a little different.
    posts = []
    y = -7.0
    while y < 120:
        x = float(track_x(y)) + 4.6 + rng.normal(0, 0.05)
        z = float(height(x, y))
        lean = Vector((rng.normal(0, 0.05), rng.normal(0, 0.05), 1)).normalized()
        tall = 1.22 + rng.normal(0, 0.05)
        path = [Vector((x, y, z - 0.25)) + lean * s for s in (0, 0.5, 1.0, tall + 0.22, tall + 0.25)]
        parts.append(tube("post", path, [0.062, 0.058, 0.054, 0.050, 0.030], wood, 7))
        posts.append((Vector((x, y, z)), lean))
        y += 2.9 + rng.normal(0, 0.12)
    for level in (0.34, 0.70, 1.06):
        line = []
        for k in range(len(posts) - 1):
            a, b = posts[k][0] + posts[k][1] * level, posts[k + 1][0] + posts[k + 1][1] * level
            for s in np.linspace(0, 1, 5)[:-1]:
                line.append(a.lerp(b, s) + Vector((-0.055, 0, -0.05 * 4 * s * (1 - s))))
        parts.append(tube("strand", line, [0.0045 + 0.00012 * i for i in range(len(line))], metal, 4))
    # Poles on the left, leaning the way the wind pushes.
    tops = []
    for k, y in enumerate([12.0, 47.0, 84.0, 123.0, 165.0, 211.0, 262.0]):
        x = float(track_x(y)) - 6.0
        z = float(height(x, y))
        lean = Vector((0.035 + rng.normal(0, 0.02), rng.normal(0, 0.025), 1)).normalized()
        foot = Vector((x, y, z - 0.8))
        path = [foot + lean * s for s in (0, 3, 6, 9.4)]
        parts.append(tube("pole", path, [0.17, 0.15, 0.13, 0.105], wood, 12))
        head = foot + lean * 8.75
        across = Vector((1, float(track_x(y + 1) - track_x(y - 1)) * -0.5, 0)).normalized()
        o = props.block("arm", (2.35, 0.10, 0.13), (0, 0, 0), wood, 0.012)
        o.matrix_world = (across.to_track_quat("X", "Z").to_matrix().to_4x4())
        o.location = head
        parts.append(o)
        hold = []
        for s in (-1.02, -0.42, 0.42, 1.02):
            at = head + across * s + Vector((0, 0, 0.065))
            parts.append(props.lathe("insulator", [(0.018, 0.0), (0.020, 0.05), (0.045, 0.06), (0.048, 0.09), (0.030, 0.12), (0.034, 0.15), (0.012, 0.17)], glass, 12, "z", tuple(at)))
            hold.append(at + Vector((0, 0, 0.13)))
        for s in (-1, 1):  # braces under the arm
            parts.append(tube("brace", [head + across * s * 0.62 + Vector((0, 0, -0.05)), head - lean * 0.72], [0.018, 0.018], metal, 6))
        tops.append(hold)
    for k in range(len(tops) - 1):
        for w in range(4):
            if k == 2 and w == 3:
                continue  # one wire is down between two poles
            a, b = tops[k][w], tops[k + 1][w]
            sag = 0.022 * (b - a).length * (1 + 0.15 * w)
            line = [a.lerp(b, s) + Vector((0, 0, -4 * sag * s * (1 - s))) for s in np.linspace(0, 1, 17)]
            # Slightly thicker with distance, or far wires would flicker away.
            thick = 0.010 + 0.004 * k
            parts.append(tube("wire", line, [thick] * len(line), metal, 4))
    props.finish(parts, "Roadside", 0.6)
    props.export("roadside", OUT)


def house():
    """A farmhouse with a barn, one light left burning."""
    props.reset()
    wall = props.material("render_wall", (0.33, 0.30, 0.25), 0.92, 0, 0.4)
    stone = props.material("house_stone", (0.20, 0.19, 0.17), 0.95, 0, 0.6)
    slate = props.material("slate", (0.075, 0.080, 0.088), 0.62, 0, 0.5)
    boards = props.material("boards", (0.13, 0.085, 0.060), 0.9, 0, 0.6)
    frame = props.material("frame", (0.42, 0.41, 0.37), 0.7, 0, 0.3)
    dark = props.material("pane", (0.012, 0.015, 0.018), 0.08, 0, 0.0, plain=True)
    lit = props.material("window_light", (0.9, 0.62, 0.28), 0.6, 0, 0, (1.0, 0.55, 0.20), plain=True)
    parts = []

    def gable(w, d, eaves, ridge, at, mat, roof, over=0.35):
        x, y = w / 2, d / 2
        ox, oy, oz = at
        # The field falls away under the long barn, so all walls go well into it.
        v = [(-x, -y, -1.8), (x, -y, -1.8), (x, y, -1.8), (-x, y, -1.8), (-x, -y, eaves), (x, -y, eaves), (x, y, eaves), (-x, y, eaves), (-x, 0, ridge), (x, 0, ridge)]
        f = [(0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 9, 5), (3, 0, 4, 8, 7)]
        parts.append(props.mesh("walls", [(a + ox, b + oy, c + oz) for a, b, c in v], f, mat, 20))
        slope = math.atan2(ridge - eaves, y)
        length = math.hypot(ridge - eaves, y) + over
        for s in (-1, 1):
            middle = (ox, oy + s * (y + over * math.cos(slope)) / 2, oz + (ridge + eaves - over * math.sin(slope)) / 2 + 0.07)
            parts.append(props.block("roof", (w + 0.7, length, 0.12), middle, roof, 0.02, (-s * slope, 0, 0), 1))
        parts.append(props.block("ridge", (w + 0.74, 0.26, 0.12), (ox, oy, oz + ridge + 0.13), roof, 0.04, segments=2))

    gable(11.5, 7.2, 5.1, 8.0, (0, 0, 0), wall, slate)
    gable(5.2, 5.0, 2.7, 4.5, (-8.0, 0.6, 0), stone, slate)
    gable(17.0, 9.0, 4.6, 8.6, (19.0, 6.0, 0), boards, slate, 0.5)
    parts.append(props.block("plinth", (11.7, 7.4, 2.2), (0, 0, -0.65), stone, 0.02))
    parts.append(props.block("footing", (17.2, 9.2, 2.3), (19.0, 6.0, -0.72), stone, 0.02))
    for x in (-4.6, 4.7):
        parts.append(props.block("stack", (0.95, 0.75, 2.6), (x, 0.1, 8.3), stone, 0.03))
        parts.append(props.block("cap", (1.15, 0.95, 0.14), (x, 0.1, 9.65), stone, 0.03))
        for s in (-0.22, 0.22):
            parts.append(props.lathe("pot", [(0.11, 9.7), (0.13, 9.9), (0.10, 10.2), (0.12, 10.25)], boards, 12, "z", (x + s, 0.1, 0)))
    for row, z in enumerate((1.55, 4.0)):
        for col, x in enumerate((-4.0, -1.35, 1.35, 4.0)):
            if row == 0 and col == 1:
                parts.append(props.block("door", (1.0, 0.09, 2.15), (x, -3.62, 1.2), boards, 0.012))
                parts.append(props.block("step", (1.5, 0.8, 0.22), (x, -4.0, 0.1), stone, 0.02))
                continue
            glow = lit if (row, col) == (0, 3) else dark
            parts.append(props.block("pane", (0.92, 0.03, 1.22), (x, -3.60, z), glow, 0))
            parts.append(props.block("sill", (1.22, 0.24, 0.09), (x, -3.70, z - 0.68), stone, 0.012))
            for dx, dz, w, h in ((-0.49, 0, 0.09, 1.34), (0.49, 0, 0.09, 1.34), (0, 0.65, 1.07, 0.09), (0, -0.62, 1.07, 0.07), (0, 0.04, 0.05, 1.26), (0, 0.04, 0.96, 0.05)):
                parts.append(props.block("bar", (w, 0.08, h), (x + dx, -3.65, z + dz), frame, 0.006, segments=1))
    for i in range(9):  # upright posts on the barn front, two pixels wide from the camera
        parts.append(props.block("post", (0.20, 0.08, 4.1), (11.0 + 2 * i, 1.46, 2.5), boards, 0))
    parts.append(props.block("barn_door", (3.8, 0.10, 3.7), (18.5, 1.42, 1.9), boards, 0.02))
    props.finish(parts, "House", 0.25)
    props.export("house", OUT)


def leaf_cluster_texture():
    """A spray of small leaves on a twig, drawn into one card."""
    n = 512
    rng = np.random.default_rng(5)
    yy, xx = np.mgrid[0:n, 0:n] / n
    color, alpha = np.zeros((n, n, 3)), np.zeros((n, n))
    for _ in range(150):
        t = rng.random()
        cx, cy = 0.5 + rng.normal(0, 0.05 + 0.17 * math.sin(math.pi * min(t + 0.12, 1))), 0.03 + t * 0.92
        a, l, w = rng.normal(0, 1.1) + math.pi / 2, rng.uniform(0.035, 0.062), rng.uniform(0.30, 0.42)
        u = (xx - cx) * math.cos(a) + (yy - cy) * math.sin(a)
        v = -(xx - cx) * math.sin(a) + (yy - cy) * math.cos(a)
        k = np.clip(u / l * 0.5 + 0.5, 0, 1)
        inside = (np.abs(v) < l * w * np.sin(np.pi * k) ** 0.8) & (k > 0) & (k < 1)
        rust = np.array([0.42, 0.20, 0.05]) if rng.random() < 0.45 else np.array([0.20, 0.21, 0.06])
        shade = rng.uniform(0.6, 1.1) * (1 - 0.35 * (np.abs(v) < l * 0.03))
        color[inside] = (rust * shade[..., None])[inside]
        alpha[inside] = 1
    twig = np.abs(xx - 0.5 - 0.02 * np.sin(yy * 9)) < 0.006 * (1.2 - yy)
    color[twig] = (0.09, 0.07, 0.05)
    alpha[twig] = 1
    image = bpy.data.images.new("spray", n, n, alpha=True)
    image.pixels.foreach_set(np.dstack([np.clip(color, 0, 1) ** (1 / 2.2), alpha]).astype(np.float32).ravel())
    image.pack()
    m = bpy.data.materials.new("spray")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.8
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = image
    m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    m.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    m.surface_render_method = "DITHERED"
    return m


def tree(name, seed, tall, leafy):
    """Grown by repeated forking; the crown is combed downwind."""
    props.reset()
    rng = np.random.default_rng(seed)
    bark = props.material("bark", (0.075, 0.062, 0.050), 0.95, 0, 0.6)
    spray = leaf_cluster_texture()
    limbs, ends = [], []

    def grow(start, heading, length, radius, depth):
        steps = 5 if depth < 2 else 3
        path, radii = [start], [radius]
        p, d = start.copy(), heading.copy()
        for k in range(steps):
            d = (d + Vector(rng.normal(0, 0.16, 3)) + Vector((0.055 * depth, 0, 0.05 if depth else 0.02))).normalized()
            p = p + d * length / steps
            path.append(p.copy())
            radii.append(radius * (1 - 0.42 * (k + 1) / steps))
        limbs.append((path, radii, 9 if depth == 0 else 6 if depth < 3 else 4))
        if depth >= 5 or radius < 0.012:
            ends.append((p, d))
            return
        for _ in range(int(rng.integers(2, 4)) + (1 if depth in (1, 2) else 0)):
            k = int(rng.integers(max(steps - 2, 1), steps + 1))
            turn = Vector(rng.normal(0, 1, 3)).cross(d).normalized()
            out = (d * math.cos(0.62) + turn * math.sin(0.62) * rng.uniform(0.7, 1.25)).normalized()
            grow(path[k], out, length * rng.uniform(0.58, 0.80), radii[k] * rng.uniform(0.55, 0.72), depth + 1)
        if depth > 1:
            ends.append((p, d))

    grow(Vector((0, 0, -0.3)), Vector((0.03, 0, 1)), tall * 0.34, tall * 0.021, 0)
    parts = [tube("limb", path, radii, bark, sides) for path, radii, sides in limbs]
    verts, faces, uvs = [], [], []
    for p, d in ends:
        if rng.random() > leafy:
            continue
        for _ in range(2):
            size = rng.uniform(0.75, 1.35) * tall / 15
            axis = (d + Vector(rng.normal(0, 0.5, 3))).normalized()
            side = axis.cross(Vector(rng.normal(0, 1, 3))).normalized() * size * 0.42
            base = len(verts)
            verts += [tuple(p - side), tuple(p + side), tuple(p + side + axis * size), tuple(p - side + axis * size)]
            faces.append((base, base + 1, base + 2, base + 3))
            uvs += [(0, 0), (1, 0), (1, 1), (0, 1)]
    wood = props.finish(parts, "Wood", 0.4)
    wood.data.name = "Wood"
    me = bpy.data.meshes.new("Leaves")
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.array(uvs, dtype=np.float32).ravel())
    me.materials.append(spray)
    # Point the shading outwards from the crown, so cards read as one mass.
    middle = Vector((0.4, 0, tall * 0.62))
    normals = [tuple(((Vector(v) - middle).normalized() + Vector((0, 0, 0.35))).normalized()) for v in verts]
    me.normals_split_custom_set_from_vertices(normals)
    bpy.context.collection.objects.link(bpy.data.objects.new("Leaves", me))
    props.export(name, OUT)


def tuft():
    """Clumps of long autumn grass; the field scatters thousands. The first two stand
    near the camera. The third is for the distance: few blades, wide enough to
    cover a pixel there."""
    props.reset()
    straw = props.material("straw", (0.24, 0.20, 0.09), 0.9, 0, 0, plain=True)
    for index in range(3):
        rng = np.random.default_rng(60 + index)
        far = index == 2
        rows = 2 if far else 3
        verts, faces, colors = [], [], []
        for _ in range(6 if far else 11):
            a, r = rng.uniform(0, 2 * math.pi), abs(rng.normal(0, 0.10))
            foot = Vector((math.cos(a) * r, math.sin(a) * r, -0.03))
            tall, bend = rng.uniform(0.32, 0.78), rng.uniform(0.10, 0.42)
            out = Vector((math.cos(a + rng.normal(0, 0.6)), math.sin(a + rng.normal(0, 0.6)), 0))
            side = out.cross(Vector((0, 0, 1))) * (rng.uniform(0.013, 0.021) if far else rng.uniform(0.0035, 0.0065))
            tint = rng.random()
            base = len(verts)
            for k in range(rows + 1):
                t = k / rows
                p = foot + Vector((0, 0, tall * (t - 0.16 * t * t))) + out * bend * t * t * tall
                w = (1 - t) ** 0.7
                if k < rows:
                    verts += [tuple(p - side * w), tuple(p + side * w)]
                    colors += [(t, tint, 0, 1)] * 2
                else:
                    verts.append(tuple(p))
                    colors.append((1, tint, 0, 1))
            for k in range(rows - 1):
                i = base + k * 2
                faces.append((i, i + 1, i + 3, i + 2))
            faces.append((base + rows * 2 - 2, base + rows * 2 - 1, base + rows * 2))
        me = bpy.data.meshes.new(f"Tuft{index}")
        me.from_pydata(verts, [], faces)
        layer = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", np.array(colors, dtype=np.float32).ravel())
        me.color_attributes.active_color = layer
        me.normals_split_custom_set_from_vertices([(0, 0, 1)] * len(verts))
        me.materials.append(straw)
        bpy.context.collection.objects.link(bpy.data.objects.new(f"Tuft{index}", me))
    props.export("tuft", OUT)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]
    jobs = {"field": field, "roadside": roadside, "house": house, "tree_a": lambda: tree("tree_a", 11, 15.0, 0.75),
            "tree_b": lambda: tree("tree_b", 23, 11.5, 0.30), "tuft": tuft}
    for name, job in jobs.items():
        if not wanted or name in wanted:
            job()
