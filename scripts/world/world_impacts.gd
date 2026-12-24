class_name WorldImpacts
extends Node
## What the machines do to the scenery: a foot flattens, a beam burns, lightning strikes,
## something rises out of the ground. Everything is written to WorldDamage, so it is still
## there when the place is streamed out and in again.

const TALL: Array[String] = ["lamp_street", "lamp_old", "sign_street", "sign_road", "sign_arm", "sign_bus", "pole_wood"]
const VEHICLES: Array[String] = ["car", "van", "pickup", "truck", "bus", "tractor", "trailer", "wagon_open", "wagon_tank", "wagon_flat"]
## Seconds a house stands after it has burnt through.
const STANDS := Vector2(6.0, 22.0)
## Fence kinds of stone: broken down but not flattened.
const STONE: Array[String] = ["wall_stone", "wall_low", "wall_brick", "wall_field"]

var world: ValleyWorld
var fires: WorldFires

var _buildings: Dictionary[int, PackedInt32Array] = {}
## Houses that have burnt through -> seconds until they come down.
var _doomed: Dictionary[int, float] = {}
var _rng := RandomNumberGenerator.new()


func setup(p_world: ValleyWorld) -> void:
	world = p_world
	fires = WorldFires.new()
	fires.name = "Fires"
	add_child(fires)
	fires.setup(world)
	_rng.seed = 4711


func apply(position: Vector3, radius: float, strength: float, kind: StringName) -> void:
	match kind:
		&"foot":
			_foot(position, radius, strength)
		&"beam":
			_beam(position, radius, strength)
		&"strike":
			_strike(position, radius, strength)
		&"emergence":
			_emergence(position, radius)


func follow(focus: Vector3, delta: float) -> void:
	fires.follow(focus, delta)
	for row: int in _doomed.keys():
		_doomed[row] -= delta
		if _doomed[row] <= 0.0:
			bring_down(row)


# --- The four kinds ----------------------------------------------------------------------------------

func _foot(position: Vector3, radius: float, strength: float) -> void:
	_mark(position, radius, 0.0, clampf(strength, 0.0, 1.0))
	_fell(position, radius + 0.9, 0.0)
	_crush_runs(position, radius + 0.4)
	_topple(position, radius + 0.7, false)
	world.undergrowth.crush(position, radius + 0.3)


func _beam(position: Vector3, radius: float, strength: float) -> void:
	var low := position.y < world.get_height(position.x, position.z) + 3.0
	if low:
		_mark(position, radius, clampf(0.35 + 0.65 * strength, 0.0, 1.0), 0.0)
	for i in world.forest.near(position.x, position.z, radius + 1.2):
		_scorch(i)
	_crush_runs(position, radius)
	var building := _building_at(position, 0.9)
	if building >= 0:
		_burn_building(building, 0.22 * strength)
	else:
		_burn_objects(position, radius + 0.6)


func _strike(position: Vector3, radius: float, strength: float) -> void:
	_mark(position, radius, clampf(strength, 0.0, 1.0), clampf(0.25 * strength, 0.0, 1.0))
	for i in world.forest.near(position.x, position.z, radius * 0.7 + 0.5):
		_scorch(i)
	var building := _building_at(position, 0.6)
	if building >= 0:
		_burn_building(building, 0.45 * strength)
	_topple(position, radius * 0.45, false)


func _emergence(position: Vector3, radius: float) -> void:
	_mark(position, radius * 1.45, 0.9, 0.0)
	_fell(position, radius * 1.3, 0.25)
	_crush_runs(position, radius * 1.2)
	_topple(position, radius * 1.2, true)
	world.undergrowth.crush(position, radius * 1.3)


# --- Trees ----------------------------------------------------------------------------------------------

func _fell(position: Vector3, radius: float, burn: float) -> void:
	for i in world.forest.near(position.x, position.z, radius):
		var key := world.trees.damage_key(i)
		var hurt: Vector3 = world.damage.cell(key).trees.get(i, Vector3.ZERO)
		if Vector2(hurt.x, hurt.z) != Vector2.ZERO:
			continue
		var at := world.forest.spot(i)
		var push := Vector2(at.x - position.x, at.y - position.z)
		push = push.normalized() if push.length() > 0.05 else Vector2.from_angle(_rng.randf() * TAU)
		var state := Vector3(push.x, maxf(hurt.y, burn), push.y)
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.trees[i] = state)
		world.memory.note_tree(i, state)
		world.trees.fell(i, Vector3(push.x, 0, push.y))
		world.far_trees.change(i, true, state.y)
		world.bodies.renew(key)
		world.navigation.renew(key)


