class_name ScatterLayer
extends ViewLayer
## Undergrowth and rocks that need no table: a rule looks at the land around each jittered
## grid point and decides whether a fern, a reed clump, heather or a boulder grows there. The
## result depends only on the place, so a cell always comes back the same.
##
## Every model has a finer level up to `near` and a coarser one up to `far`; the shader sorts
## out which of the two a single plant shows.

class Cell:
	extends RefCounted
	var kinds := PackedInt32Array()
	var rows: Array[PackedFloat32Array] = []
	var box := AABB()

var world: ValleyWorld
## func(x, z, roll, roll2) -> int: index of the model, or -1.
var rule := Callable()
## Size range per model.
var sizes: Array[Vector2] = []
var spacing := 1.6
var sink := 0.03
## Share of the plants that is kept (graphics setting "vegetation").
var amount := 1.0
var near := 16.0
var far := 44.0
## Overlap of the two levels.
var fade := 3.0

## Model * 2 + level.
var _lists: Array[WorldDrawList] = []
var _crushed: Array[Vector3] = []
var _lock := Mutex.new()


## Two levels per model, "name:0" and "name:1" in one of the libraries.
func setup(p_world: ValleyWorld, libraries: Array[String], names: Array[String], fine: ShaderMaterial, coarse: ShaderMaterial) -> void:
	world = p_world
	var scenario := world.get_world_3d().scenario
	for name in names:
		for level in 2:
			var mesh: ArrayMesh = null
			for path in libraries:
				if mesh == null:
					mesh = (load(path) as WorldMeshLibrary).mesh(StringName("%s:%d" % [name, level + (1 if path == VegForest.TREES else 0)]))
			assert(mesh != null, "no model for " + name)
			_lists.append(WorldDrawList.new(scenario, mesh, fine if level == 0 else coarse))


static func roll(x: int, z: int, salt: int) -> float:
	var h := (x * 374761393 + z * 668265263 + salt * 2147483647) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	return ((h ^ (h >> 16)) & 0xffffff) / 16777216.0


func build(key: int) -> Variant:
	var out := Cell.new()
	var at := corner(key)
	var n := int(cell / spacing)
	var slot: Dictionary[int, int] = {}
	var low := INF
	var high := -INF
	var ground := world.ground
	_lock.lock()
	var flat := _crushed.duplicate()
	_lock.unlock()
	var middle := Vector2(at.x + cell * 0.5, at.y + cell * 0.5)
	flat = flat.filter(func(c: Vector3) -> bool: return Vector2(c.x, c.y).distance_to(middle) < c.z + cell * 0.72)
	for r in n:
		for c in n:
			var ix := int(at.x / spacing) + c
			var iz := int(at.y / spacing) + r
			if roll(ix, iz, 9) > amount:
				continue
			var x := at.x + (c + 0.1 + 0.8 * roll(ix, iz, 1)) * spacing
			var z := at.y + (r + 0.1 + 0.8 * roll(ix, iz, 2)) * spacing
			var kind: int = rule.call(x, z, roll(ix, iz, 3), roll(ix, iz, 4))
			if kind < 0 or ground.paved(x, z) != WorldGround.Paved.NONE:
				continue
			var y := world.data.ground(x, z)
			low = minf(low, y)
			high = maxf(high, y)
			if not slot.has(kind):
				slot[kind] = out.kinds.size()
				out.kinds.append(kind)
				out.rows.append(PackedFloat32Array())
			var crushed := 0.0
			for c_ in flat:
				if Vector2(c_.x - x, c_.y - z).length() < c_.z:
					crushed = 1.0
			var s := lerpf(sizes[kind].x, sizes[kind].y, roll(ix, iz, 5))
			var a := roll(ix, iz, 6) * TAU
			var co := cos(a) * s
			var si := sin(a) * s
			out.rows[slot[kind]].append_array(PackedFloat32Array([co, 0, si, x, 0, s, 0, y - sink * s, -si, 0, co, z, roll(ix, iz, 7), 0, crushed, 0]))
	if not out.kinds.is_empty():
		out.box = AABB(Vector3(at.x - 2.0, low - 1.0, at.y - 2.0), Vector3(cell + 4.0, high - low + 5.0, cell + 4.0))
	return out


func gather_view(view: WorldView) -> void:
	var sets: Array[PackedFloat32Array] = []
	sets.resize(_lists.size())
	var slip := WorldViewer.VIEW_STEP + 1.0
	for key in snapshot:
		var c := snapshot[key] as Cell
		if c.kinds.is_empty():
			continue
		var at := corner(key)
		var closest := gap(view.eye, at, cell)
		if closest > far + slip or not view.sees(c.box.get_center(), c.box.size.length() * 0.5):
			continue
		var farthest := Vector2(absf(at.x + cell * 0.5 - view.eye.x) + cell * 0.5, absf(at.y + cell * 0.5 - view.eye.z) + cell * 0.5).length()
		for i in c.kinds.size():
			if closest < near + slip:
				sets[c.kinds[i] * 2].append_array(c.rows[i])
			if farthest > near - fade - slip:
				sets[c.kinds[i] * 2 + 1].append_array(c.rows[i])
	var wide := far + cell * 1.5
	var box := AABB(view.eye - Vector3(wide, 90.0, wide), Vector3(wide * 2.0, 140.0, wide * 2.0))
	for i in sets.size():
		_lists[i].put(sets[i], box)


## Presses plants flat around a point, for good.
func crush(position: Vector3, radius: float) -> void:
	_lock.lock()
	_crushed.append(Vector3(position.x, position.z, radius))
	if _crushed.size() > 400:
		_crushed.remove_at(0)
	_lock.unlock()
	for cz in range(int((position.z - radius + WorldData.HALF) / cell), int((position.z + radius + WorldData.HALF) / cell) + 1):
		for cx in range(int((position.x - radius + WorldData.HALF) / cell), int((position.x + radius + WorldData.HALF) / cell) + 1):
			renew(cz * side() + cx)


func release() -> void:
	super.release()
	for list in _lists:
		list.free_all()
	_lists.clear()
