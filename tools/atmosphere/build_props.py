"""Model the surveyor's equipment with Blender and export one GLB per item.

  build_props.py            writes scenes/player/models/*.glb

Everything is an invention for the fictional Corrow county survey: a rubber
armoured lamp, field glasses, a hand flare, a painted steel supply box and a
striped rod with a tremor gauge. Units are metres, -Z points away from the eye.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
OUT = os.path.join(ROOT, "scenes/player/models")
rng = np.random.default_rng(7)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATERIALS.clear()


MATERIALS = {}


def grime(name, base, rough, spread, seed):
    """Small tileable albedo and roughness maps with scuffs, so nothing is flat."""
    n = 256
    g = np.random.default_rng(seed)
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    def cloud(power):
        s = np.fft.fft2(g.normal(size=(n, n))) / np.maximum(np.hypot(fx, fy), 1 / n) ** power
        x = np.real(np.fft.ifft2(s))
        return (x - x.min()) / np.ptp(x)
    soft, fine = cloud(1.6), cloud(0.8)
    scratch = np.zeros((n, n))
    for _ in range(46):
        x, y, a, l = g.random() * n, g.random() * n, g.random() * math.pi, g.uniform(6, 60)
        for t in np.linspace(0, l, int(l * 2)):
            scratch[int(y + math.sin(a) * t) % n, int(x + math.cos(a) * t) % n] = g.uniform(0.3, 1)
    tone = 1 + spread * ((soft - 0.5) * 1.2 + (fine - 0.5) * 0.5)
    albedo = np.clip(np.array(base)[None, None, :] * tone[..., None] + scratch[..., None] * spread * 0.22, 0, 1)
    roughness = np.clip(rough + (soft - 0.5) * 0.28 + (fine - 0.5) * 0.16 - scratch * 0.18, 0.05, 1)
    images = []
    for kind, data in (("albedo", albedo ** (1 / 2.2)), ("rough", np.repeat(roughness[..., None], 3, 2))):
        # is_data and not a colour space set later: that would throw the pixels away and leave a mirror.
        image = bpy.data.images.new(f"{name}_{kind}", n, n, is_data=kind == "rough")
        image.pixels.foreach_set(np.dstack([data, np.ones((n, n))]).astype(np.float32).ravel())
        image.pack()
        images.append(image)
    return images


def material(name, base, rough=0.6, metal=0.0, spread=0.35, glow=None, alpha=1.0, plain=False):
    if name in MATERIALS:
        return MATERIALS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    b = nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*base, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if not plain:
        albedo, roughness = grime(name, base, rough, spread, sum(map(ord, name)))
        t = nodes.new("ShaderNodeTexImage"); t.image = albedo
        links.new(t.outputs["Color"], b.inputs["Base Color"])
        r = nodes.new("ShaderNodeTexImage"); r.image = roughness
        split = nodes.new("ShaderNodeSeparateColor")
        links.new(r.outputs["Color"], split.inputs["Color"])
        links.new(split.outputs["Green"], b.inputs["Roughness"])
    if glow:
        b.inputs["Emission Color"].default_value = (*glow, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
        m.surface_render_method = "BLENDED"
    MATERIALS[name] = m
    return m


def mesh(name, verts, faces, mat, smooth=40.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_auto_smooth(angle=math.radians(smooth))
    o.select_set(False)
    return o


def lathe(name, profile, mat, sides=28, axis="z", at=(0, 0, 0), closed=True):
    """Turn a list of (radius, position along the axis) into a solid."""
    verts, faces = [], []
    for r, z in profile:
        for i in range(sides):
            a = 2 * math.pi * i / sides
            verts.append((math.cos(a) * r, math.sin(a) * r, z))
    for j in range(len(profile) - 1):
        for i in range(sides):
            k = (i + 1) % sides
            faces.append((j * sides + i, j * sides + k, (j + 1) * sides + k, (j + 1) * sides + i))
    if closed:
        faces.append(tuple(range(sides)))
        faces.append(tuple(reversed(range((len(profile) - 1) * sides, len(profile) * sides))))
    turn = {"z": Matrix(), "y": Matrix.Rotation(-math.pi / 2, 4, "X"), "x": Matrix.Rotation(math.pi / 2, 4, "Y")}[axis]
    verts = [tuple(turn @ Vector(v) + Vector(at)) for v in verts]
    return mesh(name, verts, faces, mat)


def block(name, size, at, mat, bevel=0.004, turn=(0, 0, 0), segments=3):
    x, y, z = (s / 2 for s in size)
    verts = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    o = mesh(name, verts, faces, mat)
    if bevel:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments, mod.limit_method = bevel, segments, "NONE"
        o.modifiers.move(len(o.modifiers) - 1, 0)
    o.rotation_euler = turn
    o.location = at
    return o


def finish(objects, name, unwrap=1.0):
    """Join, apply, unwrap by box projection at an even density."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=0.25 / unwrap, correct_aspect=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.select_set(False)
    return o


