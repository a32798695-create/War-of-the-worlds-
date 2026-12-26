class_name InteriorHouse
extends Node3D
## The rooms of one house of the valley. Its meshes are put together beside the game, its solid parts are raised a
## few at a time, and only then does the closed house of the world make way for the shell with open doorways.

enum State { WEAVING, RAISING, READY, OPEN }

const WALL_LAYER := 1
const SMALL_LAYER := 512           ## Posts: stop people, not the camera.
const SHAPES_AT_ONCE := 24
const CURTAINS := 24               ## As many pairs as interior_things.gdshader knows.
const LAP := 0.42                  ## Hips behind the feet of somebody who sits.

var row := -1
var object: WorldObject
var plan: InteriorPlan
var lights: InteriorLights
var state := State.WEAVING
var doors: Array[InteriorDoor] = []
var things: Array[InteriorThing] = []

var _library: InteriorLibrary
var _weaver := InteriorWeaver.new()
var _bodies: Array[RID] = []
var _shapes: Array[RID] = []
var _next_solid := 0
var _next_prism := 0
var _corner := 0
var _materials: Array[ShaderMaterial] = []
var _movers := PackedVector4Array()
var _goals: Dictionary[int, float] = {}
var _parts: Array[MeshInstance3D] = []
var _seats: Array[Node3D] = []
var _screen := 0.0
var _furniture: Array[MeshInstance3D] = []
var _furniture_room := PackedInt32Array()
var _next_to: Array[PackedInt32Array] = []  ## Rooms one always sees into from a room.
var _seen := -1
var _curtain_line := PackedVector4Array()
var _curtain_span := PackedVector4Array()
var _drawn: Dictionary[int, float] = {}
var _blaze: InteriorBlaze
var _windows: Array[PackedVector3Array] = []
var _window_of := PackedVector4Array()     ## Middle and weight of the windows of every room, for the shaders.


func set_up(p_object: WorldObject, p_plan: InteriorPlan, library: InteriorLibrary, lift: float) -> void:
	object = p_object
	row = object.id
	plan = p_plan
	plan.lift = lift
	_library = library
	transform = object.place
	visible = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lights = InteriorLights.new(plan, row)
	_movers.resize(64)
	var movers: Array = plan.data["movers"]
	for i in movers.size():
		var at := InteriorPlan.vector(movers[i]["pivot"])
		_movers[i + 1] = Vector4(at.x, at.y, at.z, 0.0)
	_curtain_line.resize(CURTAINS)
	_curtain_span.resize(CURTAINS)
	for c: Dictionary in plan.data["curtains"]:
		var m: Array = c["frame"]
		_curtain_line[int(c["number"])] = Vector4(m[3], m[11], m[0], m[8])
		_curtain_span[int(c["number"])] = Vector4(c["a"], c["b"], 0.0, 0.0)
	_windows.resize(plan.rooms.size())
	for i in plan.rooms.size():
		_next_to.append(PackedInt32Array())
	for i in plan.rooms.size():
		for j in plan.rooms.size():
			if i != j and plan.rooms[i]["space"] == plan.rooms[j]["space"]:
				_next_to[i].append(j)
	for way: Array in plan.data["ways"]:
		_next_to[int(way[0])].append(int(way[1]))
		_next_to[int(way[1])].append(int(way[0]))
	_find_windows()
	_weaver.start(plan.data, (library.shared("pieces") as WorldTables).data)


## One small step towards a finished house. Returns true when there is nothing left to do.
func advance() -> bool:
	match state:
		State.WEAVING:
			if _weaver.is_done():
				_weaver.finish()
				_furnish()
				state = State.RAISING
		State.RAISING:
			if _raise():
				_fit()
				state = State.READY
	return state >= State.READY


func is_open() -> bool:
	return state == State.OPEN


## The closed house makes way. False when the world cannot do that now.
func open() -> bool:
	var shells := _library.shared("shells") as WorldMeshLibrary
	if state != State.READY or not Game.world.open_building(row, shells.mesh(String(object.model))):
		return false
	state = State.OPEN
	visible = true
	var space := get_world_3d().space
	for body in _bodies:
		PhysicsServer3D.body_set_space(body, space)
	for door in doors:
		door.enter_space(space)
	return true


## The closed house stands there again.
func shut() -> void:
	if state != State.OPEN:
		return
	state = State.READY
	visible = false
	for body in _bodies:
		PhysicsServer3D.body_set_space(body, RID())
	for door in doors:
		door.enter_space(RID())
	Game.world.close_building(row)


