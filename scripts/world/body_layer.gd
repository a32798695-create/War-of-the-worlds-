class_name BodyLayer
extends WorldLayer
## Collision near the focus: the ground as a height field, boxes for buildings, walls and
## large objects, cylinders for trunks. Goes straight to the physics server.

const NODES := 65
const STEP := 2.0
## The ground's shape lies turned by a quarter (see _turned) and is a millimetre wider than its
## cell, so that no ray slips through between two of them.
const TURNED := Basis(Vector3(0, 0, -STEP * 1.00002), Vector3.UP, Vector3(STEP * 1.00002, 0, 0))
const LAYER_WORLD := 1 << 0
const LAYER_PROPS := 1 << 1
const LAYER_VEGETATION := 1 << 6
const LAYER_POSTS := 1 << 9
## Fence kinds that stop a person: half thickness and height.
const SOLID_RUNS: Dictionary[String, Vector2] = {
	"panel": Vector2(0.06, 1.8), "wall_stone": Vector2(0.24, 1.15), "wall_low": Vector2(0.14, 0.66), "wall_brick": Vector2(0.15, 1.85),
	"hedge": Vector2(0.42, 1.7), "hedge_low": Vector2(0.28, 0.95), "hedge_field": Vector2(0.55, 2.0), "railing": Vector2(0.10, 1.25), "chain": Vector2(0.06, 2.5), "mesh_fence": Vector2(0.05, 2.45), "wall_field": Vector2(0.28, 1.2), "guardrail": Vector2(0.12, 0.74),
}

## Small things that stop somebody who runs into them, but are in nobody's way otherwise and
## hide nothing: half width, half depth (0: round) and height.
const POSTS: Dictionary[String, Vector3] = {
	"lamp_street": Vector3(0.10, 0, 5.0), "lamp_old": Vector3(0.12, 0, 3.9), "pole_wood": Vector3(0.16, 0, 7.0), "floodlight": Vector3(0.5, 0.3, 6.0),
	"sign_road": Vector3(0.07, 0, 2.8), "sign_bus": Vector3(0.06, 0, 2.5), "sign_street": Vector3(0.55, 0.05, 0.72), "sign_board": Vector3(1.05, 0.12, 2.1), "notice_board": Vector3(0.95, 0.15, 2.0),
	"bollard": Vector3(0.11, 0, 0.97), "litter_bin": Vector3(0.27, 0, 0.9), "bin_wheeled": Vector3(0.29, 0.36, 1.05), "post_box": Vector3(0.27, 0, 1.5), "junction_box": Vector3(0.42, 0.22, 1.2),
	"bench": Vector3(0.85, 0.28, 0.85), "picnic_table": Vector3(0.9, 0.8, 0.76), "cafe_table": Vector3(0.5, 0.5, 0.8), "flower_tub": Vector3(0.42, 0, 0.8), "gravestone": Vector3(0.34, 0.10, 0.93),
	"water_trough": Vector3(1.13, 0.42, 0.72), "crates": Vector3(0.9, 0.55, 1.1), "barrels": Vector3(0.7, 0.8, 0.88), "pallet_stack": Vector3(0.62, 0.54, 0.87), "log_pile": Vector3(1.1, 1.0, 1.1),
	"hay_feeder": Vector3(1.0, 1.1, 1.1), "plough_tool": Vector3(0.9, 1.4, 0.65), "bale_square": Vector3(1.2, 0.46, 1.75), "cable_drums": Vector3(1.4, 0.6, 1.6), "beehives": Vector3(1.7, 0.4, 1.1),
	"trailer": Vector3(1.0, 1.8, 1.3), "car_wreck": Vector3(0.85, 2.1, 1.25),
}

class Payload:
	var heights := PackedFloat32Array()
	## The same as data for the physics server.
	var ground := {}
	var ground_at := Vector3.ZERO
	## Boxes: transform and half extents; the first `solid` of them belong to buildings and
	## other things that stand there, the rest are fences.
	var boxes: Array[Transform3D] = []
	var halves := PackedVector3Array()
	var solid := 0
	## Number in WorldGround of each of the first, and the height it ends at.
	var numbers := PackedInt32Array()
	var tops := PackedFloat32Array()
	## Row in the tables of each of the rest.
	var runs := PackedInt32Array()
	## Trunks: x, foot height, z, radius, height.
	var trunks := PackedFloat32Array()
	## Small things: their rows in the tables.
	var posts := PackedInt32Array()

