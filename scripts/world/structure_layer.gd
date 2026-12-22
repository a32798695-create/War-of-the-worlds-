class_name StructureLayer
extends WorldLayer
## Buildings, vehicles, street furniture, fences and walls: one renderer instance per
## object (identical neighbours are batched by the renderer), one MultiMesh per kind of
## fence and cell, one occluder per cell.

const NEAR_RUNS: Array[String] = ["panel", "picket", "railing", "wire", "post_rail", "chain", "mesh_fence", "guardrail"]

class Cell:
	var first := 0
	## One entry per object of the cell; unset where the object is drawn elsewhere.
	var objects: Array[RID] = []
	var run_meshes: Array[RID] = []
	var run_instances: Array[RID] = []
	## Which fence piece (row of run_data) each MultiMesh instance is.
	var run_rows: Array[PackedInt32Array] = []
	var occluder := RID()
	var occluder_instance := RID()
	var done := 0

class Payload:
	var first := 0
	var meshes: Array[RID] = []
	var places: Array[Transform3D] = []
	## 0 whole, 1 knocked over, 2 burnt.
	var harm := PackedByteArray()
	var looks: PackedVector4Array = []
	var states: PackedVector4Array = []
	var kinds := PackedInt32Array()
	var run_kinds := PackedInt32Array()
	var run_buffers: Array[PackedFloat32Array] = []
	var run_rows: Array[PackedInt32Array] = []
	var box := AABB()
	var occluder_points := PackedVector3Array()
	var occluder_faces := PackedInt32Array()

var world: ValleyWorld
var cells: Dictionary[int, Cell] = {}

var _pool: Array[RID] = []
var _scenario := RID()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	reach = 448.0
	slack = 48.0
	priority = 1.0
	essential = true
	_scenario = world.get_world_3d().scenario


func wants(key: int) -> bool:
	var t := world.data.tables
	return t["object_start"][key + 1] > t["object_start"][key] or t["run_start"][key + 1] > t["run_start"][key]


func build(key: int) -> Variant:
	var t := world.data.tables
	var out := Payload.new()
	var damage := world.damage.cell(key)
	var xform: PackedFloat32Array = t["object_xform"]
	var look: PackedByteArray = t["object_look"]
	var kinds: PackedInt32Array = t["object_kind"]
	var start: PackedInt32Array = t["object_start"]
	out.first = start[key]
	for i in range(start[key], start[key + 1]):
		var kind := kinds[i]
		var mesh: ArrayMesh = null if world.kit.resident[kind] else world.kit.mesh_for(kind, look[i * 5 + 4])
		out.kinds.append(kind)
		out.meshes.append(mesh.get_rid() if mesh != null else RID())
		var o := i * 12
		var place := Transform3D(Vector3(xform[o], xform[o + 4], xform[o + 8]), Vector3(xform[o + 1], xform[o + 5], xform[o + 9]), Vector3(xform[o + 2], xform[o + 6], xform[o + 10]), Vector3(xform[o + 3], xform[o + 7], xform[o + 11]))
		out.places.append(damage.toppled.get(i, place))
		out.harm.append(2 if damage.burnt.has(i) else (1 if damage.toppled.has(i) else 0))
		out.looks.append(Vector4(look[i * 5], look[i * 5 + 1], look[i * 5 + 2], look[i * 5 + 3]))
		out.states.append(Vector4(look[i * 5 + 4] / 255.0, damage.burnt.get(i, 0.0), 0, 0))
	_build_runs(key, out, damage)
	_build_occluder(key, out)
	return out


func _build_runs(key: int, out: Payload, damage: WorldDamage.CellDamage) -> void:
	var t := world.data.tables
	var rows: PackedFloat32Array = t["run_data"]
	var start: PackedInt32Array = t["run_start"]
	var slot: Dictionary[int, int] = {}
	for i in range(start[key], start[key + 1]):
		var o := i * 5
		var kind := int(rows[o])
		if world.kit.run_meshes[kind] == null:
			continue
		if not slot.has(kind):
			slot[kind] = out.run_kinds.size()
			out.run_kinds.append(kind)
			out.run_buffers.append(PackedFloat32Array())
			out.run_rows.append(PackedInt32Array())
		var c := cos(rows[o + 3])
		var s := sin(rows[o + 3])
		var l := rows[o + 4]
		var seed_ := fposmod(sin(rows[o + 1] * 12.9898 + rows[o + 2] * 78.233) * 43758.5453, 1.0)
		out.run_buffers[slot[kind]].append_array(PackedFloat32Array([c * l, 0, s, rows[o + 1], 0, 1, 0, 0, -s * l, 0, c, rows[o + 2], seed_, damage.crushed.get(i, 0.0), 0, 0]))
		out.run_rows[slot[kind]].append(i)
	var at := corner(key)
	var span := world.height_span(at, cell)
	out.box = AABB(Vector3(at.x - 3.0, span.x - 6.0, at.y - 3.0), Vector3(cell + 6.0, span.y - span.x + 16.0, cell + 6.0))