func _exit_tree() -> void:
	shut()
	_weaver.finish()
	for body in _bodies:
		PhysicsServer3D.free_rid(body)
	for shape in _shapes:
		PhysicsServer3D.free_rid(shape)
	_bodies.clear()
	_shapes.clear()


# --- Called by its doors, lamps and things ---------------------------------------------------------------------

## Turns a leaf in the mesh.
func turn(mover: int, angle: float) -> void:
	_movers[mover + 1].w = angle
	for material in _materials:
		material.set_shader_parameter(&"movers", _movers)


## A cupboard or the like swings open or shut by itself.
func move(mover: int, to: float) -> void:
	if mover >= 0:
		_goals[mover] = to * signf(float(plan.data["movers"][mover]["turn"]))


## Draws a pair of curtains open or shut.
func draw(number: int, shut_: bool) -> void:
	_drawn[number] = 1.0 if shut_ else 0.0


func set_screen(on: bool) -> void:
	_screen = 1.0 if on else 0.0
	_materials.back().set_shader_parameter(&"screen", _screen)


func burns() -> bool:
	return _blaze != null


## Fire takes hold, or more of it.
func burn(burnt: float) -> void:
	if _blaze == null:
		_blaze = InteriorBlaze.new(self)
		add_child(_blaze)
	_blaze.feed(burnt)


func seat_at(thing: InteriorThing) -> Node3D:
	return _seats[thing.mover]


## Daylight and lamps of this picture.
func light(delta: float, day: Color, gloom: float, power: float) -> void:
	lights.live(gloom)
	for mover: int in _goals.keys():
		var now := move_toward(_movers[mover + 1].w, _goals[mover], delta * 3.2)
		if is_equal_approx(now, _goals[mover]):
			_goals.erase(mover)
		turn(mover, now)
	if not _drawn.is_empty():
		for number: int in _drawn.keys():
			_curtain_span[number].z = move_toward(_curtain_span[number].z, _drawn[number], delta * 1.1)
			if is_equal_approx(_curtain_span[number].z, _drawn[number]):
				_drawn.erase(number)
		_shade()
		for material in _materials:
			material.set_shader_parameter(&"curtain_span", _curtain_span)
	if _blaze:
		_smoulder(delta)
		day *= _blaze.day_left
	var changed := lights.step(delta, power)
	for material in _materials:
		material.set_shader_parameter(&"day_light", Vector3(day.r, day.g, day.b))
		if changed:
			material.set_shader_parameter(&"levels", lights.level_now)
	_materials.back().set_shader_parameter(&"power", power)


