class_name WorldImpacts
extends Node
## What the machines do to the scenery: a foot flattens, a beam burns, lightning strikes,
## something rises out of the ground. Everything is written to WorldDamage, so it is still
## there when the place is streamed out and in again.

const TALL: Array[String] = ["lamp_street", "lamp_old", "sign_street", "sign_road", "sign_arm", "sign_bus", "signal_post", "flagpole"]
const VEHICLES: Array[String] = ["car", "van", "pickup", "truck", "bus", "tractor", "trailer", "wagon_open", "wagon_tank", "wagon_flat"]
## Fence kinds of stone: broken down but not flattened.
const STONE: Array[String] = ["wall_stone", "wall_low", "wall_brick", "wall_field"]

class Move:
	var rid: RID
	var from: Transform3D
	var to: Transform3D
	var time := 0.0
	var length := 0.7
	var hop := 0.0

var world: ValleyWorld
var fires: WorldFires

var _moves: Array[Move] = []
var _buildings: Dictionary[int, PackedInt32Array] = {}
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
	for i in range(_moves.size() - 1, -1, -1):
		var m := _moves[i]
		m.time += delta
		var t := minf(m.time / m.length, 1.0)
		var k := t * t if m.hop <= 0.0 else t
		var now := m.from.interpolate_with(m.to, k)
		now.origin.y += m.hop * 4.0 * t * (1.0 - t)
		RenderingServer.instance_set_transform(m.rid, m.to if t >= 1.0 else now)
		if t >= 1.0:
			_moves.remove_at(i)


# --- The four kinds ----------------------------------------------------------------------------------

func _foot(position: Vector3, radius: float, strength: float) -> void:
	if not _wet(position):
		world.scars.stamp(position, radius, 0.0, clampf(strength, 0.0, 1.0))
	_fell(position, radius + 0.9, 0.0)
	_crush_runs(position, radius + 0.4)
	_topple(position, radius + 0.7, false)
	world.undergrowth.crush(position, radius + 0.3)


func _beam(position: Vector3, radius: float, strength: float) -> void:
	var low := position.y < world.get_height(position.x, position.z) + 3.0
	if low and not _wet(position):
		world.scars.stamp(position, radius, clampf(0.35 + 0.65 * strength, 0.0, 1.0), 0.0)
	for i in world.forest.near(position.x, position.z, radius + 1.2):
		_scorch(i)
	_crush_runs(position, radius)
	var building := _building_at(position, 0.9)
	if building >= 0:
		_burn_building(building, 0.22 * strength)
	else:
		_burn_objects(position, radius + 0.6)


func _strike(position: Vector3, radius: float, strength: float) -> void:
	if not _wet(position):
		world.scars.stamp(position, radius, strength, 0.25 * strength)
	for i in world.forest.near(position.x, position.z, radius * 0.7 + 0.5):
		_scorch(i)
	var building := _building_at(position, 0.6)
	if building >= 0:
		_burn_building(building, 0.45 * strength)
	_topple(position, radius * 0.45, false)


func _emergence(position: Vector3, radius: float) -> void:
	world.scars.stamp(position, radius * 1.45, 0.9, 0.0)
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
		world.trees.fell(i, Vector3(push.x, 0, push.y))
		world.far_trees.change(i, true, state.y)
		world.bodies.renew(key)


func _scorch(i: int) -> void:
	var key := world.trees.damage_key(i)
	var hurt: Vector3 = world.damage.cell(key).trees.get(i, Vector3.ZERO)
	if hurt.y > 0.5:
		return
	hurt.y = 1.0
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.trees[i] = hurt)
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
		if hit.is_empty():
			continue
		world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.crushed.merge(hit, true))
		world.structures.crush_runs(key, hit)
		world.bodies.renew(key)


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
			var place := _transform(xform, o)
			var to := _thrown(place, off, radius) if thrown else _knocked(name, place, off, radius)
			world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.toppled[i] = to)
			if name.begins_with("lamp"):
				world.lamps.knock_out(place.origin)
			var rid := world.structures.instance_of(key, i)
			if rid.is_valid():
				RenderingServer.instance_geometry_set_material_override(rid, world.materials.prop_dead.get_rid())
				_move(rid, place, to, 1.1 if thrown else (0.9 if TALL.has(name) else 0.18), 2.2 if thrown else 0.0)


static func _transform(xform: PackedFloat32Array, o: int) -> Transform3D:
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


func _move(rid: RID, from: Transform3D, to: Transform3D, length: float, hop: float) -> void:
	var m := Move.new()
	m.rid = rid
	m.from = from
	m.to = to
	m.length = length
	m.hop = hop
	_moves.append(m)


## The renderer reuses its instances, so a cell that goes away takes its moves with it.
func forget(rids: Array[RID]) -> void:
	if _moves.is_empty():
		return
	for i in range(_moves.size() - 1, -1, -1):
		if rids.has(_moves[i].rid):
			_moves.remove_at(i)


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
	var place := _transform(xform, row * 12)
	var key := int((place.origin.z + WorldData.HALF) / 128.0) * 64 + int((place.origin.x + WorldData.HALF) / 128.0)
	var before: float = world.damage.cell(key).burnt.get(row, 0.0)
	var now := minf(before + amount, 1.0)
	if is_equal_approx(before, now):
		return
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.burnt[row] = now)
	world.structures.set_burnt(key, row, now)
	world.far_town.set_burnt(row, now)
	if now >= 0.3:
		var k := (t["object_kind"] as PackedInt32Array)[row] * 4
		var spread := Vector3(minf(size[k], 16.0) * 0.32, 1.2, minf(size[k + 1], 16.0) * 0.32)
		fires.add(place.origin + Vector3.UP * minf(size[k + 2] * 0.72, 9.0), spread, 90.0 * now, 240.0)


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
			var rid := world.structures.instance_of(key, i)
			if rid.is_valid():
				RenderingServer.instance_geometry_set_material_override(rid, world.materials.prop_burnt.get_rid())
			if world.kit.names[kind].begins_with("lamp"):
				world.lamps.knock_out(Vector3(xform[o + 3], 0, xform[o + 11]))
			if vehicle:
				fires.add(Vector3(xform[o + 3], xform[o + 7] + 0.9, xform[o + 11]), Vector3(0.9, 0.5, 0.9), 45.0, 120.0)


func _wet(position: Vector3) -> bool:
	return world.get_water_depth(position.x, position.z) > 0.35
