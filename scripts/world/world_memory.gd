class_name WorldMemory
extends RefCounted
## What the invasion has done to the scenery, in the order it happened: the part of the
## world that a saved session keeps. Every change is noted as it happens, so saving only
## copies a few packed arrays. All lists have a limit; the oldest entries go first.
##
## Craters are not in here: the events open the ground again by themselves.

const TREES := 300
const FENCES := 300
const BUILDINGS := 160
const OBJECTS := 80
const MARKS := 160
const FIRES := 24
## Things somebody has driven off with, and those that stand somewhere else now.
const GONE := 200
const PUT := WorldObjects.MOST
## Two marks of the same kind closer together than this share of their radius count as one.
const SAME := 0.35

var world: ValleyWorld

## Tree -> direction of its fall (1..255, 0 while it stands) and burn (0..15).
var _trees: Dictionary[int, int] = {}
## Piece of fence -> how flat it is, 0..255.
var _fences: Dictionary[int, int] = {}
## Building or vehicle -> how badly it has burnt, 0..255.
var _burnt: Dictionary[int, int] = {}
## Buildings that have come down.
var _fallen: Dictionary[int, int] = {}
var _moved: Dictionary[int, Transform3D] = {}
var _gone: Dictionary[int, int] = {}
var _put: Dictionary[int, Transform3D] = {}
## Those of them that are wrecked.
var _put_wrecked: Dictionary[int, bool] = {}
## x, z, radius, burn in whole 1/255 + press as the fraction.
var _marks := PackedVector4Array()


func _init(p_world: ValleyWorld) -> void:
	world = p_world


# --- Noting ------------------------------------------------------------------------------------------

func note_tree(row: int, hurt: Vector3) -> void:
	var turn := 0
	if hurt.x != 0.0 or hurt.z != 0.0:
		turn = 1 + int(fposmod(atan2(hurt.z, hurt.x), TAU) / TAU * 254.0 + 0.5)
	_note(_trees, row, turn | int(clampf(hurt.y, 0.0, 1.0) * 15.0) << 8, TREES)


func note_fence(row: int, flat: float) -> void:
	_note(_fences, row, int(flat * 255.0), FENCES)


func note_burnt(row: int, amount: float) -> void:
	_note(_burnt, row, int(amount * 255.0), BUILDINGS)


func note_fallen(row: int) -> void:
	_note(_fallen, row, 1, BUILDINGS)


func note_moved(row: int, to: Transform3D) -> void:
	_moved.erase(row)
	_moved[row] = to
	if _moved.size() > OBJECTS * 2:
		for key: int in _moved.keys().slice(0, OBJECTS):
			_moved.erase(key)


func note_gone(row: int) -> void:
	_note(_gone, row, 1, GONE)


func note_put(row: int, at: Transform3D, wrecked: bool) -> void:
	forget_put(row)
	_put[row] = at
	if wrecked:
		_put_wrecked[row] = true


func forget_put(row: int) -> void:
	_put.erase(row)
	_put_wrecked.erase(row)


func note_mark(position: Vector3, radius: float, burn: float, press: float) -> void:
	for i in range(_marks.size() - 1, maxi(_marks.size() - 9, -1), -1):
		var m := _marks[i]
		if absf(m.x - position.x) + absf(m.y - position.z) < radius * SAME and (burn > 0.0) == (m.w >= 1.0) and m.z > radius * 0.8:
			return
	_marks.append(Vector4(position.x, position.z, radius, floorf(burn * 255.0) + clampf(press, 0.0, 0.999)))
	if _marks.size() > MARKS * 2:
		_marks = _marks.slice(-MARKS)


## The newest entry is always the last one.
func _note(list: Dictionary[int, int], row: int, value: int, limit: int) -> void:
	list.erase(row)
	list[row] = value
	if list.size() > limit * 2:
		for key: int in list.keys().slice(0, limit):
			list.erase(key)


# --- Saving and restoring ------------------------------------------------------------------------------

## Rows only mean something together with the tables they belong to.
func _map() -> int:
	return (world.data.tables["object_kind"] as PackedInt32Array).size() * 1000003 + (world.data.tables["run_data"] as PackedFloat32Array).size() * 31 + world.forest.place.size()