## Flames, smoke and their light for this picture.
func _smoulder(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else global_position
	_blaze.step(delta, eye)
	for material in _materials:
		material.set_shader_parameter(&"fire_light", Vector3(_blaze.glow.r, _blaze.glow.g, _blaze.glow.b))
		material.set_shader_parameter(&"flames", _blaze.near)
		material.set_shader_parameter(&"smoke", _blaze.smoke)
		material.set_shader_parameter(&"smoke_floor", global_position.y + plan.level_at(to_local(eye)))


## How brightly the air at a place is lit, as a share of what the open sky gives: 1 is as bright as outside.
func brightness_at(at: Vector3) -> float:
	var air := plan.air_at(at)
	var room := plan.room_at(at)
	var day := 8.6 * pow(air.r, 1.65) * (lights.curtains[room] if room >= 0 else 1.0)
	return day / (1.0 + 0.2 * day)


## Whether two rooms always look into each other.
func are_open(a: int, b: int) -> bool:
	return b in _next_to[a]


## Draws the furniture of rooms that can be seen from two places indoors, through doors that stand open. From
## outside all of it is drawn.
func show_from(player: Vector3, eye: Vector3) -> void:
	var a := plan.room_at(to_local(player))
	var b := plan.room_at(to_local(eye))
	var state_ := (a + 1) * 32 + b + 1
	for i in doors.size():
		if absf(doors[i].angle) > 0.01:
			state_ += 1024 << i
	if state_ == _seen:
		return
	_seen = state_
	var seen := PackedByteArray()
	seen.resize(plan.rooms.size())
	seen.fill(1 if a < 0 else 0)
	var open_: Array[int] = []
	for room: int in [a, b]:
		if a >= 0 and room >= 0 and seen[room] == 0:
			seen[room] = 1
			open_.append(room)
	while not open_.is_empty():
		var room: int = open_.pop_back()
		var on := _next_to[room].duplicate()
		for door in doors:
			if absf(door.angle) > 0.01 and door.rooms.y >= 0 and (door.rooms.x == room or door.rooms.y == room):
				on.append(door.rooms.x + door.rooms.y - room)
		for other in on:
			if seen[other] == 0:
				seen[other] = 1
				open_.append(other)
	for i in _furniture.size():
		_furniture[i].visible = seen[_furniture_room[i]] == 1


## Finds the middle and the weight of the windows of every room. A room without any gets a gleam from the rooms it is
## open to.
func _find_windows() -> void:
	var places := PackedVector3Array()
	var areas := PackedFloat32Array()
	places.resize(plan.rooms.size())
	areas.resize(plan.rooms.size())
	for p: Dictionary in plan.data["panes"]:
		if p["kind"] != "pane":
			continue
		var a := InteriorPlan.vector(p["pts"][0])
		var b := InteriorPlan.vector(p["pts"][1])
		var c := InteriorPlan.vector(p["pts"][3])
		var room := int(p["room"])
		var area := a.distance_to(b) * a.distance_to(c)
		_windows[room].append((b + c) * 0.5)
		places[room] += (b + c) * 0.5 * area
		areas[room] += area
	_window_of.resize(16)
	for room in plan.rooms.size():
		var at := places[room]
		var area := areas[room]
		if area < 0.05:
			for other in _next_to[room]:
				at += places[other]
				area += areas[other]
			if area > 0.05:
				_window_of[room] = Vector4(at.x / area, at.y / area, at.z / area, minf(area * 0.2, 0.5))
		else:
			_window_of[room] = Vector4(at.x / area, at.y / area, at.z / area, minf(area * 0.5, 1.0))


## What drawn curtains leave of the day in each room.
func _shade() -> void:
	var wide := PackedFloat32Array()
	var shut_ := PackedFloat32Array()
	wide.resize(16)
	shut_.resize(16)
	for c: Dictionary in plan.data["curtains"]:
		var room := int(c["room"])
		var span := _curtain_span[int(c["number"])]
		wide[room] += span.y - span.x
		shut_[room] += (span.y - span.x) * span.z
	for room in 16:
		lights.curtains[room] = 1.0 - 0.78 * shut_[room] / wide[room] if wide[room] > 0.0 else 1.0
	lights.is_stale = true


# --- Asking -------------------------------------------------------------------------------------------------------

## 0.3 at a window, next to nothing in a corner far from one, more beside an open front door.
func openness_at(at: Vector3) -> float:
	var room := plan.room_at(at)
	if room < 0:
		return 1.0
	var best := 0.0
	for window in _windows[room]:
		best = maxf(best, 0.30 * exp(-0.55 * maxf(at.distance_to(window) - 0.8, 0.0)))
	for door in doors:
		if door.is_outer and door.angle != 0.0:
			best = maxf(best, 0.6 * exp(-0.9 * at.distance_to(door.position)) * absf(door.angle) / InteriorDoor.WIDE)
	return best


## Nearest door to the open air, as a place just outside it, in the world.
func exit_from(at: Vector3) -> Vector3:
	var best := Vector3.INF
	for d: Dictionary in plan.doors:
		if int(d["outer"]) < 0:
			continue
		var middle := InteriorPlan.vector(d["middle"])
		var out := to_global(middle + _outward(d) * 1.25)
		if best == Vector3.INF or out.distance_squared_to(at) < best.distance_squared_to(at):
			best = out
	if best != Vector3.INF:
		best.y = Game.world.get_height(best.x, best.z)
	return best


func _outward(d: Dictionary) -> Vector3:
	var normal := InteriorPlan.vector(d["normal"])
	return -normal if normal.dot(InteriorPlan.vector(d["middle"])) < 0.0 else normal


# --- Setting up ---------------------------------------------------------------------------------------------------

func _furnish() -> void:
	var styles := _library.styles()
	var style: String = styles[(row * 7 + object.look[4]) % styles.size()]
	var finish := _library.dress(style, row)
	for s in _weaver.things.size():
		_show(_weaver.things[s], "things", finish)
		var wall := _show(_weaver.walls[s], "walls", finish)
		wall.set_shader_parameter(&"light_sheet", _weaver.sheet)
	var material := _materials[0]
	for i in _weaver.furniture.size():
		_add_part(_weaver.furniture[i], material)
		_furniture.append(_parts.back())
	_furniture_room = _weaver.rooms
	_show(_weaver.glass, "glass", finish)
	_weaver = InteriorWeaver.new()


func _show(mesh: ArrayMesh, shader: String, finish: PackedVector4Array) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = _library.shared(shader)
	material.set_shader_parameter(&"finish", finish)
	material.set_shader_parameter(&"pictures", _library.shared("pictures"))
	material.set_shader_parameter(&"reliefs", _library.shared("reliefs"))
	material.set_shader_parameter(&"movers", _movers)
	material.set_shader_parameter(&"levels", lights.level_now)
	material.set_shader_parameter(&"windows", _window_of)
	material.set_shader_parameter(&"lift", plan.lift)
	if shader == "things":
		material.set_shader_parameter(&"curtain_line", _curtain_line)
		material.set_shader_parameter(&"curtain_span", _curtain_span)
	_add_part(mesh, material)
	_materials.append(material)
	return material


func _add_part(mesh: ArrayMesh, material: ShaderMaterial) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(part)
	_parts.append(part)


## Walls, floors, stairs and furniture as solid bodies, some of them each time.
func _raise() -> bool:
	if _bodies.is_empty():
		for layer: int in [WALL_LAYER, SMALL_LAYER]:
			var body := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_collision_layer(body, layer)
			PhysicsServer3D.body_set_collision_mask(body, 0)
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, object.place)
			PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
			_bodies.append(body)
	var solids := plan.solids
	var sizes := plan.prism_size
	for n in SHAPES_AT_ONCE:
		if _next_solid * 8 < solids.size():
			var i := _next_solid * 8
			_next_solid += 1
			var shape := PhysicsServer3D.box_shape_create()
			PhysicsServer3D.shape_set_data(shape, Vector3(solids[i + 3], solids[i + 4], solids[i + 5]).maxf(0.012))
			_add_shape(shape, Transform3D(Basis(Vector3.UP, solids[i + 6]), Vector3(solids[i], solids[i + 1], solids[i + 2])), solids[i + 7] > 0.5)
		elif _next_prism * 2 < sizes.size():
			var count := sizes[_next_prism * 2]
			var points := plan.prisms.slice(_corner, _corner + count)
			for i in points.size():
				points[i].y = plan.raised(points[i].y)
			var shape := PhysicsServer3D.convex_polygon_shape_create()
			PhysicsServer3D.shape_set_data(shape, points)
			_add_shape(shape, Transform3D.IDENTITY, sizes[_next_prism * 2 + 1] == 0)
			_corner += count
			_next_prism += 1
		else:
			return true
	return false