func _scorch(i: int) -> void:
	var key := world.trees.damage_key(i)
	var hurt: Vector3 = world.damage.cell(key).trees.get(i, Vector3.ZERO)
	if hurt.y > 0.5:
		return
	hurt.y = 1.0
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.trees[i] = hurt)
	world.memory.note_tree(i, hurt)
	world.trees.scorch(i)
	world.far_trees.change(i, false, 1.0)
	if _rng.randf() < 0.4 and Vector2(hurt.x, hurt.z) == Vector2.ZERO:
		var at := world.forest.spot(i)
		fires.add(Vector3(at.x, world.get_height(at.x, at.y) + 3.5 * world.forest.size_of(i), at.y), Vector3(1.6, 2.6, 1.6), 25.0, 40.0)


# --- Fences and small things --------------------------------------------------------------------------------

func _keys(position: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in range(maxi(int((position.z - reach + WorldData.HALF) / 128.0), 0), mini(int((position.z + reach + WorldData.HALF) / 128.0), 63) + 1):
		for c in range(maxi(int((position.x - reach + WorldData.HALF) / 128.0), 0), mini(int((position.x + reach + WorldData.HALF) / 128.0), 63) + 1):
			out.append(r * 64 + c)
	return out


func _crush_runs(position: Vector3, radius: float) -> void:
	var rows: PackedFloat32Array = world.data.tables["run_data"]
	var start: PackedInt32Array = world.data.tables["run_start"]
	for key in _keys(position, radius + 5.0):
		var hit: Dictionary[int, float] = {}
		for i in range(start[key], start[key + 1]):
			var o := i * 5
			var dx := position.x - rows[o + 1]
			var dz := position.z - rows[o + 2]
			if dx * dx + dz * dz > (radius + 5.5) * (radius + 5.5):
				continue
			var length := world.run_length(int(rows[o])) * rows[o + 4]
			var u := clampf(dx * cos(rows[o + 3]) - dz * sin(rows[o + 3]), 0.0, length)
			var off := Vector2(dx - cos(rows[o + 3]) * u, dz + sin(rows[o + 3]) * u).length()
			if off < radius:
				hit[i] = 0.72 if STONE.has(world.kit.run_names[int(rows[o])]) else 1.0
				world.memory.note_fence(i, hit[i])
		if hit.is_empty():
			continue
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.crushed.merge(hit, true))
		world.structures.renew_wide(key)
		world.bodies.renew(key)
		world.navigation.renew(key)


func _topple(position: Vector3, radius: float, thrown: bool) -> void:
	var t := world.data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var xform: PackedFloat32Array = t["object_xform"]
	var start: PackedInt32Array = t["object_start"]
	for key in _keys(position, radius + 3.0):
		var known := world.damage.cell(key).toppled
		for i in range(start[key], start[key + 1]):
			var o := i * 12
			var off := Vector2(xform[o + 3] - position.x, xform[o + 11] - position.z)
			var kind := kinds[i]
			if kind < world.kit.building_kinds or world.kit.resident[kind]:
				continue
			var name := world.kit.names[kind]
			var wide := 1.6 if VEHICLES.has(name) else 0.2
			if off.length() > radius + wide or known.has(i):
				continue
			var place := transform_at(xform, o)
			var to := _thrown(place, off, radius) if thrown else _knocked(name, place, off, radius)
			world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.toppled[i] = to)
			world.memory.note_moved(i, to)
			if WorldLamps.KINDS.has(name):
				world.lamps.knock_out(place.origin)
			elif name == WorldSpans.POLE:
				world.spans.pull_down(place, to, 0.8)
			world.structures.move(i, place, to, 1.1 if thrown else (0.9 if TALL.has(name) else 0.18), 2.2 if thrown else 0.0)


