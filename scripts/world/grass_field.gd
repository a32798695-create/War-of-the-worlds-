class_name GrassField
extends Node3D
## The sward around the focus: three rings of patches, each finer and denser than the next.
## All patches of a ring share one mesh, so a ring is a single batch for the renderer.

const MESHES := "res://models/world/veg/grass.res"

class Ring:
	var size := 8.0
	var mesh: ArrayMesh
	var material: ShaderMaterial
	## Patches are needed between these distances.
	var from := 0.0
	var to := 16.0
	var items: Dictionary[Vector2i, RID] = {}
	var idle: Array[RID] = []
	var center := Vector2i(1 << 20, 0)

var world: ValleyWorld
var rings: Array[Ring] = []

var _scenario := RID()


func setup(p_world: ValleyWorld) -> void:
	world = p_world
	_scenario = world.get_world_3d().scenario
	var library := load(MESHES) as WorldMeshLibrary
	for spec: Array in [["near", 8.0], ["middle", 8.0], ["far", 16.0]]:
		var ring := Ring.new()
		ring.size = spec[1]
		ring.mesh = library.mesh(StringName(spec[0]))
		ring.material = world.materials.create("grass")
		ring.material.set_shader_parameter(&"patch_size", ring.size)
		rings.append(ring)
	apply_settings()


func apply_settings() -> void:
	var amount := float(Settings.gfx(&"vegetation"))
	var k := clampf(0.55 + 0.45 * amount, 0.6, 1.15)
	var bands: Array[Vector4] = [Vector4(-9, -8, 10.0 * k, 17.0 * k), Vector4(9.0 * k, 15.0 * k, 34.0 * k, 50.0 * k), Vector4(32.0 * k, 46.0 * k, 90.0 * k, 135.0 * k)]
	for i in rings.size():
		rings[i].from = maxf(bands[i].x, 0.0)
		rings[i].to = bands[i].w
		rings[i].center = Vector2i(1 << 20, 0)
		rings[i].material.set_shader_parameter(&"band", bands[i])
		rings[i].material.set_shader_parameter(&"density", clampf(0.25 + 0.75 * amount, 0.0, 1.0))


func follow(focus: Vector3) -> void:
	for ring in rings:
		var c := Vector2i(floori(focus.x / ring.size), floori(focus.z / ring.size))
		if c != ring.center:
			ring.center = c
			_survey(ring, Vector2(focus.x, focus.z))


func _survey(ring: Ring, focus: Vector2) -> void:
	var slack := ring.size * 1.45
	for key: Vector2i in ring.items.keys():
		if _nearest(ring, key, focus) > ring.to + slack or _farthest(ring, key, focus) < ring.from - slack:
			ring.idle.append(ring.items[key])
			RenderingServer.instance_set_visible(ring.items[key], false)
			ring.items.erase(key)
	var n := int(ring.to / ring.size) + 1
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var key := ring.center + Vector2i(dx, dz)
			if ring.items.has(key) or _nearest(ring, key, focus) > ring.to + ring.size * 0.72 or _farthest(ring, key, focus) < ring.from - ring.size * 0.72:
				continue
			_put(ring, key)


func _nearest(ring: Ring, key: Vector2i, focus: Vector2) -> float:
	var at := Vector2(key) * ring.size
	return Vector2(maxf(maxf(at.x - focus.x, focus.x - at.x - ring.size), 0.0), maxf(maxf(at.y - focus.y, focus.y - at.y - ring.size), 0.0)).length()


func _farthest(ring: Ring, key: Vector2i, focus: Vector2) -> float:
	var at := (Vector2(key) + Vector2(0.5, 0.5)) * ring.size
	return at.distance_to(focus) + ring.size * 0.71


func _put(ring: Ring, key: Vector2i) -> void:
	var at := Vector2(key) * ring.size
	var data := world.data
	# Patches on bare ground are not needed at all.
	var tall := 0.0
	var low := INF
	var high := -INF
	var steps := int(ring.size / 4.0)
	for r in steps + 1:
		for c in steps + 1:
			var x := at.x + c * 4.0
			var z := at.y + r * 4.0
			var g := data.grass_at(x, z)
			if g < 1.1:
				tall = maxf(tall, g)
			var y := data.ground(clampf(x, -4090.0, 4090.0), clampf(z, -4090.0, 4090.0))
			low = minf(low, y)
			high = maxf(high, y)
	if tall < 0.03:
		return
	var rid: RID
	if ring.idle.is_empty():
		rid = RenderingServer.instance_create2(ring.mesh.get_rid(), _scenario)
		RenderingServer.instance_set_layer_mask(rid, 1 << 1)
		RenderingServer.instance_geometry_set_material_override(rid, ring.material.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	else:
		rid = ring.idle.pop_back()
		RenderingServer.instance_set_visible(rid, true)
	# A quarter turn per patch hides that all of them are the same.
	var turn := posmod(key.x * 7 + key.y * 13, 4)
	var basis := Basis(Vector3.UP, turn * PI * 0.5)
	var half := Vector3(ring.size * 0.5, 0, ring.size * 0.5)
	RenderingServer.instance_set_transform(rid, Transform3D(basis, Vector3(at.x, 0, at.y) + half - basis * half))
	RenderingServer.instance_set_custom_aabb(rid, AABB(Vector3(-0.8, low - 0.5, -0.8), Vector3(ring.size + 1.6, high - low + 2.2, ring.size + 1.6)))
	ring.items[key] = rid


func patch_count() -> int:
	var n := 0
	for ring in rings:
		n += ring.items.size()
	return n


func _exit_tree() -> void:
	for ring in rings:
		for rid: RID in ring.items.values() + ring.idle:
			RenderingServer.free_rid(rid)
		ring.items.clear()
		ring.idle.clear()
