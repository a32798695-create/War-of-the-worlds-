class_name StructureLayer
extends WorldLayer
## Buildings, vehicles, street furniture, fences and walls.
##
## Each 64 m cell is one mesh with two levels of detail (StructureBuilder). The few objects
## right around the viewer, and those that are being knocked over, are drawn on their own at
## full detail while their merged copy is hidden (WorldStateMap). Farther away and for all
## shadows of buildings the ready-made tiles of WorldFarTown take over.

## Lod bias that forces the finer or the coarser level, whatever the screen size.
const FINE := 1e6
const COARSE := 1e-6
const NEAR_SLACK := 4.0
## Seconds a house takes to come down.
const FALL_SECONDS := 1.9
## Too small for their shadow to be missed.
const NO_SHADOW: Array[String] = ["gate_small", "sign_street", "sign_arm", "washing_line", "sign_bus", "litter_bin"]

class Cell:
	var rows := PackedInt32Array()
	var spots := PackedVector4Array()
	var keep: Array[ArrayMesh] = []
	var rids: Array[RID] = []
	## Only the first of the instances has levels.
	var solid := RID()
	var fine := true
	var height := 0.0
	## What its houses hide, and where that is.
	var occluder := RID()
	var shade := RID()

## An object that is drawn on its own.
class Single:
	var rid: RID
	var key := 0
	## Being moved: from, to, and the time it takes.
	var from: Transform3D
	var to: Transform3D
	var time := -1.0
	var length := 1.0
	var hop := 0.0
	## Waits until its cell has been merged anew.
	var pinned := false
	## What is drawn instead of its own model: a house that stands open. It stays until close().
	var shell: Mesh

var world: ValleyWorld
var builder := StructureBuilder.new()
var cells: Dictionary[int, Cell] = {}
## Objects closer than this are drawn at full detail.
var near_reach := 30.0
## Cells closer than this use the finer merged level.
var mid_reach := 95.0

var _singles: Dictionary[int, Single] = {}
var _scenario := RID()
var _last := Vector3(INF, 0, INF)
var _stale: Dictionary[int, bool] = {}
var _task := -1
var _task_key := -1
var _fresh: StructureBuilder.Payload


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = StructureBuilder.CELL
	reach = 200.0
	slack = 40.0
	priority = 1.0
	essential = true
	_scenario = world.get_world_3d().scenario


func apply_settings() -> void:
	near_reach = world.levels.object_near
	world.kit.light = world.levels.light_twins
	mid_reach = world.levels.cell_mid
	reach = world.levels.cell_reach
	_last = Vector3(INF, 0, INF)


func wants(key: int) -> bool:
	if builder.rows_of.has(key):
		return true
	var start: PackedInt32Array = world.data.tables["run_start"]
	var k := StructureBuilder.wide(key)
	return start[k + 1] > start[k]


func build(key: int) -> Variant:
	return builder.build(key)


func commit(key: int, payload: Variant, _until: int) -> bool:
	_put(key, payload as StructureBuilder.Payload)
	return true


