class_name WorldObjects
extends RefCounted
## The things of the tables one by one: finds a parked car, takes it out of the world when
## somebody drives off with it, puts it down where it stops, opens a house to walk into.
##
## Everything is merged and streamed by row (StructureLayer, BodyLayer, WorldGround), so taking a
## row out means telling each of them. What is put down again is drawn and felt from here.
## Main thread only; workers read what they need from WorldDamage and WorldGround.

## So many can stand somewhere else at the same time. Beyond that the one farthest from the
## camera is gone for good.
const MOST := WorldGround.EXTRAS
## Drawn alone in full detail up to StructureLayer.near_reach, plain up to the reach of the cells.
const STEP := 2.0
enum Show { NOTHING, PLAIN, FINE }

class Placed:
	var row := 0
	var at := Transform3D.IDENTITY
	var wrecked := false
	var body := RID()
	var box := RID()
	var rid := RID()
	var show := Show.NOTHING
	## Place in the extra boxes of WorldGround.
	var slot := -1

var world: ValleyWorld

## Rows that no longer stand where the tables have them.
var _gone: Dictionary[int, bool] = {}
var _placed: Dictionary[int, Placed] = {}
## Opened houses: row -> the shell that is drawn.
var _open: Dictionary[int, Mesh] = {}
## 128 m cell -> kind -> rows. Filled where somebody has asked.
var _index: Dictionary[int, Dictionary] = {}
## Plain models with two levels for things put down, by name.
var _plain: Dictionary[String, ArrayMesh] = {}
var _last := Vector3(INF, 0, INF)


func _init(p_world: ValleyWorld) -> void:
	world = p_world


# --- Asking ------------------------------------------------------------------------------------------

func find(kinds: Array[StringName], center: Vector3, radius: float) -> Array[WorldObject]:
	var xform: PackedFloat32Array = world.data.tables["object_xform"]
	var rows: Array[Vector2] = []
	var limit := radius * radius
	# A thing belongs to the cell its middle lies in.
	for key in WorldImpacts.keys_round(center, radius):
		var here := _kinds_in(key)
		for kind: Variant in here.keys() if kinds.is_empty() else kinds:
			for row: int in here.get(kind, PackedInt32Array()):
				var far := Vector2(xform[row * 12 + 3] - center.x, xform[row * 12 + 11] - center.z).length_squared()
				if far <= limit and not _gone.has(row):
					rows.append(Vector2(far, row))
	for row: int in _placed:
		var at := _placed[row].at.origin
		var far := Vector2(at.x - center.x, at.z - center.z).length_squared()
		if far <= limit and (kinds.is_empty() or kinds.has(StringName(_name(row)))):
			rows.append(Vector2(far, row))
	rows.sort()
	var out: Array[WorldObject] = []
	for pair in rows:
		out.append(describe(int(pair.y)))
	return out


## What stands there under this number now, or null.
func describe(row: int) -> WorldObject:
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	if row < 0 or row >= kinds.size() or (_gone.has(row) and not _placed.has(row)):
		return null
	var kind := kinds[row]
	var size: PackedFloat32Array = world.data.tables["kind_size"]
	var out := WorldObject.new()
	out.id = row
	out.kind = StringName(world.kit.names[kind])
	out.look = (world.data.tables["object_look"] as PackedByteArray).slice(row * 5, row * 5 + 5)
	out.model = StringName(world.kit.model_name(kind, out.look[4]))
	out.size = Vector3(size[kind * 4], size[kind * 4 + 2], size[kind * 4 + 1])
	out.place = world.structures.builder.place_of(row)
	var hurt := world.damage.of(_home(row), row)
	out.burnt = hurt.burnt
	if _placed.has(row):
		out.moved = true
		out.place = _placed[row].at
		out.wrecked = _placed[row].wrecked
	elif hurt.toppled != null:
		out.wrecked = true
		out.place = hurt.toppled
	out.wrecked = out.wrecked or hurt.fallen
	return out


## Whether a row no longer stands where the tables have it.
func is_gone(row: int) -> bool:
	return _gone.has(row)


func _name(row: int) -> String:
	return world.kit.names[(world.data.tables["object_kind"] as PackedInt32Array)[row]]


## The 128 m cell the tables have it in.
func _home(row: int) -> int:
	var xform: PackedFloat32Array = world.data.tables["object_xform"]
	return WorldImpacts.key_at(xform[row * 12 + 3], xform[row * 12 + 11])


func _kinds_in(key: int) -> Dictionary:
	if not _index.has(key):
		var here := {}
		var start: PackedInt32Array = world.data.tables["object_start"]
		for row in range(start[key], start[key + 1]):
			var kind := StringName(_name(row))
			var list: PackedInt32Array = here.get(kind, PackedInt32Array())
			list.append(row)
			here[kind] = list
		_index[key] = here
	return _index[key]


# --- Taking and putting down ---------------------------------------------------------------------------

