class_name CropLayer
extends ViewLayer
## Fields of standing maize: whole plants close by, rows that wear a picture farther away.
## Patches lie on a grid that is turned to the direction of the field's rows; the shader
## folds away what would stand beyond the edge of the field.

const PATCH := 4.0
const WIDE := 16.0
const SLACK := 3.0
const HIGH := 2.8

class Cell:
	extends RefCounted
	var at := PackedVector3Array()
	var rows := PackedFloat32Array()
	var wide_at := PackedVector3Array()
	var wide_rows := PackedFloat32Array()
	var box := AABB()

var world: ValleyWorld

## Plants, simpler plants, rows of pictures, outlines.
var _lists: Array[WorldDrawList] = []
## 64 m cells with maize in them.
var _fields := PackedByteArray()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = 64.0
	slack = 30.0
	priority = 1.4
	var scenario := world.get_world_3d().scenario
	var library := load(GrassField.MESHES) as WorldMeshLibrary
	for level in 4:
		_lists.append(WorldDrawList.new(scenario, library.mesh(StringName("maize:%d" % level)), world.materials.maize[level]))


## Worker thread, once: which cells have any maize.
func load_all() -> void:
	_fields.resize(side() * side())
	var land := world.data.land
	var at := land.find(WorldData.Land.MAIZE)
	while at >= 0:
		_fields[(at / 2048) / 16 * side() + (at % 2048) / 16] = 1
		# On to the next cell of this row of the map.
		at = land.find(WorldData.Land.MAIZE, (at / 16 + 1) * 16)


func apply_settings() -> void:
	reach = world.levels.crop_far + 14.0
	dirty = true


func wants(key: int) -> bool:
	return _fields[key] == 1


func build(key: int) -> Variant:
	var data := world.data
	var out := Cell.new()
	var at := corner(key)
	var spin := 0.0
	for r in range(2, 64, 6):
		for c in range(2, 64, 6):
			if data.land_at(at.x + c, at.y + r) == WorldData.Land.MAIZE:
				spin = data.row_angle_at(at.x + c, at.y + r)
	_fill(out.at, out.rows, at, spin, PATCH)
	_fill(out.wide_at, out.wide_rows, at, spin, WIDE)
	var span := world.height_span(at, cell)
	out.box = AABB(Vector3(at.x - 8.0, span.x - 2.0, at.y - 8.0), Vector3(cell + 16.0, span.y - span.x + 8.0, cell + 16.0))
	return out


## All patches of one size whose middle lies in the cell. The rows of a patch run along its x axis.
func _fill(places: PackedVector3Array, rows: PackedFloat32Array, at: Vector2, spin: float, size: float) -> void:
	var data := world.data
	var u := Vector2(cos(spin), sin(spin))
	var v := Vector2(-u.y, u.x)
	var mid := at + Vector2(cell, cell) * 0.5
	var cu := roundi(mid.dot(u) / size)
	var cv := roundi(mid.dot(v) / size)
	var n := ceili(cell * 0.71 / size) + 1
	var probe := size * 0.42
	for j in range(cv - n, cv + n + 1):
		for i in range(cu - n, cu + n + 1):
			var p := u * (i * size) + v * (j * size)
			if p.x < at.x or p.x >= at.x + cell or p.y < at.y or p.y >= at.y + cell:
				continue
			for q: Vector2 in [Vector2.ZERO, Vector2(probe, probe), Vector2(-probe, probe), Vector2(probe, -probe), Vector2(-probe, -probe)]:
				if data.land_at(p.x + q.x, p.y + q.y) == WorldData.Land.MAIZE:
					places.append(Vector3(p.x, data.ground(p.x, p.y) + 1.2, p.y))
					rows.append_array(PackedFloat32Array([u.x, 0, v.x, p.x, 0, 1, 0, 0, u.y, 0, v.y, p.y, 0, 0, 0, 0]))
					break


func gather_view(view: WorldView) -> void:
	var levels := world.levels
	var ends: Array[float] = [levels.crop_near, levels.crop_mid, levels.crop, levels.crop_far]
	var sets: Array[PackedFloat32Array] = []
	sets.resize(4)
	for key in snapshot:
		var c := snapshot[key] as Cell
		var close := gap(view.eye, corner(key), cell)
		if close > levels.crop_far + SLACK or not view.sees(c.box.get_center(), c.box.size.length() * 0.5):
			continue
		if close < levels.crop + SLACK:
			for i in c.at.size():
				var p := c.at[i]
				if not view.sees(p, 4.0):
					continue
				var d := Vector2(p.x - view.eye.x, p.z - view.eye.z).length()
				var from := 0.0
				for level in 3:
					if d < ends[level] + SLACK and d > from - WorldMaterials.CROP_FADE - SLACK:
						sets[level].append_array(c.rows.slice(i * WorldDrawList.WIDTH, (i + 1) * WorldDrawList.WIDTH))
					from = ends[level]
		for i in c.wide_at.size():
			var p := c.wide_at[i]
			if Vector2(p.x - view.eye.x, p.z - view.eye.z).length() > levels.crop - WorldMaterials.CROP_FADE - SLACK - WIDE and view.sees(p, 12.0):
				sets[3].append_array(c.wide_rows.slice(i * WorldDrawList.WIDTH, (i + 1) * WorldDrawList.WIDTH))
	var wide := levels.crop_far + cell * 1.5
	var box := AABB(view.eye - Vector3(wide, 90.0, wide), Vector3(wide * 2.0, 140.0, wide * 2.0))
	for level in 4:
		_lists[level].put(sets[level], box)


func release() -> void:
	super.release()
	for list in _lists:
		list.free_all()
	_lists.clear()
