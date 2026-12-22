class_name StageWorld
extends WorldProvider
## Small stand-in for the real world: rolling ground, a street grid with plain
## houses, a pond and every kind of site. Used by tests, and by the session when
## the real world scene is missing. Never part of the finished game.

const HALF := 600.0
const STEP := 6.0
const STREETS: Array[float] = [-120.0, -60.0, 0.0, 60.0, 120.0]
const POND := Vector3(-230.0, 0.0, 190.0)
const POND_RADIUS := 15.0
const HOUSE := Vector3(11.0, 7.5, 9.0)

var _noise := FastNoiseLite.new()
var _settlements: Array[SettlementInfo] = []
var _graph := WalkGraph.new()
var _houses := PackedFloat32Array()
var _doors := PackedVector3Array()
var _spots: Array[SocialSpot] = []
var _craters: Dictionary[int, Vector4] = {}
## Hole slots in use: crater id -> index in HOLES.
var _open: Dictionary[int, int] = {}
var _ground_parts: Array[Node] = []
const HOLES: Array[StringName] = [&"ground_hole_a", &"ground_hole_b", &"ground_hole_c", &"ground_hole_d"]


func _init() -> void:
	_noise.seed = 11
	_noise.frequency = 0.0028
	_layout()


func _ready() -> void:
	_build_ground()
	_build_houses()
	Events.world_ready.emit()


func _exit_tree() -> void:
	for slot: int in _open.values():
		RenderingServer.global_shader_parameter_set(HOLES[slot], Vector4.ZERO)


func get_half_extent() -> float:
	return HALF