func _add_shape(shape: RID, at: Transform3D, big: bool) -> void:
	_shapes.append(shape)
	PhysicsServer3D.body_add_shape(_bodies[0 if big else 1], shape, at)


## Doors, switches, seats.
func _fit() -> void:
	var shells := _library.shared("shells") as WorldMeshLibrary
	for i in plan.doors.size():
		var d: Dictionary = plan.doors[i]
		var door := InteriorDoor.new()
		add_child(door)
		door.set_up(self, i, d)
		doors.append(door)
		var face := shells.mesh("%s_leaf_%d" % [object.model, int(d["outer"])])
		if face:
			door.add_outside(face, row)
	for u: Dictionary in plan.data["uses"]:
		var kind := StringName(str(u["kind"]))
		if kind in [&"clock", &"fire"]:
			continue
		var mover := int(u["mover"])
		_add_thing(kind, InteriorPlan.vector(u["at"]), float(u["yaw"]), int(u["room"]), mover)
	for s: Array in plan.data["spots"]:
		if s[0] == "sit":
			var seat := Node3D.new()
			# The spot is between the feet; hips rest above and behind it, against the back.
			var back := Vector3(sin(float(s[4])), 0.0, cos(float(s[4]))) * -LAP
			seat.position = Vector3(s[1], float(s[2]) + PlayerBody.SEAT_HEIGHT, s[3]) + back
			seat.rotation.y = float(s[4]) + PI
			add_child(seat)
			_add_thing(&"sit", Vector3(s[1], float(s[2]) + 0.65, s[3]) + back * 0.6, float(s[4]), int(s[5]), _seats.size())
			_seats.append(seat)


func _add_thing(kind: StringName, at: Vector3, yaw: float, room: int, mover: int) -> void:
	var thing := InteriorThing.new()
	add_child(thing)
	thing.set_up(self, kind, at, yaw, room, mover)
	things.append(thing)
