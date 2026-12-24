class_name WorldGround
extends RefCounted
## Analytic answers about any point of the valley: heights, water, surfaces, bridges,
## walls in the way, shelter. Reads the shared arrays only, so every query is safe from
## worker threads.

const PAVEMENT := 0.12
const CELL := 32.0
const CELLS := 256
## Paved classes in the tile data.
enum Paved { NONE, ASPHALT, PAVEMENT, GRAVEL, CONCRETE, TRACK }

const LAND_SURFACE: Array[int] = [
	WorldProvider.Surface.GRASS, WorldProvider.Surface.FIELD, WorldProvider.Surface.FIELD, WorldProvider.Surface.FIELD, WorldProvider.Surface.FIELD,
	WorldProvider.Surface.GRASS, WorldProvider.Surface.GRASS, WorldProvider.Surface.FOREST, WorldProvider.Surface.FOREST, WorldProvider.Surface.FOREST,
	WorldProvider.Surface.GRASS, WorldProvider.Surface.GRASS, WorldProvider.Surface.GRASS, WorldProvider.Surface.ROCK, WorldProvider.Surface.ROCK,
	WorldProvider.Surface.GRASS, WorldProvider.Surface.DIRT, WorldProvider.Surface.GRAVEL, WorldProvider.Surface.SAND, WorldProvider.Surface.GRASS,
]

var data: WorldData
var scars: WorldScars

var _tile_index := PackedInt32Array()
var _tile_data := PackedByteArray()
var _blockers := PackedFloat32Array()
var _blocker_start := PackedInt32Array()
var _blocker_items := PackedInt32Array()
var _decks: Array[Dictionary] = []
var _deck_points := PackedFloat32Array()
var _deck_cells: Dictionary[int, PackedInt32Array] = {}
## Footprints one can walk into: [x, z, half width, half depth, yaw, top] by cell.
var _roofs: Dictionary[int, PackedFloat32Array] = {}


func setup(p_data: WorldData, p_scars: WorldScars) -> void:
	data = p_data
	scars = p_scars
	var t := data.tables
	_tile_index = t["tile_index"]
	_tile_data = t["tile_data"]
	# A copy of its own: lower() writes into it while workers read, so it must never move.
	_blockers = (t["blockers"] as PackedFloat32Array).duplicate()
	_blocker_start = t["blocker_start"]
	_blocker_items = t["blocker_items"]
	_deck_points = t["deck_points"]
	for info: Dictionary in t["decks"]:
		_decks.append(info)
	_index_decks()
	_index_roofs()


# --- Heights ---------------------------------------------------------------------------------

func height(x: float, z: float) -> float:
	var y := data.ground(x, z)
	if paved(x, z) == Paved.PAVEMENT:
		y += PAVEMENT
	if not scars.scars.is_empty():
		y += scars.height(x, z)
	return y - scars.press_at(x, z)


func normal(x: float, z: float) -> Vector3:
	const E := 1.2
	var dx := data.ground(x + E, z) - data.ground(x - E, z)
	var dz := data.ground(x, z + E) - data.ground(x, z - E)
	if not scars.scars.is_empty():
		dx += scars.height(x + E, z) - scars.height(x - E, z)
		dz += scars.height(x, z + E) - scars.height(x, z - E)
	return Vector3(-dx, 2.0 * E, -dz).normalized()


## Bridge deck if there is one overhead or underfoot, else the ground.
func floor_height(x: float, z: float) -> float:
	var deck := deck_height(x, z)
	return maxf(deck, height(x, z))


## Height of the bridge deck over a point, or -INF.
func deck_height(x: float, z: float) -> float:
	var list: PackedInt32Array = _deck_cells.get(_cell_key(x, z), PackedInt32Array())
	var best := -INF
	for i in list:
		var deck := _decks[i]
		var start := int(deck["start"])
		var reach := float(deck["half"]) + float(deck["foot"]) + 0.3
		for k in range(start, start + int(deck["count"]) - 1):
			var a := Vector3(_deck_points[k * 3], _deck_points[k * 3 + 1], _deck_points[k * 3 + 2])
			var b := Vector3(_deck_points[k * 3 + 3], _deck_points[k * 3 + 4], _deck_points[k * 3 + 5])
			var d := Vector2(b.x - a.x, b.z - a.z)
			var l := d.length_squared()
			if l < 1e-6:
				continue
			var u := ((x - a.x) * d.x + (z - a.z) * d.y) / l
			if u < -0.02 or u > 1.02:
				continue
			var off := absf((x - a.x) * d.y - (z - a.z) * d.x) / sqrt(l)
			if off > reach:
				continue
			var y := lerpf(a.y, b.y, clampf(u, 0.0, 1.0)) - 0.02
			if off > float(deck["half"]) and float(deck["foot"]) > 0.0:
				y += PAVEMENT
			best = maxf(best, y)
	return best