func _base_height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var hills := (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * 46.0
	var h := 10.0 + hills * smoothstep(190.0, 520.0, d)
	var pond := Vector2(x - POND.x, z - POND.z).length()
	return h - 3.2 * (1.0 - smoothstep(POND_RADIUS * 0.4, POND_RADIUS * 1.25, pond))


func get_height(x: float, z: float) -> float:
	var h := _base_height(x, z)
	for id: int in _craters:
		var c := _craters[id]
		var r := Vector2(x - c.x, z - c.y).length() / maxf(c.z, 0.01)
		if r < 1.0:
			h -= c.w * (1.0 - r * r)
	return h


func get_water_height(x: float, z: float) -> float:
	if Vector2(x - POND.x, z - POND.z).length() < POND_RADIUS:
		return _base_height(POND.x + POND_RADIUS * 1.3, POND.z) - 0.5
	return NO_WATER


func get_surface(x: float, z: float) -> Surface:
	if get_water_depth(x, z) > 0.0:
		return Surface.WATER
	return Surface.ASPHALT if _on_street(x, z) else Surface.GRASS


func get_biome(x: float, z: float) -> Biome:
	return Biome.TOWN if Vector2(x, z).length() < 180.0 else Biome.MEADOW


func get_settlements() -> Array[SettlementInfo]:
	return _settlements


func get_sites(kind: StringName) -> Array[SiteInfo]:
	var at := func(x: float, z: float) -> Vector3: return Vector3(x, get_height(x, z), z)
	match kind:
		&"emergence":
			return [
				SiteInfo.make(kind, "Stage Green", at.call(0.0, 0.0), 42.0),
				SiteInfo.make(kind, "East Field", at.call(360.0, -240.0), 42.0),
				SiteInfo.make(kind, "North Field", at.call(-300.0, -330.0), 42.0),
			]
		&"evacuation":
			return [SiteInfo.make(kind, "South Road", at.call(60.0, 520.0), 25.0)]
		&"player_start":
			return [SiteInfo.make(kind, "Kerb", at.call(60.0, 92.0), 5.0)]
		&"viewpoint", &"menu_view":
			return [SiteInfo.make(kind, "Ridge", at.call(190.0, 210.0), 5.0, PI * 0.25)]
	return []


func get_walk_graph(_settlement_index: int) -> WalkGraph:
	return _graph


func get_social_spots(_settlement_index: int) -> Array[SocialSpot]:
	return _spots


func get_doors(_settlement_index: int) -> PackedVector3Array:
	return _doors


func find_road_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path := _graph.find_path(from, to)
	path.append(to)
	return path


func get_blockers(center: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, _houses.size(), 6):
		if Vector2(_houses[i] - center.x, _houses[i + 1] - center.z).length() < radius + 8.0:
			out.append_array(_houses.slice(i, i + 6))
	return out


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	if not super.has_line_of_sight(from, to):
		return false
	for i in range(0, _houses.size(), 6):
		var top := _houses[i + 5]
		var box := AABB(Vector3(_houses[i] - _houses[i + 2], top - HOUSE.y, _houses[i + 1] - _houses[i + 3]),
				Vector3(_houses[i + 2] * 2.0, HOUSE.y, _houses[i + 3] * 2.0))
		if box.intersects_segment(from, to) != null:
			return false
	return true


func open_ground(center: Vector3, radius: float) -> int:
	for slot in HOLES.size():
		if _open.values().has(slot):
			continue
		var id := _craters.size()
		_open[id] = slot
		_craters[id] = Vector4(center.x, center.z, radius, 0.0)
		RenderingServer.global_shader_parameter_set(HOLES[slot], Vector4(center.x, center.z, radius, 0.0))
		return id
	return -1


## The slot is free again; the crater stays in the heights and in the picture.
func close_ground(id: int) -> void:
	if not _open.has(id):
		return
	RenderingServer.global_shader_parameter_set(HOLES[_open[id]], Vector4.ZERO)
	_open.erase(id)
	if _ground_parts.is_empty():
		return
	for part in _ground_parts:
		part.queue_free()
	_ground_parts.clear()
	_build_ground.call_deferred()


func set_crater(id: int, depth: float, _rim: float) -> void:
	if _craters.has(id):
		_craters[id].w = depth


func _on_street(x: float, z: float) -> bool:
	if absf(x) > 124.0 or absf(z) > 124.0:
		return absf(x - 60.0) < 4.0 and z > 0.0
	for s: float in STREETS:
		if absf(x - s) < 4.0 or absf(z - s) < 4.0:
			return true
	return false


func _layout() -> void:
	var info := SettlementInfo.new()
	info.index = 0
	info.name = "Stage Town"
	info.kind = SettlementInfo.Kind.TOWN
	info.center = Vector3(0, get_height(0, 0), 0)
	info.plaza = info.center
	info.radius = 170.0
	info.population = 400
	_settlements = [info]
	var n := STREETS.size()
	for ix in n:
		for iz in n:
			_graph.points.append(Vector3(STREETS[ix], get_height(STREETS[ix], STREETS[iz]), STREETS[iz]))
			var i := ix * n + iz
			if iz > 0:
				_graph.edges.append_array([i, i - 1])
			if ix > 0:
				_graph.edges.append_array([i, i - n])
	var previous := 3 * n + (n - 1)
	for z: float in [180.0, 260.0, 340.0, 420.0, 520.0]:
		_graph.points.append(Vector3(60.0, get_height(60.0, z), z))
		_graph.edges.append_array([previous, _graph.points.size() - 1])
		previous = _graph.points.size() - 1
	_graph.build()
	for ix in n - 1:
		for iz in n - 1:
			var c := Vector2((STREETS[ix] + STREETS[ix + 1]) * 0.5, (STREETS[iz] + STREETS[iz + 1]) * 0.5)
			# Keep the centre open: it is the emergence site.
			if c.length() < 55.0:
				continue
			for o: Vector2 in [Vector2(-14, -14), Vector2(14, -14), Vector2(-14, 14), Vector2(14, 14)]:
				var p := c + o
				var y := get_height(p.x, p.y)
				_houses.append_array([p.x, p.y, HOUSE.x * 0.5, HOUSE.z * 0.5, 0.0, y + HOUSE.y])
				var side := signf(o.y)
				_doors.append(Vector3(p.x, y, p.y + side * (HOUSE.z * 0.5 + 1.0)))
				_spots.append(SocialSpot.make(&"doorway", _doors[-1] + Vector3(2, 0, side * 2.0), 0.0 if side < 0 else PI, 3))
	for a in 8:
		var angle := TAU * a / 8.0
		var p := Vector2.from_angle(angle) * 30.0
		_spots.append(SocialSpot.make(&"plaza", Vector3(p.x, get_height(p.x, p.y), p.y), angle, 5))


func _build_ground() -> void:
	if not _ground_parts.is_empty():
		return
	var count := int(HALF * 2.0 / STEP) + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var heights := PackedFloat32Array()
	for iz in count:
		for ix in count:
			var x := -HALF + ix * STEP
			var z := -HALF + iz * STEP
			var y := get_height(x, z)
			vertices.append(Vector3(x, y, z))
			heights.append(y)
			normals.append(get_normal(x, z))
			colors.append(Color(1, 0, 0) if _on_street(x, z) else Color(0, 0, 0))
	for iz in count - 1:
		for ix in count - 1:
			var i := iz * count + ix
			indices.append_array([i, i + 1, i + count, i + 1, i + count + 1, i + count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = load("res://tests/harness/stage_ground.gdshader")
	mesh.surface_set_material(0, material)
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	add_child(ground)
	var shape := HeightMapShape3D.new()
	shape.map_width = count
	shape.map_depth = count
	shape.map_data = heights
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3(STEP, 1.0, STEP)
	body.add_child(collision)
	add_child(body)
	_ground_parts = [ground, body]


func _build_houses() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.39, 0.35)
	material.roughness = 0.9
	var box := BoxMesh.new()
	box.size = HOUSE
	box.material = material
	var body := StaticBody3D.new()
	add_child(body)
	for i in range(0, _houses.size(), 6):
		var at := Vector3(_houses[i], _houses[i + 5] - HOUSE.y * 0.5, _houses[i + 1])
		var house := MeshInstance3D.new()
		house.mesh = box
		house.position = at
		add_child(house)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = HOUSE
		shape.position = at
		body.add_child(shape)
