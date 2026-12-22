class_name WorldGroundMeshes
extends Node3D
## Roads, pavements, paved plots and water near the camera. Farther away the painted valley
## of the terrain shader shows them.

const ROADS := "res://models/world/ground/roads.res"
const WATER := "res://models/world/ground/water.res"
const ROAD_TILE := 64.0
const WATER_TILE := 256.0
## The tiles follow the camera in steps of this length.
const STEP := 8.0
## Where the water shader lets the surface sink, as a multiple of the finest ground's reach.
const WATER_REACH := 4.0

var world: ValleyWorld

var _roads: WorldMeshLibrary
var _water: WorldMeshLibrary
var _road_tiles: Dictionary[int, RID] = {}
var _water_tiles: Dictionary[int, RID] = {}
var _last := Vector3(INF, 0, INF)


## Loads the libraries; safe to call from a worker thread.
func load_all() -> void:
	_roads = load(ROADS) as WorldMeshLibrary
	_water = load(WATER) as WorldMeshLibrary


func build(p_world: ValleyWorld) -> void:
	world = p_world
	world.scars.ground_changed.connect(func(_at: Vector3, _radius: float) -> void: _mark_holes())


## Settings changed: look at everything again.
func reset() -> void:
	_last = Vector3(INF, 0, INF)


func follow(eye: Vector3) -> void:
	if Vector2(eye.x - _last.x, eye.z - _last.z).length_squared() < STEP * STEP:
		return
	_last = eye
	_renew(_road_tiles, _roads, ROAD_TILE, eye, world.levels.road + STEP, world.materials.paving, 8.0)
	_renew(_water_tiles, _water, WATER_TILE, eye, world.levels.ground * WATER_REACH + STEP, world.materials.water, 12.0)
	_mark_holes()


func _renew(tiles: Dictionary[int, RID], library: WorldMeshLibrary, size: float, eye: Vector3, reach: float, material: ShaderMaterial, above: float) -> void:
	var side := int(WorldData.HALF * 2.0 / size)
	var wanted: Dictionary[int, bool] = {}
	for cz in range(maxi(int((eye.z - reach + WorldData.HALF) / size), 0), mini(int((eye.z + reach + WorldData.HALF) / size), side - 1) + 1):
		for cx in range(maxi(int((eye.x - reach + WorldData.HALF) / size), 0), mini(int((eye.x + reach + WorldData.HALF) / size), side - 1) + 1):
			var key := cz * side + cx
			var at := Vector2(cx * size - WorldData.HALF, cz * size - WorldData.HALF)
			if ViewLayer.gap(eye, at, size) > reach or not library.meshes.has(key):
				continue
			wanted[key] = true
			if tiles.has(key):
				continue
			var span := world.height_span(at, size)
			tiles[key] = _add((library.meshes[key] as ArrayMesh).get_rid(), material, Vector3(at.x, 0.0, at.y), AABB(Vector3(-1.0, span.x - 32.0, -1.0), Vector3(size + 2.0, span.y - span.x + 32.0 + above, size + 2.0)))
	for key: int in tiles.keys():
		if not wanted.has(key):
			RenderingServer.free_rid(tiles[key])
			tiles.erase(key)


## Only the pieces that a hole cuts through pay for the cutting.
func _mark_holes() -> void:
	var holes := world.scars.open_holes()
	var side := int(WorldData.HALF * 2.0 / ROAD_TILE)
	for key: int in _road_tiles:
		var at := Vector2(key % side * ROAD_TILE - WorldData.HALF, key / side * ROAD_TILE - WorldData.HALF)
		var cut := false
		for hole in holes:
			cut = cut or ViewLayer.gap(Vector3(hole.x, 0, hole.y), at, ROAD_TILE) < hole.z
		RenderingServer.instance_geometry_set_material_override(_road_tiles[key], (world.materials.paving_holed if cut else world.materials.paving).get_rid())


func _add(mesh: RID, material: ShaderMaterial, at: Vector3, box: AABB) -> RID:
	var rid := RenderingServer.instance_create2(mesh, get_world_3d().scenario)
	RenderingServer.instance_set_transform(rid, Transform3D(Basis.IDENTITY, at))
	RenderingServer.instance_set_custom_aabb(rid, box)
	RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	return rid


func _exit_tree() -> void:
	for rid: RID in _road_tiles.values() + _water_tiles.values():
		RenderingServer.free_rid(rid)
	_road_tiles.clear()
	_water_tiles.clear()