def export(name, folder=OUT):
    path = os.path.join(folder, name + ".glb")
    # Modelled with Z up and the business end towards +Y, which glTF turns into -Z.
    # The mesh's own colours and nothing else: otherwise a white set comes first, and
    # the engine reads only the first.
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True, export_image_format="AUTO", export_tangents=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print(f"{name}: {tris} triangles, {os.path.getsize(path) // 1024} KB")


def rubber():
    return material("rubber", (0.035, 0.037, 0.040), 0.82, 0, 0.5)


def steel():
    return material("steel", (0.46, 0.46, 0.45), 0.38, 1.0, 0.4)


def lamp():
    reset()
    ochre = material("lamp_paint", (0.55, 0.27, 0.035), 0.5, 0, 0.35)
    parts = [
        lathe("body", [(0.0185, -0.105), (0.0205, -0.100), (0.0205, -0.088), (0.0178, -0.084), (0.0178, 0.050), (0.0205, 0.056), (0.0300, 0.082), (0.0312, 0.088), (0.0312, 0.116), (0.0290, 0.119), (0.0265, 0.119), (0.0262, 0.108)], ochre, 40, "y", closed=False),
        lathe("tail", [(0.004, -0.112), (0.0165, -0.111), (0.0190, -0.105), (0.0195, -0.098)], rubber(), 32, "y"),
        lathe("reflector", [(0.0262, 0.109), (0.021, 0.100), (0.012, 0.092), (0.005, 0.089)], material("mirror", (0.9, 0.9, 0.88), 0.12, 1.0, 0.02), 32, "y", closed=False),
        lathe("bulb", [(0.001, 0.0985), (0.0032, 0.0975), (0.0036, 0.094), (0.003, 0.089)], material("bulb", (1, 0.95, 0.85), 0.3, 0, 0.0, (1.0, 0.86, 0.62), plain=True), 14, "y"),
        lathe("glass", [(0.0264, 0.1125), (0.0264, 0.1135)], material("lens", (0.85, 0.92, 0.95), 0.05, 0, 0, None, 0.16, True), 32, "y"),
    ]
    for i in range(11):  # grip ribs
        y = -0.072 + i * 0.0105
        parts.append(lathe(f"rib{i}", [(0.0176, y - 0.0036), (0.0196, y - 0.0026), (0.0196, y + 0.0026), (0.0176, y + 0.0036)], rubber(), 32, "y", closed=False))
    for i in range(8):  # cooling fins round the head
        a = 2 * math.pi * i / 8
        parts.append(block(f"fin{i}", (0.0036, 0.020, 0.0040), (math.cos(a) * 0.0322, 0.101, math.sin(a) * 0.0322), rubber(), 0.0008, (0, -a, 0), 2))
    parts.append(block("switch", (0.010, 0.017, 0.004), (0, 0.045, 0.0195), rubber(), 0.0014))
    ring = lathe("ring", [(0.0085, -0.0012), (0.0098, 0), (0.0085, 0.0012), (0.0073, 0), (0.0085, -0.0012)], steel(), 22, "x", (0, -0.119, 0), False)
    parts.append(ring)
    finish(parts, "Lamp", 1.6)
    export("lamp")


