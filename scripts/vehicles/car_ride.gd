class_name CarRide
extends Node
## The player and one car, from walking to its door to standing beside it again: door, seat, engine,
## the keys that drive, brakes, and the way out.

signal started(car: Car)
signal ended(car: Car)

enum Phase { NONE, WALK, CLIMB_IN, DRIVE, CLIMB_OUT }

## A way round the car that takes longer than this is cut short.
const PATIENCE := 2.6
const STRIDE := 2.9
## m/s; nobody opens a door faster than this.
const SLOW := 0.7
## Room somebody needs to stand.
const WIDE := 0.34
const TALL := 1.7
const SOLID := 1 << 0 | 1 << 1 | 1 << 4 | 1 << 6 | 1 << 9

@export var view: CarView

var phase := Phase.NONE
var car: Car

var _clock := 0.0
## Sits already, on the way in, or stands already, on the way out.
var _moved := false
var _way := PackedVector3Array()
var _wants_out := false
var _exit := Vector3.ZERO
var _by_right := false


func _init() -> void:
	# Before the player moves in the same step.
	process_physics_priority = -5


func is_busy() -> bool:
	return phase != Phase.NONE


# --- In and out ------------------------------------------------------------------------------------------

## Walk to the driver's door and get in.
func enter(to: Car) -> void:
	car = to
	var player := Game.player as PlayerBody
	player.can_move = false
	_go(Phase.WALK)
	_way = _path_round(player.global_position)
	view.follow(car)
	view.take_over()


## Sit in it at once, without walking or doors.
func enter_now(to: Car) -> void:
	car = to
	var player := Game.player as PlayerBody
	player.can_move = false
	view.follow(car)
	view.take_over()
	view.settle()
	car.admit(player)
	player.sit_down(car.seat)
	car.start()
	_go(Phase.DRIVE)
	_begin()


## The driver stops and gets out. A pedal pressed meanwhile means he has thought better of it.
func leave() -> void:
	if phase == Phase.DRIVE:
		_wants_out = true


## Out of the seat at once: the car is lost, or the player was put somewhere else.
func drop() -> void:
	if phase == Phase.NONE:
		return
	var was := car
	car.let_go()
	car.handbrake = 1.0
	car.door_goal = Vector2.ZERO
	car.stop()
	car = null
	_finish(was)


func _go(to: Phase) -> void:
	phase = to
	_clock = 0.0
	_moved = false


func _begin() -> void:
	car.handbrake = 0.0
	car.release()
	_wants_out = false
	started.emit(car)
	Events.vehicle_entered.emit(car)


func _finish(was: Car) -> void:
	phase = Phase.NONE
	var player := Game.player as PlayerBody
	if is_instance_valid(player):
		player.can_move = true
	view.give_back()
	ended.emit(was)
	Events.vehicle_left.emit(was)


# --- Every step --------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if phase == Phase.NONE:
		return
	_clock += delta
	match phase:
		Phase.WALK:
			_walk(delta)
		Phase.CLIMB_IN:
			_climb_in()
		Phase.DRIVE:
			_drive()
		Phase.CLIMB_OUT:
			_climb_out()


func _walk(delta: float) -> void:
	var player := Game.player as PlayerBody
	var here := player.global_position
	while _way.size() > 0 and Vector2(_way[0].x - here.x, _way[0].z - here.z).length() < (0.28 if _way.size() == 1 else 0.55):
		_way.remove_at(0)
	# The door swings open as he comes near.
	if _way.size() <= 1 and here.distance_to(car.seat.get_beside()) < 1.5:
		car.open_door()
	if _way.is_empty() or _clock > PATIENCE:
		player.velocity = Vector3.ZERO
		car.open_door()
		_go(Phase.CLIMB_IN)
		return
	var to := _way[0] - here
	to.y = 0.0
	# The body brakes by itself as nobody steers it; a step's worth of that is added.
	var pace := STRIDE + player.braking * delta
	player.velocity = Vector3(to.normalized().x * pace, player.velocity.y, to.normalized().z * pace)


func _climb_in() -> void:
	var player := Game.player as PlayerBody
	if not _moved:
		if car.model.doors.x < 0.7 and _clock < 0.6:
			return
		_moved = true
		_clock = 0.0
		car.admit(player)
		player.sit_down(car.seat)
	if _clock > DriverSeat.GET_IN * 0.8:
		car.shut_door()
	if _clock > DriverSeat.GET_IN + 0.15:
		car.start()
		_go(Phase.DRIVE)
		_begin()


func _drive() -> void:
	var player := Game.player as PlayerBody
	if player.seat != car.seat:
		# Taken by the light, or a stored day has begun.
		drop()
		return
	car.pedal = Input.get_action_strength(&"drive_accelerate")
	car.brake = Input.get_action_strength(&"drive_brake")
	car.back = Input.get_action_strength(&"drive_reverse")
	car.wheel = Input.get_action_strength(&"steer_right") - Input.get_action_strength(&"steer_left")
	car.handbrake = Input.get_action_strength(&"handbrake")
	if not _wants_out:
		return
	if car.pedal > 0.1 or car.back > 0.1:
		_wants_out = false
		return
	car.brake = 1.0
	if absf(car.speed) < SLOW and car.linear_velocity.length() < SLOW * 1.5:
		_find_exit()


