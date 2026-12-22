class_name NavLayer
extends WorldLayer
## Walkable surface around settlements for people close to the player: one navigation
## region per cell, baked in a background thread from the analytic ground and the
## building footprints.

const STEP := 4.0
const BORDER := 4.0

var world: ValleyWorld

var _regions: Dictionary[int, RID] = {}
var _meshes: Dictionary[int, NavigationMesh] = {}
var _settled: Dictionary[int, bool] = {}


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	reach = 170.0
	slack = 60.0
	priority = 2.5
	for info in world.places.settlements:
		var r := info.radius + 30.0
		for cz in range(int((info.center.z - r + WorldData.HALF) / cell), int((info.center.z + r + WorldData.HALF) / cell) + 1):
			for cx in range(int((info.center.x - r + WorldData.HALF) / cell), int((info.center.x + r + WorldData.HALF) / cell) + 1):
				_settled[cz * side() + cx] = true


func wants(key: int) -> bool:
	return _settled.has(key)


func build(key: int) -> Variant:
	var at := corner(key)
	var from := at - Vector2(BORDER, BORDER)
	var n := int((cell + BORDER * 2.0) / STEP)
	var ground := world.ground
	var points := PackedVector3Array()
	var wet := PackedByteArray()
	for r in n + 1:
		for c in n + 1:
			var x := from.x + c * STEP
			var z := from.y + r * STEP
			points.append(Vector3(x, ground.height(x, z), z))
			wet.append(1 if ground.water_depth(x, z) > 0.45 else 0)
	var faces := PackedVector3Array()
	for r in n:
		for c in n:
			var a := r * (n + 1) + c
			if wet[a] + wet[a + 1] + wet[a + n + 1] + wet[a + n + 2] > 0:
				continue
			faces.append_array([points[a], points[a + 1], points[a + n + 2], points[a], points[a + n + 2], points[a + n + 1]])
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(faces, Transform3D.IDENTITY)
	_add_decks(at, source)
	var list := ground.blockers(Vector3(at.x + cell * 0.5, 0, at.y + cell * 0.5), cell * 0.5 + BORDER)
	for o in range(0, list.size(), 6):
		var c := cos(list[o + 4])
		var s := sin(list[o + 4])
		var hw := list[o + 2]
		var hd := list[o + 3]
		var outline := PackedVector3Array()
		for q: Vector2 in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
			outline.append(Vector3(list[o] + q.x * c + q.y * s, 0, list[o + 1] - q.x * s + q.y * c))
		var base := world.data.ground(list[o], list[o + 1]) - 4.0
		source.add_projected_obstruction(outline, base, list[o + 5] - base, false)
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.5
	mesh.agent_max_slope = 48.0
	mesh.region_min_size = 6.0
	mesh.edge_max_error = 1.0
	mesh.border_size = BORDER
	mesh.filter_baking_aabb = AABB(Vector3(from.x, -50, from.y), Vector3(cell + BORDER * 2.0, 700, cell + BORDER * 2.0))
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	return mesh


## Bridge decks are walkable too.
func _add_decks(at: Vector2, source: NavigationMeshSourceGeometryData3D) -> void:
	var points: PackedFloat32Array = world.data.tables["deck_points"]
	for deck: Dictionary in world.data.tables["decks"]:
		if str(deck["kind"]) == "rail":
			continue
		var wide := float(deck["half"]) + float(deck["foot"])
		var start := int(deck["start"])
		var faces := PackedVector3Array()
		for k in range(start, start + int(deck["count"]) - 1):
			var a := Vector3(points[k * 3], points[k * 3 + 1], points[k * 3 + 2])
			if a.x < at.x - 40 or a.x > at.x + cell + 40 or a.z < at.y - 40 or a.z > at.y + cell + 40:
				continue
			var b := Vector3(points[k * 3 + 3], points[k * 3 + 4], points[k * 3 + 5])
			var side_ := (b - a).cross(Vector3.UP).normalized() * wide
			faces.append_array([a - side_, b - side_, b + side_, a - side_, b + side_, a + side_])
		if not faces.is_empty():
			source.add_faces(faces, Transform3D.IDENTITY)


func commit(key: int, payload: Variant, _until: int) -> bool:
	var mesh := payload as NavigationMesh
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_navigation_layers(region, 1)
	NavigationServer3D.region_set_navigation_mesh(region, mesh)
	NavigationServer3D.region_set_map(region, world.get_world_3d().navigation_map)
	_regions[key] = region
	_meshes[key] = mesh
	return true


func drop(key: int) -> void:
	if _regions.has(key):
		NavigationServer3D.free_rid(_regions[key])
		_regions.erase(key)
		_meshes.erase(key)