static func _flat(places: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t: Transform3D in places:
		out.append_array([t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z])
	return out


static func _place(flat: PackedFloat32Array, i: int) -> Transform3D:
	var o := i * 12
	return Transform3D(Vector3(flat[o], flat[o + 1], flat[o + 2]), Vector3(flat[o + 3], flat[o + 4], flat[o + 5]), Vector3(flat[o + 6], flat[o + 7], flat[o + 8]), Vector3(flat[o + 9], flat[o + 10], flat[o + 11]))


func save() -> Dictionary:
	return {
		"map": _map(),
		"trees": PackedInt32Array(_trees.keys().slice(-TREES)), "tree_state": PackedInt32Array(_trees.values().slice(-TREES)),
		"fences": PackedInt32Array(_fences.keys().slice(-FENCES)), "fence_state": PackedByteArray(_fences.values().slice(-FENCES)),
		"burnt": PackedInt32Array(_burnt.keys().slice(-BUILDINGS)), "burnt_state": PackedByteArray(_burnt.values().slice(-BUILDINGS)),
		"fallen": PackedInt32Array(_fallen.keys().slice(-BUILDINGS)),
		"moved": PackedInt32Array(_moved.keys().slice(-OBJECTS)), "moved_to": _flat(_moved.values().slice(-OBJECTS)),
		"gone": PackedInt32Array(_gone.keys().slice(-GONE)),
		"put": PackedInt32Array(_put.keys().slice(-PUT)), "put_at": _flat(_put.values().slice(-PUT)), "put_wrecked": PackedInt32Array(_put_wrecked.keys()),
		"marks": _marks.slice(-MARKS), "fires": world.impacts.fires.save(FIRES),
	}


func restore(state: Dictionary) -> void:
	if int(state.get("map", 0)) != _map():
		return
	var trees: PackedInt32Array = state["trees"]
	var tree_state: PackedInt32Array = state["tree_state"]
	var stale: Dictionary[int, bool] = {}
	for i in trees.size():
		var turn := tree_state[i] & 255
		var hurt := Vector3(0, (tree_state[i] >> 8 & 15) / 15.0, 0)
		if turn > 0:
			var a := (turn - 1) / 254.0 * TAU
			hurt.x = cos(a)
			hurt.z = sin(a)
		var key := world.trees.damage_key(trees[i])
		var row := trees[i]
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.trees[row] = hurt)
		note_tree(row, hurt)
		world.trees.scorch(row)
		world.far_trees.change(row, turn > 0, hurt.y)
		stale[key] = true
	_restore_fences(state["fences"], state["fence_state"], stale)
	_restore_objects(state, stale)
	for key in stale:
		world.structures.renew_wide(key)
		world.bodies.renew(key)
		world.navigation.renew(key)
	for m: Vector4 in state["marks"] as PackedVector4Array:
		var burn := floorf(m.w) / 255.0
		note_mark(Vector3(m.x, 0, m.y), m.z, burn, fmod(m.w, 1.0))
		world.scars.stamp(Vector3(m.x, 0, m.y), m.z, burn, fmod(m.w, 1.0))
	world.impacts.fires.restore(state["fires"])


func _restore_fences(rows: PackedInt32Array, flat: PackedByteArray, stale: Dictionary[int, bool]) -> void:
	var runs: PackedFloat32Array = world.data.tables["run_data"]
	for i in rows.size():
		var row := rows[i]
		var key := WorldImpacts.key_at(runs[row * 5 + 1], runs[row * 5 + 2])
		var amount := flat[i] / 255.0
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.crushed[row] = amount)
		note_fence(row, amount)
		stale[key] = true


func _restore_objects(state: Dictionary, stale: Dictionary[int, bool]) -> void:
	var xform: PackedFloat32Array = world.data.tables["object_xform"]
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	var burnt: PackedInt32Array = state["burnt"]
	var burnt_state: PackedByteArray = state["burnt_state"]
	for i in burnt.size():
		var row := burnt[i]
		var amount := burnt_state[i] / 255.0
		world.damage.write(WorldImpacts.key_at(xform[row * 12 + 3], xform[row * 12 + 11]), func(c: WorldDamage.CellDamage) -> void: c.burnt[row] = amount)
		world.state_map.set_burnt(row, amount)
		note_burnt(row, amount)
	# Sessions saved by the first versions know nothing of fallen houses.
	var fallen: PackedInt32Array = state.get("fallen", PackedInt32Array())
	for row in fallen:
		world.impacts.ruin(row)
		stale[WorldImpacts.key_at(xform[row * 12 + 3], xform[row * 12 + 11])] = true
	for i in burnt.size():
		if burnt_state[i] == 255 and kinds[burnt[i]] < world.kit.building_kinds and not fallen.has(burnt[i]):
			world.impacts.doom(burnt[i])
	var moved: PackedInt32Array = state["moved"]
	var to: PackedFloat32Array = state["moved_to"]
	for i in moved.size():
		var row := moved[i]
		var place := WorldImpacts.transform_at(xform, row * 12)
		var now := _place(to, i)
		var key := WorldImpacts.key_at(place.origin.x, place.origin.z)
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.toppled[row] = now)
		note_moved(row, now)
		world.impacts.settle(key, row, place, now)
		stale[key] = true
		world.state_map.set_moved(row)
		var name := world.kit.names[kinds[row]]
		if WorldLamps.KINDS.has(name):
			world.lamps.knock_out(place.origin)
		elif name == WorldSpans.POLE:
			world.spans.pull_down(place, now, 0.0)
	# Sessions saved before one could drive know nothing of the last two.
	for row in state.get("gone", PackedInt32Array()) as PackedInt32Array:
		world.objects.take(row)
	var put: PackedInt32Array = state.get("put", PackedInt32Array())
	var wrecked: PackedInt32Array = state.get("put_wrecked", PackedInt32Array())
	for i in put.size():
		world.objects.put(put[i], _place(state["put_at"], i), wrecked.has(put[i]))
