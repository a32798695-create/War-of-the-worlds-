class_name TreeLayer
extends WorldLayer
## Trees and shrubs near the focus as single renderer instances (equal ones are batched),
## each with its own level of detail. They fade into the pictures of FarTreeLayer.

const FALL_SECONDS := 1.9

class Payload:
	var rows := PackedInt32Array()
	var meshes: Array[RID] = []
	var places: Array[Transform3D] = []
	var burns := PackedFloat32Array()

class Cell:
	var rows := PackedInt32Array()
	var items: Array[RID] = []

class Fall:
	var rid: RID
	var from: Transform3D
	var axis: Vector3
	var time := 0.0
	var angle := PI * 0.5

var world: ValleyWorld
var swap := 130.0
var cells: Dictionary[int, Cell] = {}

var _pool: Array[RID] = []
var _scenario := RID()
var _falls: Array[Fall] = []


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = VegForest.CELL
	priority = 0.9
	essential = true
	_scenario = world.get_world_3d().scenario
	set_swap(swap)


func set_swap(distance: float) -> void:
	swap = distance
	reach = swap + 8.0
	slack = 26.0


func wants(key: int) -> bool:
	return world.forest.start[key + 1] > world.forest.start[key]


func build(key: int) -> Variant:
	var forest := world.forest
	var out := Payload.new()
	var hurt := world.damage.cell(_wide(key)).trees
	for i in range(forest.start[key], forest.start[key + 1]):
		var mesh := forest.mesh_of(i)
		if mesh == null:
			continue
		var place := forest.stand(i)
		if hurt.has(i):
			place = lying(place, hurt[i], 1.0)
		out.rows.append(i)
		out.meshes.append(mesh.get_rid())
		out.places.append(place)
		out.burns.append(hurt[i].y if hurt.has(i) else 0.0)
	return out


## Damage is kept by 128 m cell.
func _wide(key: int) -> int:
	return (key / VegForest.SIDE / 2) * 64 + key % VegForest.SIDE / 2


## Cell of WorldDamage that a tree belongs to.
func damage_key(row: int) -> int:
	var at := world.forest.spot(row)
	return _wide(world.forest.cell_of(at.x, at.y))


## Transform of a tree that has fallen toward (hurt.x, hurt.z); amount 0..1.
static func lying(place: Transform3D, hurt: Vector3, amount: float) -> Transform3D:
	var push := Vector3(hurt.x, 0, hurt.z)
	if push.length_squared() < 0.01:
		return place
	var axis := Vector3.UP.cross(push.normalized()).normalized()
	var turn := Basis(axis, deg_to_rad(86.0) * amount)
	return Transform3D(turn * place.basis, place.origin + Vector3.UP * 0.25 * amount)


func commit(key: int, payload: Variant, until: int) -> bool:
	var p := payload as Payload
	var c: Cell = cells.get(key)
	if c == null:
		c = Cell.new()
		c.rows = p.rows
		cells[key] = c
	while c.items.size() < p.rows.size():
		var i := c.items.size()
		if (i & 7) == 7 and Time.get_ticks_usec() > until:
			return false
		c.items.append(_place(p.rows[i], p.meshes[i], p.places[i], p.burns[i]))
	return true


func _place(row: int, mesh: RID, place: Transform3D, burn: float) -> RID:
	var rid: RID
	if _pool.is_empty():
		rid = RenderingServer.instance_create2(mesh, _scenario)
		RenderingServer.instance_set_layer_mask(rid, 1 << 1)
		RenderingServer.instance_set_extra_visibility_margin(rid, 1.5)
	else:
		rid = _pool.pop_back()
		RenderingServer.instance_set_base(rid, mesh)
		RenderingServer.instance_set_scenario(rid, _scenario)
	RenderingServer.instance_set_transform(rid, place)
	RenderingServer.instance_geometry_set_material_override(rid, (world.materials.tree_burnt if burn > 0.3 else world.materials.tree).get_rid())
	var far := world.forest.far_row[world.forest.kind_of(row)] >= 0
	RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, swap + 14.0 if far else minf(VegForest.SHRUB_REACH * world.detail_scale, swap + 14.0), 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	return rid


func drop(key: int) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	cells.erase(key)
	for rid in c.items:
		for k in range(_falls.size() - 1, -1, -1):
			if _falls[k].rid == rid:
				_falls.remove_at(k)
		if _pool.size() < 1500:
			RenderingServer.instance_set_scenario(rid, RID())
			_pool.append(rid)
		else:
			RenderingServer.free_rid(rid)


func release() -> void:
	for rid in _pool:
		RenderingServer.free_rid(rid)
	_pool.clear()
	_falls.clear()


func instance_of(row: int) -> RID:
	var at := world.forest.spot(row)
	var c: Cell = cells.get(world.forest.cell_of(at.x, at.y))
	if c == null:
		return RID()
	var i := c.rows.bsearch(row)
	return c.items[i] if i < c.items.size() and c.rows[i] == row else RID()


## A tree starts to fall toward `push`; big ones take longer.
func fell(row: int, push: Vector3) -> void:
	var rid := instance_of(row)
	if not rid.is_valid():
		return
	var f := Fall.new()
	f.rid = rid
	f.from = world.forest.stand(row)
	f.axis = push
	_falls.append(f)


func scorch(row: int) -> void:
	var rid := instance_of(row)
	if rid.is_valid():
		RenderingServer.instance_geometry_set_material_override(rid, world.materials.tree_burnt.get_rid())


func update(_focus: Vector3, delta: float) -> void:
	for k in range(_falls.size() - 1, -1, -1):
		var f := _falls[k]
		f.time += delta
		var t := minf(f.time / FALL_SECONDS, 1.0)
		# Slow to give way, fast at the end, a short bounce on the ground.
		var amount := t * t * t
		if t >= 1.0:
			var b := (f.time - FALL_SECONDS) / 0.6
			amount = 1.0 - 0.035 * sin(minf(b, 1.0) * PI)
			if b >= 1.0:
				amount = 1.0
				_falls.remove_at(k)
		RenderingServer.instance_set_transform(f.rid, lying(f.from, f.axis, amount))
