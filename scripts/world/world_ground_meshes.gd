class_name WorldGroundMeshes
extends Node3D
## Roads, pavements, paved plots and water near the camera. Farther away the painted valley
## of the terrain shader shows them.

const ROADS := "res://models/world/ground/roads.res"
const WATER := "res://models/world/ground/water.res"
const ROAD_TILE := 64.0
const WATER_TILE := 256.0
## The tiles follow the camera in steps of this length, and are there this much earlier.
const STEP := 8.0
const AHEAD := 24.0
## Where the water shader lets the surface sink, as a multiple of the finest ground's reach.
const WATER_REACH := 4.0

class Tile:
	var mesh: RID
	var item: RID

class Sheet:
	var store: WorldMeshStore
	var size := 64.0
	var material: ShaderMaterial
	## How far anything may rise over the ground.
	var above := 8.0
	var tiles: Dictionary[int, Tile] = {}

var world: ValleyWorld

var _roads := Sheet.new()
var _water := Sheet.new()
var _last := Vector3(INF, 0, INF)
var _task := -1
## What the worker is unpacking: [sheet, key], and what came of it.
var _wanted: Array = []
var _opened: Array[RID] = []


## Loads the libraries; safe to call from a worker thread.
func load_all() -> void:
	_roads.store = load(ROADS) as WorldMeshStore
	_water.store = load(WATER) as WorldMeshStore
	_water.size = WATER_TILE
	_water.above = 12.0


func build(p_world: ValleyWorld) -> void:
	world = p_world
	_roads.material = world.materials.paving
	_water.material = world.materials.water
	world.scars.ground_changed.connect(func(_at: Vector3, _radius: float) -> void: _mark_holes())


## Settings changed: look at everything again.
func reset() -> void:
	_last = Vector3(INF, 0, INF)


func follow(eye: Vector3) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish()
	var gone := Vector2(eye.x - _last.x, eye.z - _last.z).length()
	if gone < STEP:
		return
	_last = eye
	_wanted.clear()
	_survey(_roads, eye, world.levels.road + AHEAD)
	_survey(_water, eye, world.levels.ground * WATER_REACH + AHEAD)
	if _wanted.is_empty():
		return
	if gone > AHEAD:
		# The start, or a jump: the ground must be there at once.
		_open()
		_place()
	else:
		_task = WorkerThreadPool.add_task(_open, false, "roads")


## Lists the missing tiles and takes away those that are too far off.
func _survey(sheet: Sheet, eye: Vector3, reach: float) -> void:
	var side := int(WorldData.HALF * 2.0 / sheet.size)
	var near: Dictionary[int, bool] = {}
	for cz in range(maxi(int((eye.z - reach + WorldData.HALF) / sheet.size), 0), mini(int((eye.z + reach + WorldData.HALF) / sheet.size), side - 1) + 1):
		for cx in range(maxi(int((eye.x - reach + WorldData.HALF) / sheet.size), 0), mini(int((eye.x + reach + WorldData.HALF) / sheet.size), side - 1) + 1):
			var key := cz * side + cx
			if ViewLayer.gap(eye, Vector2(cx, cz) * sheet.size - Vector2(WorldData.HALF, WorldData.HALF), sheet.size) > reach or not sheet.store.has(key):
				continue
			near[key] = true
			if not sheet.tiles.has(key):
				_wanted.append([sheet, key])
	for key: int in sheet.tiles.keys():
		if not near.has(key):
			_free(sheet.tiles[key])
			sheet.tiles.erase(key)


func _open() -> void:
	_opened.clear()
	for want: Array in _wanted:
		_opened.append((want[0] as Sheet).store.open(want[1]))


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_place()


func _place() -> void:
	for i in _wanted.size():
		var sheet: Sheet = _wanted[i][0]
		var key: int = _wanted[i][1]
		var side := int(WorldData.HALF * 2.0 / sheet.size)
		var at := Vector2(key % side, key / side) * sheet.size - Vector2(WorldData.HALF, WorldData.HALF)
		var span := world.height_span(at, sheet.size)
		var t := Tile.new()
		t.mesh = _opened[i]
		t.item = RenderingServer.instance_create2(t.mesh, get_world_3d().scenario)
		RenderingServer.instance_set_transform(t.item, Transform3D(Basis.IDENTITY, Vector3(at.x, 0.0, at.y)))
		RenderingServer.instance_set_custom_aabb(t.item, AABB(Vector3(-1.0, span.x - 32.0, -1.0), Vector3(sheet.size + 2.0, span.y - span.x + 32.0 + sheet.above, sheet.size + 2.0)))
		RenderingServer.instance_geometry_set_material_override(t.item, sheet.material.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(t.item, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		sheet.tiles[key] = t
	_wanted.clear()
	_opened.clear()
	_mark_holes()


## Only the pieces that a hole cuts through pay for the cutting.
func _mark_holes() -> void:
	var holes := world.scars.open_holes()
	var side := int(WorldData.HALF * 2.0 / ROAD_TILE)
	for key: int in _roads.tiles:
		var at := Vector2(key % side * ROAD_TILE - WorldData.HALF, key / side * ROAD_TILE - WorldData.HALF)
		var cut := false
		for hole in holes:
			cut = cut or ViewLayer.gap(Vector3(hole.x, 0, hole.y), at, ROAD_TILE) < hole.z
		RenderingServer.instance_geometry_set_material_override(_roads.tiles[key].item, (world.materials.paving_holed if cut else world.materials.paving).get_rid())


## What is drawn right now, for tools: roads first, then water.
func items() -> Array[Array]:
	var out: Array[Array] = []
	for sheet: Sheet in [_roads, _water]:
		out.append(sheet.tiles.values().map(func(t: Tile) -> RID: return t.item))
	return out


func _free(tile: Tile) -> void:
	RenderingServer.free_rid(tile.item)
	RenderingServer.free_rid(tile.mesh)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for mesh in _opened:
			RenderingServer.free_rid(mesh)
	for sheet: Sheet in [_roads, _water]:
		for tile: Tile in sheet.tiles.values():
			_free(tile)
		sheet.tiles.clear()