## Slightly shrunken boxes, so nothing beside or above a roof is ever hidden by mistake.
func _build_occluder(key: int, out: Payload) -> void:
	var at := corner(key)
	var list := world.ground.blockers(Vector3(at.x + cell * 0.5, 0, at.y + cell * 0.5), cell * 0.5)
	for o in range(0, list.size(), 6):
		if list[o] < at.x or list[o] >= at.x + cell or list[o + 1] < at.y or list[o + 1] >= at.y + cell:
			continue
		var base := world.data.ground(list[o], list[o + 1])
		var tall := list[o + 5] - base
		if list[o + 2] < 2.2 or list[o + 3] < 2.2 or tall < 3.5:
			continue
		var c := cos(list[o + 4])
		var s := sin(list[o + 4])
		var hw := list[o + 2] - 0.35
		var hd := list[o + 3] - 0.35
		var n := out.occluder_points.size()
		for y: float in [base - 0.5, base + tall * 0.58]:
			for q: Vector2 in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
				out.occluder_points.append(Vector3(list[o] + q.x * c + q.y * s, y, list[o + 1] - q.x * s + q.y * c))
		for f: int in [0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7, 4, 5, 6, 4, 6, 7]:
			out.occluder_faces.append(n + f)


func commit(key: int, payload: Variant, until: int) -> bool:
	var p := payload as Payload
	var c: Cell = cells.get(key)
	if c == null:
		c = Cell.new()
		c.first = p.first
		cells[key] = c
	var kit := world.kit
	while c.done < p.meshes.size():
		if (c.done & 7) == 7 and Time.get_ticks_usec() > until:
			return false
		c.objects.append(_place(p, c.done, kit))
		c.done += 1
	while c.run_instances.size() < p.run_kinds.size():
		if Time.get_ticks_usec() > until:
			return false
		_place_runs(p, c, c.run_instances.size())
	if not p.occluder_faces.is_empty() and not c.occluder.is_valid():
		c.occluder = RenderingServer.occluder_create()
		RenderingServer.occluder_set_mesh(c.occluder, p.occluder_points, p.occluder_faces)
		c.occluder_instance = RenderingServer.instance_create2(c.occluder, _scenario)
	return true


func _place(p: Payload, i: int, kit: WorldKit) -> RID:
	if not p.meshes[i].is_valid():
		return RID()
	var kind := p.kinds[i]
	var building := kind < kit.building_kinds
	var rid: RID
	if _pool.is_empty():
		rid = RenderingServer.instance_create2(p.meshes[i], _scenario)
	else:
		rid = _pool.pop_back()
		RenderingServer.instance_set_base(rid, p.meshes[i])
		RenderingServer.instance_set_scenario(rid, _scenario)
	RenderingServer.instance_set_transform(rid, p.places[i])
	var material := world.materials.structure
	if not building:
		material = [world.materials.prop, world.materials.prop_dead, world.materials.prop_burnt][p.harm[i]]
	RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_ON if kit.casts[kind] else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, WorldFarTown.SWAP if building else kit.reach[kind] * world.detail_scale, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	if building:
		RenderingServer.instance_geometry_set_shader_parameter(rid, &"look", p.looks[i])
		RenderingServer.instance_geometry_set_shader_parameter(rid, &"state", p.states[i])
	return rid


func _place_runs(p: Payload, c: Cell, i: int) -> void:
	var kind := p.run_kinds[i]
	var name := world.kit.run_names[kind]
	var count := p.run_rows[i].size()
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(mm, world.kit.run_meshes[kind].get_rid())
	RenderingServer.multimesh_allocate_data(mm, count, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	RenderingServer.multimesh_set_buffer(mm, p.run_buffers[i])
	RenderingServer.multimesh_set_custom_aabb(mm, p.box)
	var rid := RenderingServer.instance_create2(mm, _scenario)
	RenderingServer.instance_set_custom_aabb(rid, p.box)
	RenderingServer.instance_geometry_set_material_override(rid, (world.materials.hedge if world.kit.run_leafy[kind] else world.materials.run).get_rid())
	var thin := NEAR_RUNS.has(name)
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF if name in ["wire", "chain", "mesh_fence", "track"] else RenderingServer.SHADOW_CASTING_SETTING_ON)
	if thin:
		RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, 250.0 * world.detail_scale + 64.0, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	c.run_meshes.append(mm)
	c.run_instances.append(rid)
	c.run_rows.append(p.run_rows[i])


func drop(key: int) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	cells.erase(key)
	world.impacts.forget(c.objects)
	for rid in c.objects:
		if not rid.is_valid():
			continue
		if _pool.size() < 1200:
			RenderingServer.instance_set_scenario(rid, RID())
			_pool.append(rid)
		else:
			RenderingServer.free_rid(rid)
	for rid in c.run_instances + c.run_meshes:
		RenderingServer.free_rid(rid)
	if c.occluder.is_valid():
		RenderingServer.free_rid(c.occluder_instance)
		RenderingServer.free_rid(c.occluder)


func release() -> void:
	for rid in _pool:
		RenderingServer.free_rid(rid)
	_pool.clear()


# --- Damage ------------------------------------------------------------------------------------------

## The renderer instance of an object, if its cell is loaded.
func instance_of(key: int, object: int) -> RID:
	var c: Cell = cells.get(key)
	if c == null or object - c.first >= c.objects.size():
		return RID()
	return c.objects[object - c.first]


func set_burnt(key: int, object: int, amount: float) -> void:
	var rid := instance_of(key, object)
	if rid.is_valid():
		RenderingServer.instance_geometry_set_shader_parameter(rid, &"state", Vector4(world.data.tables["object_look"][object * 5 + 4] / 255.0, amount, 0, 0))


func crush_runs(key: int, rows: Dictionary) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	for k in c.run_rows.size():
		var list := c.run_rows[k]
		for i in list.size():
			if rows.has(list[i]):
				var seed_ := RenderingServer.multimesh_instance_get_custom_data(c.run_meshes[k], i).r
				RenderingServer.multimesh_instance_set_custom_data(c.run_meshes[k], i, Color(seed_, rows[list[i]], 0, 0))