func _climb_out() -> void:
	var player := Game.player as PlayerBody
	car.let_go()
	car.brake = 1.0
	if not _moved:
		var open := car.model.doors.y if _by_right else car.model.doors.x
		if open < 0.75 and _clock < 0.7:
			return
		_moved = true
		_clock = 0.0
		player.stand_up(_exit, _heading())
		return
	if _clock > DriverSeat.GET_OUT * 0.85:
		car.shut_door(_by_right)
	if _clock > DriverSeat.GET_OUT:
		var was := car
		car = null
		was.let_go()
		_finish(was)


# --- Places ----------------------------------------------------------------------------------------------------

## Round the car to the driver's door, by its corners and not through it.
func _path_round(from: Vector3) -> PackedVector3Array:
	var s := car.kind.shape
	var inside := car.global_transform.affine_inverse()
	var here := inside * from
	var goal := car.seat.position + car.seat.beside
	var side := s.size.x * 0.5 + 0.55
	var end := s.size.z * 0.5 + 0.5
	var out := PackedVector3Array()
	if here.x > -s.size.x * 0.5:
		# From the other side: by whichever end is nearer.
		var by := -end if absf(here.z + end) + absf(goal.z + end) < absf(here.z - end) + absf(goal.z - end) else end
		if here.x > s.size.x * 0.5 and absf(here.z) < end:
			out.append(Vector3(side, 0.0, by))
		out.append(Vector3(-side, 0.0, by))
	out.append(Vector3(minf(goal.x, -side), 0.0, goal.z))
	for i in out.size():
		var at := car.global_transform * out[i]
		at.y = Game.world.get_floor_height(at.x, at.z)
		out[i] = at
	return out


## Where there is room to stand: beside the driver's door, the other one, behind or in front.
func _find_exit() -> void:
	var s := car.kind.shape
	var side := s.size.x * 0.5 + 0.5
	var places: Array[Vector3] = [
		car.seat.position + car.seat.beside, Vector3(-side, 0.0, s.seat.z + 0.7), Vector3(-side, 0.0, s.seat.z - 0.7),
		Vector3(side, 0.0, s.seat.z), Vector3(side, 0.0, s.seat.z + 0.7),
		Vector3(0.0, 0.0, s.size.z * 0.5 + 0.55), Vector3(0.0, 0.0, -s.size.z * 0.5 - 0.55)]
	for i in places.size():
		var at := car.global_transform * places[i]
		var floor_ := Game.world.get_floor_height(at.x, at.z)
		if absf(floor_ - at.y) > 1.3 or not _is_free(Vector3(at.x, floor_, at.z)):
			continue
		_exit = Vector3(at.x, floor_ + 0.02, at.z)
		_by_right = i == 3 or i == 4
		car.stop()
		car.handbrake = 1.0
		Sfx.play_3d(&"handbrake", car.global_position)
		car.open_door(_by_right)
		_go(Phase.CLIMB_OUT)
		return
	# No room on any side: he stays, and may drive on.
	_wants_out = false
	Events.notice.emit("No room to get out here", 1)


## Somewhere free this far from a place that no one should be at, on the driver's side if possible.
func escape(from: Vector3, far: float) -> Vector3:
	var first := car.global_transform * (car.seat.position + car.seat.beside) - from
	var begin := atan2(first.x, first.z)
	for more: float in [0.0, 1.5, 3.0]:
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
			var at := from + Vector3(sin(begin + turn), 0.0, cos(begin + turn)) * (far + more)
			at.y = Game.world.get_floor_height(at.x, at.z)
			if absf(at.y - from.y) < 3.0 and _is_free(at):
				return at + Vector3.UP * 0.02
	return Vector3(from.x, Game.world.get_floor_height(from.x, from.z) + 0.02, from.z) + first.normalized() * far


func _is_free(at: Vector3) -> bool:
	if Game.world.get_water_depth(at.x, at.z) > 1.1:
		return false
	var space := car.get_world_3d().direct_space_state
	var form := CapsuleShape3D.new()
	form.radius = WIDE
	form.height = TALL
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = form
	query.collision_mask = SOLID
	query.exclude = [car.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (TALL * 0.5 + 0.22))
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# Not through a wall either.
	var from := car.global_transform * (car.seat.position + Vector3.UP * 0.35)
	var ray := PhysicsRayQueryParameters3D.create(from, at + Vector3.UP * 1.0, SOLID, [car.get_rid()])
	return space.intersect_ray(ray).is_empty()


## Whoever gets out looks where the camera looked.
func _heading() -> float:
	return view.yaw
