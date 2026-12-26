class_name InteriorDoor
extends Node3D
## A door on its hinge. It swings away from whoever opens it, unless it would then stand in the way of a narrow
## hall: then it opens towards the player, who steps back from it. It falls shut again behind people who only
## pass through. The leaf itself is part of the mesh of its storey; front and back doors have a second face outside,
## in the paint of their house.

const WIDE := 1.55                 ## Radians when open.
const SPEED := 2.9
const HAND_BELOW := 0.4            ## Hands reach for a point this far above a usable node.
const PEOPLE := 4 | 8              ## Physics layers of the player and of the others.
const PATIENCE := 1.2
const LEAST := 1.3                 ## A side to which it opens less is no side to open to.
const STEPS_BACK := 3.4            ## Metres per second at which one makes way for it.

var house: InteriorHouse
var index := 0
var mover := 0
var angle := 0.0
var goal := 0.0
var is_outer := false
var rooms := Vector2i(-1, -1)      ## On its two sides, -1 outside.

var _pivot := Vector3.ZERO         ## In the house: the middle of the hinged edge at the foot.
var _along := Vector3.RIGHT        ## From the hinge to the handle when shut.
var _normal := Vector3.BACK
var _height := 2.0
var _width := 0.8
var _handle := Vector3.ZERO
var _sign := 1.0
var _turns := Vector2(WIDE, WIDE)  ## How far it opens towards its normal and away from it.
var _way := 0                      ## The side it should open to: 1 its normal, -1 the other, 0 either.
var _body: RID
var _shape: RID
var _outside: Node3D
var _waited := 0.0
var _shut_in := -1.0


func set_up(p_house: InteriorHouse, p_index: int, d: Dictionary) -> void:
	house = p_house
	index = p_index
	mover = int(d["mover"])
	is_outer = int(d["outer"]) >= 0
	rooms = Vector2i(int(d["a"]), int(d["b"]))
	_height = d["height"]
	_pivot = InteriorPlan.vector(d["pivot"])
	_pivot.y = float(d["middle"][1]) - _height * 0.5
	_handle = InteriorPlan.vector(d["handle"])
	_normal = InteriorPlan.vector(d["normal"])
	var flat := InteriorPlan.vector(d["middle"]) - _pivot
	flat.y = 0.0
	_along = flat.normalized()
	# A turn about +y that carries the leaf towards +normal.
	_sign = signf(Vector3.UP.cross(_along).dot(_normal))
	var width: float = d["width"]
	_width = width
	if d.has("turns"):
		_turns = Vector2(d["turns"][0], d["turns"][1])
		_way = int(d["way"])
	_shape = PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(_shape, Vector3(width * 0.5, _height * 0.5, 0.025))
	_body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(_body, PhysicsServer3D.BODY_MODE_KINEMATIC)
	PhysicsServer3D.body_set_collision_layer(_body, 1)
	PhysicsServer3D.body_set_collision_mask(_body, 0)
	PhysicsServer3D.body_attach_object_instance_id(_body, get_instance_id())
	PhysicsServer3D.body_add_shape(_body, _shape, Transform3D(Basis.IDENTITY, Vector3(width * 0.5, _height * 0.5, 0.0)))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"interactable")
	set_physics_process(false)
	_place()


## The face the street sees: the leaf of the building kit in this house's own paint.
func add_outside(mesh: Mesh, row: int) -> void:
	_outside = Node3D.new()
	_outside.position = _pivot
	var face := MeshInstance3D.new()
	face.mesh = mesh
	face.position = -_pivot
	face.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_outside.add_child(face)
	house.add_child(_outside)
	Game.world.dress_object(face, row, false)
	_place()


func enter_space(space: RID) -> void:
	if not _body.is_valid():
		return
	PhysicsServer3D.body_set_space(_body, space)
	_place()


func is_open() -> bool:
	return absf(goal) > 0.1


func get_prompt() -> String:
	return "Close door" if is_open() else "Open door"


func get_reach() -> float:
	return 1.9


## A door can be reached for wherever one looks at its leaf.
func get_aim(eye: Vector3, ahead: Vector3) -> Vector3:
	var hinge := house.global_transform * _hinge(angle)
	var from := hinge.affine_inverse() * eye
	var way := hinge.basis.inverse() * ahead
	var t := -from.z / way.z if absf(way.z) > 0.01 and from.z * way.z < 0.0 else 0.7
	var at := from + way * minf(t, 2.5)
	return hinge * Vector3(clampf(at.x, 0.1, _width - 0.05), clampf(at.y, 0.5, _height - 0.2), 0.0)