def glasses():
    reset()
    skin = material("leatherette", (0.045, 0.047, 0.050), 0.72, 0, 0.6)
    paint = material("glasses_paint", (0.075, 0.085, 0.075), 0.45, 0.2, 0.4)
    parts = []
    for side in (-1, 1):
        x = side * 0.034
        parts += [
            lathe("barrel", [(0.0165, -0.050), (0.0185, -0.047), (0.0185, -0.032), (0.0150, -0.030), (0.0170, -0.014), (0.0235, 0.006), (0.0235, 0.040), (0.0262, 0.046), (0.0262, 0.066), (0.0245, 0.068), (0.0230, 0.066), (0.0228, 0.052)], paint, 34, "y", (x, 0, 0), False),
            lathe("wrap", [(0.0232, 0.007), (0.0243, 0.009), (0.0243, 0.037), (0.0232, 0.039)], skin, 34, "y", (x, 0, 0), False),
            lathe("cup", [(0.0125, -0.053), (0.0190, -0.054), (0.0200, -0.049), (0.0190, -0.040)], rubber(), 30, "y", (x, 0, 0), False),
            lathe("front", [(0.0001, 0.0535), (0.0130, 0.0528), (0.0229, 0.0510)], material("coated", (0.10, 0.045, 0.12), 0.04, 0.6, 0.0, plain=True), 30, "y", (x, 0, 0), False),
            lathe("back", [(0.0001, -0.0475), (0.0128, -0.0480)], material("coated", (0.10, 0.045, 0.12), 0.04, 0.6, 0.0, plain=True), 26, "y", (x, 0, 0), False),
        ]
    parts += [block("bridge", (0.044, 0.030, 0.012), (0, 0.016, 0.004), paint, 0.003), lathe("hinge", [(0.0062, -0.016), (0.0072, -0.014), (0.0072, 0.040), (0.0062, 0.042)], paint, 22, "y"),
              lathe("focus", [(0.0090, -0.014), (0.0098, -0.012), (0.0098, 0.002), (0.0090, 0.004)], rubber(), 26, "y")]
    finish(parts, "Glasses", 1.6)
    export("glasses")


def flare():
    reset()
    card = material("flare_card", (0.42, 0.045, 0.025), 0.75, 0, 0.35)
    parts = [
        lathe("tube", [(0.0118, -0.105), (0.0125, -0.103), (0.0125, 0.070), (0.0118, 0.072)], card, 24, "y"),
        lathe("band", [(0.0127, -0.030), (0.0129, -0.029), (0.0129, 0.004), (0.0127, 0.005)], material("flare_label", (0.62, 0.58, 0.48), 0.8, 0, 0.3), 24, "y", closed=False),
        lathe("cap", [(0.0128, 0.070), (0.0134, 0.071), (0.0134, 0.083), (0.0110, 0.085)], steel(), 24, "y"),
        lathe("grip", [(0.0131, -0.106), (0.0138, -0.104), (0.0138, -0.072), (0.0131, -0.070)], rubber(), 24, "y"),
    ]
    finish(parts, "Flare", 1.4)
    export("flare")