class Cell:
	var bodies: Array[RID] = []
	var shapes: Array[RID] = []
	## Fences and trunks; replaced when some of them have been knocked down.
	var loose_bodies: Array[RID] = []
	var loose_shapes: Array[RID] = []
	var ground := RID()
	var heights := PackedFloat32Array()
	## Which box of WorldGround each shape of the first body is, and which row each fence.
	var numbers := PackedInt32Array()
	var runs := PackedInt32Array()
	## Which row each shape of the body of small things is, and that body.
	var posts := PackedInt32Array()
	var post_body := RID()

var world: ValleyWorld
var cells: Dictionary[int, Cell] = {}

var _space := RID()
var _dirty: Dictionary[int, Rect2] = {}
var _refresh := -1
var _refresh_key := -1
var _refreshed := PackedFloat32Array()
var _refreshed_ground := {}
var _worn: Dictionary[int, bool] = {}
var _renewed: Payload
## Shapes of the small things, shared by all cells.
var _post_shapes: Dictionary[String, RID] = {}


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	reach = 150.0
	slack = 40.0
	priority = 0.4
	essential = true
	_space = world.get_world_3d().space
	world.scars.ground_changed.connect(_on_ground_changed)


func build(key: int) -> Variant:
	var out := Payload.new()
	var at := corner(key)
	out.heights = _sample(at, PackedFloat32Array(), Rect2())
	out.ground = _turned(out.heights)
	out.ground_at = Vector3(at.x + cell * 0.5, 0, at.y + cell * 0.5)
	_collect_buildings(at, out)
	_collect_loose(key, out)
	return out


func _collect_loose(key: int, out: Payload) -> void:
	_collect_runs(key, out)
	out.trunks = world.forest.trunks(key, world.damage.cell(key).trees)
	out.posts = standing_posts(key)


## Rows of the small things of a cell that still stand. Any thread.
func standing_posts(key: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	var start: PackedInt32Array = world.data.tables["object_start"]
	var damage := world.damage.cell(key)
	for row in range(start[key], start[key + 1]):
		if POSTS.has(world.kit.names[kinds[row]]) and not damage.gone.has(row) and not damage.toppled.has(row):
			out.append(row)
	return out


func _collect_buildings(at: Vector2, out: Payload) -> void:
	for i in world.ground.boxes(out.ground_at, cell * 0.5):
		var box := world.ground.box(i)
		if box[0] < at.x or box[0] >= at.x + cell or box[1] < at.y or box[1] >= at.y + cell:
			continue
		out.numbers.append(i)
		out.tops.append(box[5])
		var place := _measure(box)
		out.boxes.append(place[0])
		out.halves.append(place[1])
	out.solid = out.boxes.size()


## Transform and half extents of a box of WorldGround. One that has gone lies flat in the earth.
func _measure(box: PackedFloat32Array) -> Array:
	var base := world.data.ground(box[0], box[1]) - 1.5
	var top := maxf(box[5], base + 0.2)
	return [Transform3D(Basis(Vector3.UP, box[4]), Vector3(box[0], (base + top) * 0.5, box[1])), Vector3(box[2], (top - base) * 0.5, box[3])]


## Whether nobody runs into a box any more: what it stood for has gone, or a house stands open.
func _is_free(i: int) -> bool:
	var box := world.ground.box(i)
	return world.ground.is_passable(i) or box[5] <= world.data.ground(box[0], box[1]) - 1.3


func _collect_runs(key: int, out: Payload) -> void:
	var runs := solid_runs(key, out.runs)
	for o in range(0, runs.size(), 8):
		var a := Vector3(runs[o], runs[o + 1], runs[o + 2])
		var b := Vector3(runs[o + 3], runs[o + 4], runs[o + 5])
		var tall := runs[o + 7]
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		out.boxes.append(Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5 + Vector3.UP * (tall * 0.5 - 0.2)))
		out.halves.append(Vector3(a.distance_to(b) * 0.5 + 0.02, tall * 0.5 + 0.2, runs[o + 6]))


## Fences, walls and hedges of a cell that stop a person and still stand: both ends on the
## ground, half thickness, height. `numbers` receives their rows. Safe to call from any thread.
func solid_runs(key: int, numbers := PackedInt32Array()) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var t := world.data.tables
	var rows: PackedFloat32Array = t["run_data"]
	var start: PackedInt32Array = t["run_start"]
	var names := world.kit.run_names
	var damage := world.damage.cell(key)
	for i in range(start[key], start[key + 1]):
		var o := i * 5
		var name := names[int(rows[o])]
		if not SOLID_RUNS.has(name) or damage.crushed.get(i, 0.0) > 0.4:
			continue
		var size := SOLID_RUNS[name]
		var length := world.run_length(int(rows[o])) * rows[o + 4]
		var along := Vector3(cos(rows[o + 3]), 0, -sin(rows[o + 3]))
		var a := Vector3(rows[o + 1], 0, rows[o + 2])
		var b := a + along * length
		out.append_array([a.x, world.data.ground(a.x, a.z), a.z, b.x, world.data.ground(b.x, b.z), b.z, size.x, size.y])
		numbers.append(i)
	return out