func _put(key: int, p: StructureBuilder.Payload) -> void:
	var c := Cell.new()
	c.rows = p.rows
	c.spots = p.spots
	c.height = p.box.position.y + p.box.size.y * 0.5
	var at := corner(key)
	var place := Transform3D(Basis.IDENTITY, Vector3(at.x, 0, at.y))
	for part: Array in [[p.solid, world.materials.structure], [p.lace, world.materials.fence], [p.strips, world.materials.strip]]:
		var mesh: ArrayMesh = part[0]
		if mesh == null:
			continue
		var rid := RenderingServer.instance_create2(mesh.get_rid(), _scenario)
		RenderingServer.instance_set_transform(rid, place)
		RenderingServer.instance_set_custom_aabb(rid, p.box)
		RenderingServer.instance_geometry_set_material_override(rid, (part[1] as ShaderMaterial).get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if mesh == p.strips else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		if mesh == p.strips:
			RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, world.levels.fence_shadow + 32.0, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
		c.keep.append(mesh)
		c.rids.append(rid)
		if mesh != p.strips:
			c.solid = rid if not c.solid.is_valid() else c.solid
	_shade(c, p)
	cells[key] = c
	var opened := world.objects.opened_in(key)
	for row in opened:
		_single(row, key, opened[row])
	c.fine = not _is_near(key, c)
	_set_level(key, c)
	world.state_map.set_cell(key, true)
	world.far_town.renew()
	_last = Vector3(INF, 0, INF)


func _shade(c: Cell, p: StructureBuilder.Payload) -> void:
	if c.occluder.is_valid():
		RenderingServer.free_rid(c.shade)
		RenderingServer.free_rid(c.occluder)
		c.shade = RID()
		c.occluder = RID()
	if not p.occluder_faces.is_empty():
		c.occluder = RenderingServer.occluder_create()
		RenderingServer.occluder_set_mesh(c.occluder, p.occluder_points, p.occluder_faces)
		c.shade = RenderingServer.instance_create2(c.occluder, _scenario)


## A house of this cell has been opened or closed: what is hidden behind its houses changes.
func shade_anew(key: int) -> void:
	if cells.has(key):
		_shade(cells[key], builder.shade(key))


func _is_near(key: int, c: Cell) -> bool:
	var at := corner(key)
	var eye := world.eye
	return Vector3(maxf(maxf(at.x - eye.x, eye.x - at.x - cell), 0.0), maxf(absf(c.height - eye.y) - 12.0, 0.0), maxf(maxf(at.y - eye.z, eye.z - at.y - cell), 0.0)).length() < mid_reach


func _set_level(key: int, c: Cell) -> void:
	var fine := _is_near(key, c)
	if fine == c.fine:
		return
	c.fine = fine
	for i in c.keep.size():
		RenderingServer.instance_geometry_set_lod_bias(c.rids[i], FINE if fine else COARSE)


func drop(key: int) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	cells.erase(key)
	_stale.erase(key)
	world.state_map.set_cell(key, false)
	world.far_town.renew()
	for row in c.rows:
		_release(row)
	_free(c)


func _free(c: Cell) -> void:
	for rid in c.rids:
		RenderingServer.free_rid(rid)
	if c.occluder.is_valid():
		RenderingServer.free_rid(c.shade)
		RenderingServer.free_rid(c.occluder)


func release() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for row: int in _singles.keys():
		_release(row)


# --- Single objects ---------------------------------------------------------------------------------

func update(_focus: Vector3, delta: float) -> void:
	_renew()
	if world.eye.distance_squared_to(_last) > 2.25:
		_last = world.eye
		_survey()
	for row: int in _singles:
		var s := _singles[row]
		if s.time < 0.0:
			continue
		s.time += delta
		var t := minf(s.time / s.length, 1.0)
		var now := s.from.interpolate_with(s.to, t * t if s.hop <= 0.0 else t)
		now.origin.y += s.hop * 4.0 * t * (1.0 - t)
		RenderingServer.instance_set_transform(s.rid, s.to if t >= 1.0 else now)
		if t >= 1.0:
			s.time = -1.0
			renew(s.key)


## Who is close enough to be drawn alone, and which cells show their finer level.
func _survey() -> void:
	var eye := world.eye
	var close: Dictionary[int, bool] = {}
	for key: int in cells:
		var c := cells[key]
		_set_level(key, c)
		if not c.fine:
			continue
		var at := corner(key)
		if at.x - eye.x > near_reach + 30.0 or eye.x - at.x > near_reach + cell + 30.0 or at.y - eye.z > near_reach + 30.0 or eye.z - at.y > near_reach + cell + 30.0:
			continue
		for i in c.rows.size():
			var p := c.spots[i]
			var gap := Vector3(p.x - eye.x, (p.y - eye.y) * 0.8, p.z - eye.z).length() - p.w
			if gap < near_reach or (gap < near_reach + NEAR_SLACK and _singles.has(c.rows[i])):
				close[c.rows[i]] = true
				if not _singles.has(c.rows[i]):
					_single(c.rows[i], key)
	for row: int in _singles.keys():
		var s := _singles[row]
		if not close.has(row) and not s.pinned and s.time < 0.0 and s.shell == null:
			_release(row)


func _single(row: int, key: int, shell: Mesh = null) -> Single:
	if _singles.has(row):
		return _singles[row]
	var t := world.data.tables
	var kind := (t["object_kind"] as PackedInt32Array)[row]
	var mesh := shell if shell != null else world.kit.mesh_for(kind, (t["object_look"] as PackedByteArray)[row * 5 + 4])
	if mesh == null:
		return null
	var hurt: Variant = world.damage.toppled_of(StructureBuilder.wide(key), row)
	var s := Single.new()
	s.key = key
	s.shell = shell
	s.rid = RenderingServer.instance_create2(mesh.get_rid(), _scenario)
	RenderingServer.instance_set_transform(s.rid, builder.place_of(row) if hurt == null else hurt)
	RenderingServer.instance_geometry_set_material_override(s.rid, world.materials.structure_single.get_rid())
	RenderingServer.instance_geometry_set_shader_parameter(s.rid, &"self_", Vector4(row, 0.0 if hurt == null else 1.0, 0, 0))
	var name := world.kit.names[kind]
	# An opened house throws its own shadow, with holes where the sun shines in.
	var shady := shell != null or kind >= world.kit.building_kinds and not NO_SHADOW.has(name) and (hurt != null or not WorldFarTown.HAS.has(name))
	RenderingServer.instance_geometry_set_cast_shadows_setting(s.rid, RenderingServer.SHADOW_CASTING_SETTING_ON if shady else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	_singles[row] = s
	world.state_map.set_alone(row, true)
	return s


func _release(row: int) -> void:
	if not _singles.has(row):
		return
	RenderingServer.free_rid(_singles[row].rid)
	_singles.erase(row)
	world.state_map.set_alone(row, false)


## A thing has gone somewhere else: from now on nothing of it is drawn here. Its copy in the
## merged cell stays hidden until that has been merged without it.
func forget(row: int) -> void:
	if _singles.has(row):
		RenderingServer.free_rid(_singles[row].rid)
		_singles.erase(row)
	var at := builder.place_of(row).origin
	var key := StructureBuilder.cell_of(at.x, at.z)
	if cells.has(key):
		var i := cells[key].rows.find(row)
		if i >= 0:
			cells[key].spots[i] = StructureBuilder.NOWHERE
	renew(key)


## A house is drawn with this shell from now on, whatever the distance.
func open(row: int, key: int, shell: Mesh) -> void:
	_release(row)
	_single(row, key, shell)


func close(row: int) -> void:
	_release(row)
	var at := builder.place_of(row).origin
	var key := StructureBuilder.cell_of(at.x, at.z)
	if cells.has(key):
		# Drawn alone at once, so that nobody sees it change; the next survey sorts it out.
		_single(row, key)
		_last = Vector3(INF, 0, INF)


# --- Damage ------------------------------------------------------------------------------------------

## An object is pushed over or thrown to a new place; WorldDamage already knows where.
func move(row: int, from: Transform3D, to: Transform3D, seconds: float, hop: float) -> void:
	var key := StructureBuilder.cell_of(from.origin.x, from.origin.z)
	if not cells.has(key):
		return
	var s := _single(row, key)
	if s == null:
		return
	s.from = from
	s.to = to
	s.time = 0.0
	s.length = seconds
	s.hop = hop
	s.pinned = true
	world.state_map.set_moved(row)
	RenderingServer.instance_geometry_set_cast_shadows_setting(s.rid, RenderingServer.SHADOW_CASTING_SETTING_ON)
	RenderingServer.instance_geometry_set_shader_parameter(s.rid, &"self_", Vector4(row, 1.0, 0, 0))


## A house comes down: it sinks and leans while its ruin, which WorldDamage already asks for,
## appears around it. A little narrower than its own walls, so the two never flicker.
func fall(row: int, place: Transform3D, height: float) -> void:
	var key := StructureBuilder.cell_of(place.origin.x, place.origin.z)
	if not cells.has(key):
		return
	var s := _single(row, key)
	if s != null:
		var lean := Basis(Vector3.FORWARD.rotated(Vector3.UP, row * 2.4), 0.13)
		s.from = place.scaled_local(Vector3(0.965, 1.0, 0.965))
		s.to = Transform3D(lean * s.from.basis, place.origin + Vector3.DOWN * height * 1.04)
		s.time = 0.0
		s.length = FALL_SECONDS
		s.hop = 0.0
		s.pinned = true
		RenderingServer.instance_geometry_set_shader_parameter(s.rid, &"self_", Vector4(row, 1.0, 0, 0))
	renew(key)


## Something in the cell has changed for good: merge it again.
func renew(key: int) -> void:
	if cells.has(key):
		_stale[key] = true


## The four cells of a 128 m cell of the tables.
func renew_wide(key: int) -> void:
	for part: int in [0, 1, StructureBuilder.SIDE, StructureBuilder.SIDE + 1]:
		renew(key / 64 * 2 * StructureBuilder.SIDE + key % 64 * 2 + part)


func _renew() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if cells.has(_task_key):
			_free(cells[_task_key])
			_put(_task_key, _fresh)
			for row in _fresh.rows:
				if _singles.has(row) and _singles[row].time < 0.0:
					_singles[row].pinned = false
		_fresh = null
	if not _stale.is_empty():
		_task_key = _stale.keys()[0]
		_stale.erase(_task_key)
		var key := _task_key
		_task = WorkerThreadPool.add_task(func() -> void: _fresh = builder.build(key), true, "world cell again")