def supply_box():
    reset()
    paint = material("box_paint", (0.23, 0.020, 0.013), 0.55, 0.0, 0.45)
    pale = material("box_white", (0.62, 0.60, 0.54), 0.6, 0.0, 0.4)
    w, d, h = 0.62, 0.40, 0.30
    body = [block("floor", (w, d, 0.012), (0, 0, 0.026), paint, 0.003)]
    for s in (-1, 1):
        body += [block("side", (0.010, d, h), (s * (w / 2 - 0.005), 0, 0.02 + h / 2), paint, 0.003),
                 block("wall", (w, 0.010, h), (0, s * (d / 2 - 0.005), 0.02 + h / 2), paint, 0.003),
                 block("foot", (0.05, d * 0.94, 0.022), (s * 0.23, 0, 0.011), rubber(), 0.004),
                 block("plate", (0.006, 0.12, 0.05), (s * (w / 2 + 0.002), 0, 0.22), steel(), 0.002)]
        handle = lathe("handle", [(0.045, -0.006), (0.051, 0), (0.045, 0.006), (0.039, 0), (0.045, -0.006)], steel(), 24, "x", (s * (w / 2 + 0.012), 0, 0.195), False)
        body.append(handle)
        for x in (-0.22, 0.22):  # pressed ribs front and back
            body.append(block("rib", (0.030, 0.008, h * 0.82), (x, s * (d / 2 + 0.002), 0.02 + h / 2), paint, 0.003))
    body.append(block("stripe", (0.26, 0.004, 0.10), (0, -(d / 2 + 0.0012), 0.185), pale, 0.001))
    # The county survey's mark: five strokes of a tremor.
    for i, tall in enumerate((0.022, 0.048, 0.078, 0.040, 0.026)):
        body.append(block(f"stroke{i}", (0.012, 0.004, tall), (-0.048 + i * 0.024, -(d / 2 + 0.0036), 0.185), paint, 0.0008))
    for x in (-0.15, 0.15):
        body.append(block("latch", (0.034, 0.012, 0.060), (x, -(d / 2 + 0.007), 0.300), steel(), 0.003))
    # Contents, seen when the lid is up.
    body.append(block("tray", (w - 0.05, d - 0.05, 0.010), (0, 0, 0.19), rubber(), 0.002))
    for i in range(5):
        body.append(lathe("stick", [(0.0125, -0.09), (0.0125, 0.09)], material("flare_card", (0.42, 0.045, 0.025), 0.75, 0, 0.35), 18, "y", (-0.23 + i * 0.030, 0.0, 0.208)))
    for i in range(2):
        body.append(lathe("bottle", [(0.030, 0.0), (0.033, 0.004), (0.033, 0.15), (0.014, 0.176), (0.014, 0.198), (0.012, 0.200)], material("bottle", (0.30, 0.42, 0.46), 0.25, 0, 0.15), 22, "y", (0.12 + i * 0.085, -0.10, 0.228)))
    finish(body, "Box", 0.5)
    lid = [block("top", (w + 0.010, d + 0.010, 0.012), (0, -(d / 2), 0.050), paint, 0.004)]
    for s in (-1, 1):
        lid += [block("rim", (0.010, d + 0.010, 0.050), (s * (w / 2), -(d / 2), 0.026), paint, 0.003), block("rim2", (w + 0.010, 0.010, 0.050), (0, -(d / 2) + s * (d / 2), 0.026), paint, 0.003)]
    lid.append(block("panel", (0.30, 0.20, 0.004), (0, -(d / 2), 0.0572), pale, 0.0012))
    for i, tall in enumerate((0.036, 0.080, 0.132, 0.066, 0.044)):
        lid.append(block(f"mark{i}", (0.020, tall, 0.003), (-0.080 + i * 0.040, -(d / 2), 0.0600), paint, 0.0006))
    o = finish(lid, "Lid", 0.5)
    o.location = (0, d / 2, 0.02 + h)
    export("supply_box")


def gauge():
    """A ranging rod driven into the turf, carrying a small seismograph drum."""
    reset()
    red = material("rod_red", (0.52, 0.05, 0.03), 0.5, 0, 0.35)
    white = material("rod_white", (0.66, 0.65, 0.60), 0.55, 0, 0.35)
    parts = [lathe("spike", [(0.0015, -0.16), (0.012, -0.02), (0.015, 0.0)], steel(), 18, "z")]
    for i in range(8):
        parts.append(lathe(f"band{i}", [(0.0158, i * 0.22), (0.0158, (i + 1) * 0.22)], red if i % 2 else white, 20, "z"))
    parts.append(lathe("cap", [(0.0175, 1.755), (0.0185, 1.760), (0.0185, 1.782), (0.010, 1.795)], steel(), 20, "z"))
    parts += [block("clamp", (0.070, 0.060, 0.070), (0, 0, 1.12), steel(), 0.006),
              block("case", (0.24, 0.13, 0.20), (0, -0.095, 1.12), material("gauge_case", (0.16, 0.21, 0.17), 0.55, 0.1, 0.4), 0.014),
              block("bezel", (0.190, 0.010, 0.120), (0, -0.162, 1.135), rubber(), 0.004),
              block("window", (0.168, 0.004, 0.098), (0, -0.1665, 1.135), material("paper", (0.72, 0.68, 0.55), 0.8, 0, 0.1), 0.001),
              block("label", (0.110, 0.003, 0.020), (0, -0.161, 1.045), white, 0.0006),
              lathe("drum", [(0.018, -0.080), (0.018, 0.080)], material("paper", (0.72, 0.68, 0.55), 0.8, 0, 0.1), 20, "x", (0, -0.158, 1.135)),
              lathe("knob", [(0.013, 0), (0.014, 0.003), (0.012, 0.016), (0.009, 0.018)], rubber(), 18, "x", (0.120, -0.095, 1.12)),
              lathe("eye", [(0.0001, -0.1665), (0.006, -0.1660), (0.007, -0.162)], material("gauge_light", (1, 0.55, 0.12), 0.4, 0, 0, (1.0, 0.48, 0.08), plain=True), 14, "y", (0.082, 0, 1.050)),
              lathe("aerial", [(0.0022, 1.21), (0.0014, 1.62)], steel(), 8, "z", (-0.095, -0.095, 0))]
    for a in (0.6, 2.7, 4.8):  # three short stays so it stands in wind
        dx, dy = math.cos(a), math.sin(a)
        top, foot = Vector((dx * 0.02, dy * 0.02, 0.62)), Vector((dx * 0.42, dy * 0.42, -0.02))
        mid, along = (top + foot) / 2, foot - top
        o = lathe("stay", [(0.005, -along.length / 2), (0.005, along.length / 2)], steel(), 10, "z")
        o.rotation_euler = along.to_track_quat("Z", "Y").to_euler()
        o.location = mid
        parts.append(o)
    finish(parts, "Gauge", 0.8)
    export("gauge")