## Heights of a cell; with `old` given only the points inside `area` are taken anew.
func _sample(at: Vector2, old: PackedFloat32Array, area: Rect2) -> PackedFloat32Array:
	var out := old
	var fresh := old.is_empty()
	if fresh:
		out.resize(NODES * NODES)
	for r in NODES:
		var z := at.y + r * STEP
		if not fresh and (z < area.position.y or z > area.end.y):
			continue
		for c in NODES:
			var x := at.x + c * STEP
			if fresh or (x >= area.position.x and x <= area.end.x):
				out[r * NODES + c] = world.ground.height(x, z)
	return out


func commit(key: int, payload: Variant, _until: int) -> bool:
	var p := payload as Payload
	var c := Cell.new()
	cells[key] = c
	c.heights = p.heights
	c.ground = PhysicsServer3D.heightmap_shape_create()
	PhysicsServer3D.shape_set_data(c.ground, p.ground)
	var body := _body(c.bodies, LAYER_WORLD)
	PhysicsServer3D.body_add_shape(body, c.ground, Transform3D(TURNED, p.ground_at))
	c.numbers = p.numbers
	for i in p.solid:
		PhysicsServer3D.body_add_shape(body, _box(c.shapes, p.halves[i]), p.boxes[i], _is_free(p.numbers[i]))
	PhysicsServer3D.body_set_space(body, _space)
	_place_loose(c, p)
	# What has come down while the worker was at it.
	var late := PackedInt32Array()
	for i in p.solid:
		if world.ground.box(p.numbers[i])[5] != p.tops[i]:
			late.append(p.numbers[i])
	refresh(late)
	return true


func _place_loose(c: Cell, p: Payload) -> void:
	c.runs = p.runs
	if p.boxes.size() > p.solid:
		var fences := _body(c.loose_bodies, LAYER_PROPS)
		for i in range(p.solid, p.boxes.size()):
			PhysicsServer3D.body_add_shape(fences, _box(c.loose_shapes, p.halves[i]), p.boxes[i])
		PhysicsServer3D.body_set_space(fences, _space)
	if not p.trunks.is_empty():
		var trunks := _body(c.loose_bodies, LAYER_VEGETATION)
		var shared: Dictionary[int, RID] = {}
		for o in range(0, p.trunks.size(), 5):
			var size := clampi(roundi(p.trunks[o + 3] * 20.0), 2, 30)
			if not shared.has(size):
				var shape := PhysicsServer3D.cylinder_shape_create()
				PhysicsServer3D.shape_set_data(shape, {"radius": size / 20.0, "height": 5.0})
				shared[size] = shape
				c.loose_shapes.append(shape)
			PhysicsServer3D.body_add_shape(trunks, shared[size], Transform3D(Basis.IDENTITY, Vector3(p.trunks[o], p.trunks[o + 1] + 2.2, p.trunks[o + 2])))
		PhysicsServer3D.body_set_space(trunks, _space)
	_place_posts(c, p)


func _place_posts(c: Cell, p: Payload) -> void:
	c.posts = p.posts
	c.post_body = RID()
	if p.posts.is_empty():
		return
	c.post_body = _body(c.loose_bodies, LAYER_POSTS)
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	for row in p.posts:
		var name := world.kit.names[kinds[row]]
		var size := POSTS[name]
		if not _post_shapes.has(name):
			var shape := PhysicsServer3D.box_shape_create() if size.y > 0.0 else PhysicsServer3D.cylinder_shape_create()
			PhysicsServer3D.shape_set_data(shape, Vector3(size.x, size.z * 0.5, size.y) if size.y > 0.0 else {"radius": size.x, "height": size.z})
			_post_shapes[name] = shape
		var at := world.structures.builder.place_of(row)
		PhysicsServer3D.body_add_shape(c.post_body, _post_shapes[name], Transform3D(at.basis.orthonormalized(), at.origin + Vector3.UP * size.z * 0.5))
	PhysicsServer3D.body_set_space(c.post_body, _space)


## One of the small things lies on its side or has gone.
func let_fall_post(key: int, row: int) -> void:
	var c: Cell = cells.get(key)
	var k := c.posts.find(row) if c != null else -1
	if k >= 0:
		PhysicsServer3D.body_set_shape_disabled(c.post_body, k, true)


func _body(list: Array[RID], layer: int) -> RID:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, layer)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, world.get_instance_id())
	list.append(body)
	return body