func take(row: int) -> bool:
	var it := describe(row)
	if it == null or _is_building(row) or world.kit.resident[(world.data.tables["object_kind"] as PackedInt32Array)[row]]:
		return false
	if _placed.has(row):
		_lift(row)
	else:
		_vanish(row)
	return true


func put(row: int, at: Transform3D, wrecked := false) -> bool:
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	if row < 0 or row >= kinds.size() or _is_building(row) or not at.origin.is_finite():
		return false
	if (world.data.tables["kind_size"] as PackedFloat32Array)[kinds[row] * 4] <= 0.0:
		return false
	if _placed.has(row):
		_lift(row)
	elif not _gone.has(row):
		_vanish(row)
	if _placed.size() >= MOST:
		_lift(_farthest())
	var size: PackedFloat32Array = world.data.tables["kind_size"]
	var k := kinds[row] * 4
	var half := Vector3(size[k], size[k + 2], size[k + 1]) * 0.5
	var p := Placed.new()
	p.row = row
	p.at = at
	p.wrecked = wrecked
	# A wrecked one is flattened by its own transform; the box follows that.
	p.box = PhysicsServer3D.box_shape_create()
	var grown := at.basis.get_scale()
	PhysicsServer3D.shape_set_data(p.box, half * grown)
	p.body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(p.body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(p.body, BodyLayer.LAYER_WORLD)
	PhysicsServer3D.body_set_collision_mask(p.body, 0)
	PhysicsServer3D.body_attach_object_instance_id(p.body, world.get_instance_id())
	var stand := Transform3D(at.basis.orthonormalized(), at.origin)
	PhysicsServer3D.body_add_shape(p.body, p.box, Transform3D(Basis.IDENTITY, Vector3.UP * half.y * grown.y))
	PhysicsServer3D.body_set_state(p.body, PhysicsServer3D.BODY_STATE_TRANSFORM, stand)
	PhysicsServer3D.body_set_space(p.body, world.get_world_3d().space)
	p.slot = world.ground.put_extra(at.origin.x, at.origin.z, half.x * grown.x, half.z * grown.z, stand.basis.get_euler().y, at.origin.y + half.y * 2.0 * grown.y)
	_placed[row] = p
	world.memory.note_put(row, at, wrecked)
	world.navigation.renew(WorldImpacts.key_at(at.origin.x, at.origin.z))
	_last = Vector3(INF, 0, INF)
	return true


## Nothing of it is left at the place the tables have it, near or far.
func _vanish(row: int) -> void:
	_gone[row] = true
	var key := _home(row)
	world.damage.write(key, func(c: WorldDamage.CellDamage) -> void: c.gone[row] = true)
	world.state_map.set_alone(row, true)
	world.state_map.set_moved(row)
	world.structures.forget(row)
	world.bodies.refresh(world.ground.clear_away(world.ground.boxes_of(row, world.structures.builder, false)))
	world.bodies.let_fall_post(key, row)
	world.navigation.renew(key)
	world.memory.note_gone(row)


## Takes up what was put down. The row stays gone.
func _lift(row: int) -> void:
	var p := _placed[row]
	_placed.erase(row)
	PhysicsServer3D.free_rid(p.body)
	PhysicsServer3D.free_rid(p.box)
	if p.rid.is_valid():
		RenderingServer.free_rid(p.rid)
	world.ground.free_extra(p.slot)
	world.memory.forget_put(row)
	world.navigation.renew(WorldImpacts.key_at(p.at.origin.x, p.at.origin.z))


func _farthest() -> int:
	var best := -1
	var far := -1.0
	for row: int in _placed:
		var d := _placed[row].at.origin.distance_squared_to(world.eye)
		if d > far:
			far = d
			best = row
	return best


func _is_building(row: int) -> bool:
	return (world.data.tables["object_kind"] as PackedInt32Array)[row] < world.kit.building_kinds


# --- Machines and fire ------------------------------------------------------------------------------------

## A machine's foot, or something rising out of the ground, meets things that were put down.
func hit(position: Vector3, radius: float, knock: Callable) -> void:
	for row: int in _placed.keys():
		var p := _placed[row]
		var off := Vector2(p.at.origin.x - position.x, p.at.origin.z - position.z)
		if p.wrecked or off.length() > radius + 1.6:
			continue
		put(row, knock.call(_name(row), p.at, off) as Transform3D, true)
		Events.object_hurt.emit(row, world.damage.of(_home(row), row).burnt, true)


## Rows of things put down whose middle lies within the circle.
func placed_near(position: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for row: int in _placed:
		if Vector2(_placed[row].at.origin.x - position.x, _placed[row].at.origin.z - position.z).length() < radius:
			out.append(row)
	return out


func place_of(row: int) -> Transform3D:
	return _placed[row].at if _placed.has(row) else world.structures.builder.place_of(row)


# --- Drawing what was put down --------------------------------------------------------------------------------

func follow(eye: Vector3) -> void:
	if _placed.is_empty() or eye.distance_squared_to(_last) < STEP * STEP:
		return
	_last = eye
	for row: int in _placed:
		var p := _placed[row]
		var far := p.at.origin.distance_to(eye)
		var show_ := Show.NOTHING
		if far < world.structures.near_reach + (StructureLayer.NEAR_SLACK if p.show == Show.FINE else 0.0):
			show_ = Show.FINE
		elif far < world.structures.reach + 60.0:
			show_ = Show.PLAIN
		if show_ != p.show:
			_draw(p, show_)
		if show_ == Show.PLAIN:
			RenderingServer.instance_geometry_set_lod_bias(p.rid, StructureLayer.FINE if far < world.structures.mid_reach else StructureLayer.COARSE)


func _draw(p: Placed, show_: Show) -> void:
	p.show = show_
	if p.rid.is_valid():
		RenderingServer.free_rid(p.rid)
		p.rid = RID()
	if show_ == Show.NOTHING:
		return
	var kind := (world.data.tables["object_kind"] as PackedInt32Array)[p.row]
	var seed_ := (world.data.tables["object_look"] as PackedByteArray)[p.row * 5 + 4]
	var mesh := world.kit.mesh_for(kind, seed_) if show_ == Show.FINE else _plain_of(world.kit.model_name(kind, seed_))
	if mesh == null:
		return
	p.rid = RenderingServer.instance_create2(mesh.get_rid(), world.get_world_3d().scenario)
	RenderingServer.instance_set_transform(p.rid, p.at)
	RenderingServer.instance_geometry_set_material_override(p.rid, world.materials.structure_single.get_rid())
	RenderingServer.instance_geometry_set_shader_parameter(p.rid, &"self_", Vector4(p.row, 1.0 if p.wrecked else 0.0, 0, 0))
	RenderingServer.instance_geometry_set_cast_shadows_setting(p.rid, RenderingServer.SHADOW_CASTING_SETTING_ON)


## The two levels that are merged into the cells, as a mesh of their own.
func _plain_of(model: String) -> ArrayMesh:
	if not _plain.has(model):
		_plain[model] = StructureBuilder.alone(world.kit.part(model))
	return _plain[model]


func dress(instance: GeometryInstance3D, row: int, wrecked: bool) -> void:
	instance.material_override = world.materials.structure_single
	instance.set_instance_shader_parameter(&"self_", Vector4(row if row >= 0 else 65535, 1.0 if wrecked else 0.0, 0, 0))


# --- Houses that are opened ---------------------------------------------------------------------------------------

func open(row: int, shell: Mesh) -> bool:
	if _open.has(row):
		return true
	var it := describe(row)
	if it == null or shell == null or not _is_building(row) or not it.is_sound():
		return false
	var key := StructureBuilder.cell_of(it.place.origin.x, it.place.origin.z)
	if not world.structures.cells.has(key) or not world.bodies.cells.has(StructureBuilder.wide(key)):
		return false
	_open[row] = shell
	world.structures.open(row, key, shell)
	world.state_map.set_moved(row, true)
	_let_through(row, key, true)
	world.ground.shelter(row, Rect2(it.place.origin.x, it.place.origin.z, it.size.x * 0.5, it.size.z * 0.5), it.place.basis.get_euler().y, it.place.origin.y + it.size.y)
	return true


func shut(row: int) -> void:
	if not _open.has(row):
		return
	_open.erase(row)
	var at := world.structures.builder.place_of(row).origin
	var key := StructureBuilder.cell_of(at.x, at.z)
	world.structures.close(row)
	world.state_map.set_moved(row, false)
	_let_through(row, key, false)
	world.ground.unshelter(row)


## Rows of opened houses in a 64 m cell, and what is drawn for them.
func opened_in(key: int) -> Dictionary[int, Mesh]:
	var out: Dictionary[int, Mesh] = {}
	for row: int in _open:
		var at := world.structures.builder.place_of(row).origin
		if StructureBuilder.cell_of(at.x, at.z) == key:
			out[row] = _open[row]
	return out


func _let_through(row: int, key: int, on: bool) -> void:
	var boxes := world.ground.boxes_of(row, world.structures.builder, true)
	world.ground.let_through(boxes, on)
	world.bodies.refresh(boxes)
	world.structures.shade_anew(key)


func release() -> void:
	for row: int in _placed.keys():
		var p := _placed[row]
		PhysicsServer3D.free_rid(p.body)
		PhysicsServer3D.free_rid(p.box)
		if p.rid.is_valid():
			RenderingServer.free_rid(p.rid)
	_placed.clear()
	_open.clear()


func apply_settings() -> void:
	_last = Vector3(INF, 0, INF)
	for row: int in _placed:
		if _placed[row].show == Show.FINE:
			_draw(_placed[row], Show.NOTHING)