func water_depth(x: float, z: float) -> float:
	return maxf(0.0, data.water_level(x, z) - height(x, z))


# --- Surfaces ----------------------------------------------------------------------------------

func paved(x: float, z: float) -> int:
	var px := int(x + WorldData.HALF)
	var pz := int(z + WorldData.HALF)
	if px < 0 or pz < 0 or px >= 8192 or pz >= 8192:
		return Paved.NONE
	var tile := _tile_index[(pz >> 6) * 128 + (px >> 6)]
	if tile < 0:
		return Paved.NONE
	# Two cells in a byte.
	var i := tile * 4096 + (pz & 63) * 64 + (px & 63)
	return (_tile_data[i >> 1] >> ((i & 1) * 4)) & 15


func surface(x: float, z: float) -> WorldProvider.Surface:
	if deck_height(x, z) > -INF:
		return WorldProvider.Surface.ASPHALT
	if data.water_level(x, z) - data.ground(x, z) > 0.04:
		return WorldProvider.Surface.WATER
	match paved(x, z):
		Paved.ASPHALT:
			return WorldProvider.Surface.ASPHALT
		Paved.PAVEMENT, Paved.CONCRETE:
			return WorldProvider.Surface.CONCRETE
		Paved.GRAVEL, Paved.TRACK:
			return WorldProvider.Surface.GRAVEL
	return LAND_SURFACE[mini(data.land_at(x, z), LAND_SURFACE.size() - 1)] as WorldProvider.Surface


# --- Things in the way ---------------------------------------------------------------------------