static func transform_at(xform: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Vector3(xform[o], xform[o + 4], xform[o + 8]), Vector3(xform[o + 1], xform[o + 5], xform[o + 9]), Vector3(xform[o + 2], xform[o + 6], xform[o + 10]), Vector3(xform[o + 3], xform[o + 7], xform[o + 11]))


## Where something ends up that was stepped on or pushed over.
func _knocked(name: String, place: Transform3D, off: Vector2, radius: float) -> Transform3D:
	var away := Vector3(off.x, 0, off.y)
	away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
	var axis := Vector3.UP.cross(away).normalized()
	if TALL.has(name):
		return Transform3D(Basis(axis, deg_to_rad(_rng.randf_range(80.0, 88.0))) * place.basis, place.origin + Vector3.UP * 0.1)
	if VEHICLES.has(name):
		if off.length() < radius * 0.8:
			var flat := Basis(axis, deg_to_rad(_rng.randf_range(2.0, 9.0))) * place.basis.scaled_local(Vector3(1.12, _rng.randf_range(0.34, 0.5), 1.05))
			return Transform3D(flat, place.origin - Vector3.UP * 0.12)
		var turn := Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * Basis(axis, deg_to_rad(_rng.randf_range(10.0, 26.0)))
		return Transform3D(turn * place.basis, place.origin + away * _rng.randf_range(0.6, 1.5) + Vector3.UP * 0.35)
	var press := place.basis.scaled_local(Vector3(1.25, 0.16, 1.25))
	return Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * press, place.origin)


## Flung outward from the middle of an eruption.
func _thrown(place: Transform3D, off: Vector2, radius: float) -> Transform3D:
	var away := off.normalized() if off.length() > 0.5 else Vector2.from_angle(_rng.randf() * TAU)
	var at := Vector2(place.origin.x, place.origin.z) + away * (_rng.randf_range(3.0, 9.0) + maxf(radius - off.length(), 0.0) * 0.5)
	var axis := Vector3(-away.y, _rng.randf_range(-0.4, 0.4), away.x).normalized()
	return Transform3D(Basis(axis, _rng.randf_range(0.5, 2.6)) * place.basis, Vector3(at.x, world.get_height(at.x, at.y) + 0.45, at.y))


# --- Buildings and vehicles on fire -----------------------------------------------------------------------------

## Row of the building that covers a point (grown by a margin), or -1.
func _building_at(position: Vector3, margin: float) -> int:
	var t := world.data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var size: PackedFloat32Array = t["kind_size"]
	var xform: PackedFloat32Array = t["object_xform"]
	for key in _keys(position, 30.0):
		if not _buildings.has(key):
			var list := PackedInt32Array()
			var start: PackedInt32Array = t["object_start"]
			for i in range(start[key], start[key + 1]):
				if kinds[i] < world.kit.building_kinds:
					list.append(i)
			_buildings[key] = list
		for i in _buildings[key]:
			var o := i * 12
			var dx := position.x - xform[o + 3]
			var dz := position.z - xform[o + 11]
			var k := kinds[i] * 4
			# Columns of the (unscaled) basis are the axes of the building.
			if absf(dx * xform[o] + dz * xform[o + 8]) < size[k] * 0.5 + margin and absf(dx * xform[o + 2] + dz * xform[o + 10]) < size[k + 1] * 0.5 + margin and position.y < xform[o + 7] + size[k + 2] + 3.0:
				return i
	return -1


func _burn_building(row: int, amount: float) -> void:
	var t := world.data.tables
	var xform: PackedFloat32Array = t["object_xform"]
	var size: PackedFloat32Array = t["kind_size"]
	var place := transform_at(xform, row * 12)
	var key := key_at(place.origin.x, place.origin.z)
	var before: float = world.damage.cell(key).burnt.get(row, 0.0)
	var now := minf(before + amount, 1.0)
	if is_equal_approx(before, now):
		return
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.burnt[row] = now)
	world.state_map.set_burnt(row, now)
	world.memory.note_burnt(row, now)
	var kind := (t["object_kind"] as PackedInt32Array)[row]
	if now >= 1.0:
		doom(row)
	if now >= 0.3:
		var k := kind * 4
		var spread := Vector3(minf(size[k], 16.0) * 0.32, 1.2, minf(size[k + 1], 16.0) * 0.32)
		fires.add(place.origin + Vector3.UP * minf(size[k + 2] * 0.72, 9.0), spread, 90.0 * now, 240.0)