func _box(list: Array[RID], half: Vector3) -> RID:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, half)
	list.append(shape)
	return shape


## The physics engine folds every square of a height map along the other diagonal than the ground
## one sees and the crowd walks on: up to 0.4 m apart where the land is rough. Turned by a quarter
## the shape lies exactly on it.
static func _turned(heights: PackedFloat32Array) -> Dictionary:
	var out := PackedFloat32Array()
	out.resize(NODES * NODES)
	var low := heights[0]
	var high := heights[0]
	for r in NODES:
		for c in NODES:
			var h := heights[(NODES - 1 - c) * NODES + r]
			out[r * NODES + c] = h
			low = minf(low, h)
			high = maxf(high, h)
	return {"width": NODES, "depth": NODES, "heights": out, "min_height": low, "max_height": high}


func drop(key: int) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	cells.erase(key)
	for rid in c.bodies + c.loose_bodies + c.shapes + c.loose_shapes + [c.ground]:
		PhysicsServer3D.free_rid(rid)


# --- Ground that changes ----------------------------------------------------------------------------------

func _on_ground_changed(position: Vector3, radius: float) -> void:
	var area := Rect2(position.x - radius - STEP, position.z - radius - STEP, (radius + STEP) * 2.0, (radius + STEP) * 2.0)
	for key: int in cells:
		var at := corner(key)
		if Rect2(at.x, at.y, cell, cell).grow(0.1).intersects(area):
			_dirty[key] = area.merge(_dirty[key]) if _dirty.has(key) else area


## These boxes of WorldGround have changed: a building has come down or stands open, a car has
## driven off.
func refresh(numbers: PackedInt32Array) -> void:
	for i in numbers:
		var box := world.ground.box(i)
		var c: Cell = cells.get(WorldImpacts.key_at(box[0], box[1]))
		var k := c.numbers.find(i) if c != null else -1
		if k < 0:
			continue
		var place := _measure(box)
		PhysicsServer3D.shape_set_data(c.shapes[k], place[1])
		PhysicsServer3D.body_set_shape_transform(c.bodies[0], k + 1, place[0])
		PhysicsServer3D.body_set_shape_disabled(c.bodies[0], k + 1, _is_free(i))


## These fences stop nobody from this moment on. renew() gathers the cell again later.
func let_fall(key: int, rows: Array[int]) -> void:
	var c: Cell = cells.get(key)
	if c == null or c.runs.is_empty():
		return
	for row in rows:
		var k := c.runs.find(row)
		if k >= 0:
			PhysicsServer3D.body_set_shape_disabled(c.loose_bodies[0], k, true)


## Fences or trees of a cell have been knocked down: gather the rest again.
func renew(key: int) -> void:
	if cells.has(key):
		_worn[key] = true


## One cell at a time is measured again in a worker, then swapped in.
func update(_focus: Vector3, _delta: float) -> void:
	if _refresh >= 0:
		if not WorkerThreadPool.is_task_completed(_refresh):
			return
		WorkerThreadPool.wait_for_task_completion(_refresh)
		_refresh = -1
		if cells.has(_refresh_key):
			if _renewed != null:
				_swap_loose(cells[_refresh_key], _renewed)
			else:
				cells[_refresh_key].heights = _refreshed
				PhysicsServer3D.shape_set_data(cells[_refresh_key].ground, _refreshed_ground)
		_renewed = null
	if _dirty.is_empty():
		if not _worn.is_empty():
			_refresh_key = _worn.keys()[0]
			_worn.erase(_refresh_key)
			var wanted := _refresh_key
			_refresh = WorkerThreadPool.add_task(func() -> void:
				var fresh := Payload.new()
				_collect_loose(wanted, fresh)
				_renewed = fresh, false, "loose collision")
		return
	_refresh_key = _dirty.keys()[0]
	var area := _dirty[_refresh_key]
	_dirty.erase(_refresh_key)
	if not cells.has(_refresh_key):
		return
	var old := cells[_refresh_key].heights
	var at := corner(_refresh_key)
	_refresh = WorkerThreadPool.add_task(func() -> void:
		_refreshed = _sample(at, old, area)
		_refreshed_ground = _turned(_refreshed), false, "ground collision")


func _swap_loose(c: Cell, p: Payload) -> void:
	for rid in c.loose_bodies + c.loose_shapes:
		PhysicsServer3D.free_rid(rid)
	c.loose_bodies.clear()
	c.loose_shapes.clear()
	_place_loose(c, p)


func release() -> void:
	if _refresh >= 0:
		WorkerThreadPool.wait_for_task_completion(_refresh)
		_refresh = -1
	for shape: RID in _post_shapes.values():
		PhysicsServer3D.free_rid(shape)
	_post_shapes.clear()