def barrier():
    """Two trestles and a pair of boards with a beacon: the county's roadblock."""
    reset()
    ochre = material("board_ochre", (0.62, 0.30, 0.035), 0.55, 0, 0.45)
    pale = material("board_white", (0.64, 0.62, 0.56), 0.6, 0, 0.45)
    dark = material("board_text", (0.045, 0.050, 0.055), 0.7, 0, 0.2)
    parts = []
    for x in (-0.92, 0.92):
        for s in (-1, 1):
            foot, top = Vector((x, s * 0.34, 0.0)), Vector((x, s * 0.035, 1.12))
            along = top - foot
            o = block("leg", (0.040, 0.040, along.length), (0, 0, 0), steel(), 0.004)
            o.rotation_euler = along.to_track_quat("Z", "Y").to_euler()
            o.location = (foot + top) / 2
            parts.append(o)
            parts.append(block("shoe", (0.07, 0.10, 0.025), tuple(foot + Vector((0, 0, 0.012))), rubber(), 0.005))
        parts.append(block("tie", (0.024, 0.42, 0.024), (x, 0, 0.36), steel(), 0.003))
    for z in (0.98, 0.62):
        width = 2.3 / 8
        for i in range(8):
            y = -0.075 if z > 0.8 else -0.165
            parts.append(block("board", (width - 0.001, 0.022, 0.20), (-1.15 + width * (i + 0.5), y, z), ochre if (i + (z > 0.8)) % 2 else pale, 0.003))
    # Direction plate: an arrow bending uphill, and the survey's strokes.
    for x in (-0.42, 0.42):
        parts.append(block("post", (0.030, 0.030, 0.98), (x, 0.0, 1.50), steel(), 0.003))
    parts.append(block("plate", (1.10, 0.016, 0.56), (0, -0.026, 1.72), pale, 0.006))
    parts.append(block("arrow", (0.52, 0.004, 0.060), (-0.05, -0.036, 1.66), dark, 0.001))
    for s in (-1, 1):
        parts.append(block("head", (0.22, 0.004, 0.060), (0.165, -0.036, 1.66 + s * 0.056), dark, 0.001, (0, s * 0.72, 0)))
    for i, tall in enumerate((0.03, 0.06, 0.10, 0.05, 0.034)):
        parts.append(block("stroke", (0.018, 0.004, tall), (-0.40 + i * 0.036, -0.036, 1.88), dark, 0.0008))
    parts.append(block("lamp_box", (0.17, 0.13, 0.15), (0.92, 0, 1.21), rubber(), 0.012))
    finish(parts, "Barrier", 0.45)
    glass = lathe("Beacon", [(0.078, 1.285), (0.080, 1.300), (0.080, 1.385), (0.066, 1.425), (0.030, 1.445), (0.0001, 1.448)],
                  material("beacon", (1.0, 0.42, 0.05), 0.25, 0, 0, (1.0, 0.45, 0.06), plain=True), 24, "z", (0.92, 0, 0))
    glass.name = glass.data.name = "Beacon"
    export("barrier")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for make in (lamp, glasses, flare, supply_box, gauge, barrier):
        make()