## It has burnt through and will not stand much longer.
func doom(row: int) -> void:
	if world.kit.can_fall((world.data.tables["object_kind"] as PackedInt32Array)[row]):
		_doomed[row] = _rng.randf_range(STANDS.x, STANDS.y)


## The roof falls in and takes most of the walls with it.
func bring_down(row: int) -> void:
	_doomed.erase(row)
	var place := transform_at(world.data.tables["object_xform"], row * 12)
	if world.damage.cell(key_at(place.origin.x, place.origin.z)).fallen.has(row):
		return
	var bulk := ruin(row)
	world.structures.fall(row, place, bulk.y)
	fires.sink(place.origin, maxf(bulk.x, bulk.z) * 0.5)
	Sfx.play_3d(&"house_collapse", place.origin + Vector3.UP * bulk.y * 0.4, clampf(bulk.x * bulk.y * bulk.z / 130.0 - 7.0, -7.0, 0.0))
	Events.camera_shake.emit(place.origin, 0.55, 130.0, 1.6)
	Events.ground_impact.emit(place.origin, maxf(bulk.x, bulk.z), 0.8)
	Events.building_fell.emit(place, bulk)


## From now on this house is a ruin, for everyone who asks. Returns what it measured: width,
## height, depth.
func ruin(row: int) -> Vector3:
	var t := world.data.tables
	var place := transform_at(t["object_xform"], row * 12)
	var size: PackedFloat32Array = t["kind_size"]
	var k := (t["object_kind"] as PackedInt32Array)[row] * 4
	var bulk := Vector3(size[k], size[k + 2], size[k + 1])
	var key := key_at(place.origin.x, place.origin.z)
	var left := place.origin.y + minf(bulk.y * 0.36, 2.8)
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.fallen[row] = true)
	world.memory.note_fallen(row)
	world.state_map.set_top(row, left - 0.9)
	world.ground.lower(place.origin, maxf(bulk.x, bulk.z), world.structures.builder.covers.bind(row), left)
	world.bodies.lower(key)
	world.lamps.knock_out(place.origin)
	return bulk


func _burn_objects(position: Vector3, radius: float) -> void:
	var t := world.data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var xform: PackedFloat32Array = t["object_xform"]
	var start: PackedInt32Array = t["object_start"]
	for key in _keys(position, radius + 3.0):
		for i in range(start[key], start[key + 1]):
			var kind := kinds[i]
			if kind < world.kit.building_kinds or world.kit.resident[kind]:
				continue
			var o := i * 12
			var vehicle := VEHICLES.has(world.kit.names[kind])
			if Vector2(xform[o + 3] - position.x, xform[o + 11] - position.z).length() > radius + (1.6 if vehicle else 0.0):
				continue
			if world.damage.cell(key).burnt.has(i):
				continue
			world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.burnt[i] = 1.0)
			world.state_map.set_burnt(i, 1.0)
			world.memory.note_burnt(i, 1.0)
			if WorldLamps.KINDS.has(world.kit.names[kind]):
				world.lamps.knock_out(Vector3(xform[o + 3], 0, xform[o + 11]))
			if vehicle:
				fires.add(Vector3(xform[o + 3], xform[o + 7] + 0.9, xform[o + 11]), Vector3(0.9, 0.5, 0.9), 45.0, 120.0)


## Burns and footprints; water keeps none.
func _mark(position: Vector3, radius: float, burn: float, press: float) -> void:
	if world.get_water_depth(position.x, position.z) > 0.35:
		return
	world.scars.stamp(position, radius, burn, press)
	world.memory.note_mark(position, radius, burn, press)


## Cell of the 128 m tables and of WorldDamage at a point.
static func key_at(x: float, z: float) -> int:
	return clampi(int((z + WorldData.HALF) / 128.0), 0, 63) * 64 + clampi(int((x + WorldData.HALF) / 128.0), 0, 63)
