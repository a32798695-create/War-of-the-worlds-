class_name InteriorHouse
extends Node3D
## The rooms of one house of the valley. Its meshes are put together beside the game, its solid parts are raised a
## few at a time, and only then does the closed house of the world make way for the shell with open doorways.

enum State { WEAVING, RAISING, READY, OPEN }

const WALL_LAYER := 1
const SMALL_LAYER := 512           ## Posts: stop people, not the camera.
const SHAPES_AT_ONCE := 24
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
var _curtain_line := PackedVector4Array()
var _curtain_span := PackedVector4Array()
var _drawn: Dictionary[int, float] = {}
var _windows: Array[PackedVector3Array] = []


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
	_curtain_line.resize(16)
	_curtain_span.resize(16)
	for c: Dictionary in plan.data["curtains"]:
		var m: Array = c["frame"]
		_curtain_line[int(c["number"])] = Vector4(m[3], m[11], m[0], m[8])
		_curtain_span[int(c["number"])] = Vector4(c["a"], c["b"], 0.0, 0.0)
	_windows.resize(plan.rooms.size())
	for p: Dictionary in plan.data["panes"]:
		if p["kind"] == "pane":
			_windows[int(p["room"])].append((InteriorPlan.vector(p["pts"][0]) + InteriorPlan.vector(p["pts"][2])) * 0.5)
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
		for material in _materials:
			material.set_shader_parameter(&"curtain_span", _curtain_span)
	var changed := lights.step(delta, power)
	for material in _materials:
		material.set_shader_parameter(&"day_light", Vector3(day.r, day.g, day.b))
		if changed:
			material.set_shader_parameter(&"levels", lights.level_now)
	_materials.back().set_shader_parameter(&"power", power)


## How brightly the air at a place is lit, as a share of what the open sky gives: 1 is as bright as outside.
func brightness_at(at: Vector3) -> float:
	var air := plan.air_at(at)
	var day := 9.6 * air.r * air.r
	return day / (1.0 + 0.2 * day)


## What stands on another storey is only drawn where the stairs can show it, and from outside.
func show_from(eye: Vector3) -> void:
	var i := plan.zone_at(to_local(eye))
	var here := -1
	if i >= 0 and str(plan.rooms[plan.zones[i].room]["space"]) != "middle":
		for s in _furniture.size():
			if plan.zones[i].y0 > float(plan.data["levels"][s][0]) - 0.6:
				here = s
	for s in _furniture.size():
		_furniture[s].visible = here < 0 or here == s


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
		var material := _show(_weaver.things[s], "things", finish)
		_add_part(_weaver.furniture[s], material)
		_furniture.append(_parts.back())
		var wall := _show(_weaver.walls[s], "walls", finish)
		wall.set_shader_parameter(&"light_sheet", _weaver.sheet)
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
	var solids: PackedFloat32Array = plan.data["solids"]
	var prisms: PackedFloat32Array = plan.data["prisms"]
	var sizes: PackedInt32Array = plan.data["prism_size"]
	for n in SHAPES_AT_ONCE:
		if _next_solid * 8 < solids.size():
			var i := _next_solid * 8
			_next_solid += 1
			var shape := PhysicsServer3D.box_shape_create()
			PhysicsServer3D.shape_set_data(shape, Vector3(solids[i + 3], solids[i + 4], solids[i + 5]).maxf(0.012))
			_add_shape(shape, Transform3D(Basis(Vector3.UP, solids[i + 6]), Vector3(solids[i], solids[i + 1], solids[i + 2])), solids[i + 7] > 0.5)
		elif _next_prism * 2 < sizes.size():
			var count := sizes[_next_prism * 2]
			var points := prisms.slice(_corner * 3, (_corner + count) * 3).to_byte_array().to_vector3_array()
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