func interact(player: PlayerBody) -> void:
	_shut_in = -1.0
	if is_open():
		swing(0.0)
	else:
		open_from(player.global_position)


## Opens away from a point, if there is room for it on that side; `passing` people do not leave doors open.
func open_from(at: Vector3, passing := false) -> void:
	if passing:
		_shut_in = 2.4
	if is_open():
		return
	var to := -1 if (house.to_local(at) - _pivot).dot(_normal) > 0.0 else 1
	if _way != 0 and not passing:
		to = _way
	if _most(to) < LEAST:
		to = -to
	swing(_most(to) * _sign * to)


func _most(side: int) -> float:
	return _turns.x if side > 0 else _turns.y


func swing(to: float) -> void:
	if is_equal_approx(to, goal):
		return
	var opens := absf(to) > 0.1
	if absf(angle) < 0.05 and opens:
		Sfx.play_3d(&"door_open", house.to_global(_handle), -4.0)
	goal = to
	_waited = 0.0
	set_physics_process(true)
	Events.door_moved.emit(house.to_global(_handle), opens)


## Puts it where it was when the game was saved.
func restore(to: float) -> void:
	angle = to
	goal = to
	_place()


func _physics_process(delta: float) -> void:
	if _shut_in > 0.0:
		_shut_in -= delta
		if _shut_in <= 0.0:
			if _somebody(0.0, 0.0, 0.5):
				_shut_in = 0.6
			else:
				swing(0.0)
	if is_equal_approx(angle, goal):
		if _shut_in <= 0.0:
			set_physics_process(false)
		return
	var next := move_toward(angle, goal, SPEED * delta * clampf(absf(goal - angle) * 3.0 + 0.25, 0.25, 1.0))
	var who := _somebody(next, signf(goal - angle), 0.0)
	if who:
		if who is PlayerBody:
			_make_way(who as PlayerBody, delta)
		_waited += delta
		if _waited > PATIENCE:
			# There is no room to step back: it returns to where it came from.
			goal = 0.0 if is_open() else signf(angle) * _most(roundi(signf(angle) * _sign))
			_waited = -PATIENCE
		return
	angle = next
	if is_zero_approx(angle) and is_zero_approx(goal):
		Sfx.play_3d(&"door_close", house.to_global(_handle), -3.0)
	_place()


func _hinge(turn: float) -> Transform3D:
	var turned := Basis(Vector3.UP, turn)
	var x := turned * _along
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), _pivot)


func _place() -> void:
	house.turn(mover, angle)
	var hinge := _hinge(angle)
	PhysicsServer3D.body_set_state(_body, PhysicsServer3D.BODY_STATE_TRANSFORM, house.global_transform * hinge)
	position = _pivot + Basis(Vector3.UP, angle) * (_handle - _pivot) + Vector3.DOWN * HAND_BELOW
	if _outside:
		_outside.basis = Basis(Vector3.UP, angle)


## One takes a step back from a door that opens towards oneself: out of the reach of the leaf, never through a wall.
func _make_way(player: PlayerBody, delta: float) -> void:
	var away := (player.global_position - house.to_global(_pivot)).slide(Vector3.UP)
	var need := _width + 0.36 - away.length()
	if need > 0.0 and player.seat == null:
		player.move_and_collide(away.normalized() * minf(need, STEPS_BACK * delta))


## Who stands in the way of the leaf when it turns to an angle, or null. Looks only at the side it moves towards
## (1 or -1), so nobody is in the way by leaning on it; `more` metres of air round it.
func _somebody(turn: float, side: float, more: float) -> Object:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	var width := (_handle - _pivot).slide(Vector3.UP).length() + 0.05
	box.size = Vector3(width - 0.06, _height - 0.3, 0.05 + more * 2.0)
	query.shape = box
	query.transform = house.global_transform * _hinge(turn) * Transform3D(Basis.IDENTITY, Vector3(width * 0.5 + 0.03, _height * 0.5 + 0.1, -0.055 * side))
	query.collision_mask = PEOPLE
	var found := get_world_3d().direct_space_state.intersect_shape(query, 1)
	return found[0]["collider"] if not found.is_empty() else null


func _exit_tree() -> void:
	if _body.is_valid():
		PhysicsServer3D.free_rid(_body)
		PhysicsServer3D.free_rid(_shape)
		_body = RID()