func blockers(center: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var seen := {}
	for r in range(maxi(int((center.z - radius + WorldData.HALF) / CELL), 0), mini(int((center.z + radius + WorldData.HALF) / CELL), CELLS - 1) + 1):
		for c in range(maxi(int((center.x - radius + WorldData.HALF) / CELL), 0), mini(int((center.x + radius + WorldData.HALF) / CELL), CELLS - 1) + 1):
			var key := r * CELLS + c
			for k in range(_blocker_start[key], _blocker_start[key + 1]):
				var i := _blocker_items[k]
				if seen.has(i):
					continue
				seen[i] = true
				var o := i * 6
				var reach := radius + maxf(_blockers[o + 2], _blockers[o + 3])
				if absf(_blockers[o] - center.x) < reach and absf(_blockers[o + 1] - center.z) < reach:
					out.append_array(_blockers.slice(o, o + 6))
	return out


## What is left of a building hides less: every box it is made of now ends at this height.
func lower(center: Vector3, radius: float, belongs: Callable, top: float) -> void:
	for r in range(maxi(int((center.z - radius + WorldData.HALF) / CELL), 0), mini(int((center.z + radius + WorldData.HALF) / CELL), CELLS - 1) + 1):
		for c in range(maxi(int((center.x - radius + WorldData.HALF) / CELL), 0), mini(int((center.x + radius + WorldData.HALF) / CELL), CELLS - 1) + 1):
			for k in range(_blocker_start[r * CELLS + c], _blocker_start[r * CELLS + c + 1]):
				var o := _blocker_items[k] * 6
				if _blockers[o + 5] > top and belongs.call(_blockers[o], _blockers[o + 1]):
					_blockers[o + 5] = top


## Terrain first (cheap), then every box along the way.
func line_of_sight(from: Vector3, to: Vector3) -> bool:
	var length := from.distance_to(to)
	var steps := clampi(int(length / 7.0), 2, 160)
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		if p.y < data.ground(p.x, p.z) - 0.25:
			return false
	var seen := {}
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var cells := maxi(int(flat / (CELL * 0.5)), 1)
	for i in cells + 1:
		var p := from.lerp(to, float(i) / cells)
		var c := clampi(int((p.x + WorldData.HALF) / CELL), 0, CELLS - 1)
		var r := clampi(int((p.z + WorldData.HALF) / CELL), 0, CELLS - 1)
		var key := r * CELLS + c
		if seen.has(key):
			continue
		seen[key] = true
		for k in range(_blocker_start[key], _blocker_start[key + 1]):
			if _crosses(from, to, _blocker_items[k] * 6):
				return false
	return true


## Slab test of a segment against one box; the ends may lie inside.
func _crosses(from: Vector3, to: Vector3, o: int) -> bool:
	var yaw := _blockers[o + 4]
	var c := cos(yaw)
	var s := sin(yaw)
	var ax := from.x - _blockers[o]
	var az := from.z - _blockers[o + 1]
	var bx := to.x - _blockers[o]
	var bz := to.z - _blockers[o + 1]
	var p0 := Vector2(ax * c - az * s, ax * s + az * c)
	var p1 := Vector2(bx * c - bz * s, bx * s + bz * c)
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		var half := _blockers[o + 2 + axis]
		var a := p0[axis]
		var d := p1[axis] - a
		if absf(d) < 1e-6:
			if absf(a) > half:
				return false
			continue
		var u := (-half - a) / d
		var v := (half - a) / d
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
		if t0 > t1:
			return false
	# Ends count as free so that something standing against a wall still sees and is seen.
	if t1 < 0.02 or t0 > 0.98:
		return false
	return minf(lerpf(from.y, to.y, t0), lerpf(from.y, to.y, t1)) < _blockers[o + 5]


func sheltered(position: Vector3) -> bool:
	if deck_height(position.x, position.z) > position.y + 1.6:
		return true
	var list: PackedFloat32Array = _roofs.get(_cell_key(position.x, position.z), PackedFloat32Array())
	for o in range(0, list.size(), 6):
		var c := cos(list[o + 4])
		var s := sin(list[o + 4])
		var dx := position.x - list[o]
		var dz := position.z - list[o + 1]
		if absf(dx * c - dz * s) < list[o + 2] and absf(dx * s + dz * c) < list[o + 3] and position.y < list[o + 5]:
			return true
	return data.land_at(position.x, position.z) in [WorldData.Land.BROADLEAF, WorldData.Land.CONIFER, WorldData.Land.MIXED]


# --- Indexes ----------------------------------------------------------------------------------------

func _cell_key(x: float, z: float) -> int:
	return int((z + WorldData.HALF) / CELL) * CELLS + int((x + WorldData.HALF) / CELL)


func _index_decks() -> void:
	for i in _decks.size():
		var start := int(_decks[i]["start"])
		var reach := float(_decks[i]["half"]) + float(_decks[i]["foot"]) + 1.0
		for k in range(start, start + int(_decks[i]["count"])):
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]:
				var key := _cell_key(_deck_points[k * 3] + corner.x * reach, _deck_points[k * 3 + 2] + corner.y * reach)
				var list: PackedInt32Array = _deck_cells.get(key, PackedInt32Array())
				if not list.has(i):
					list.append(i)
					_deck_cells[key] = list


func _index_roofs() -> void:
	var t := data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var size: PackedFloat32Array = t["kind_size"]
	var xform: PackedFloat32Array = t["object_xform"]
	var buildings := int(t["building_kinds"])
	for i in kinds.size():
		var k := kinds[i]
		if k >= buildings or size[k * 4 + 3] < 0.5:
			continue
		var o := i * 12
		var at := Vector3(xform[o + 3], xform[o + 7], xform[o + 11])
		var yaw := atan2(xform[o + 2], xform[o])
		var half := Vector2(size[k * 4], size[k * 4 + 1]) * 0.5
		var row := PackedFloat32Array([at.x, at.z, half.x, half.y, yaw, at.y + size[k * 4 + 2]])
		var keys := {}
		for u: float in [-1.0, 0.0, 1.0]:
			for v: float in [-1.0, 0.0, 1.0]:
				keys[_cell_key(at.x + u * half.length(), at.z + v * half.length())] = true
		for key: int in keys:
			var list: PackedFloat32Array = _roofs.get(key, PackedFloat32Array())
			list.append_array(row)
			_roofs[key] = list
