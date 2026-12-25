class_name Car
extends CarBody
## A car somebody can sit in: the body with its model, the driver's seat, doors, lamps and voice.
## It knows nothing about who drives it.

## Its doors take this long, seconds.
const DOOR_TIME := 0.42
## Deeper water than this drowns the engine, metres above the wheels' lowest point.
const DROWNS := 0.62

## Which object of the world it was and will be again; -1: none.
var id := -1
var look: CarLook
var model := CarModel.new()
var seat := DriverSeat.new()
var lamps := CarLamps.new()
var voice := CarVoice.new()
## Where the doors are going: 0 shut, 1 open.
var door_goal := Vector2.ZERO
## Whether the engine is meant to run.
var is_on := false

var _start_left := 0.0


## Everything a car needs, still outside of the tree.
func dress_up(of: CarLook, object: int) -> void:
	look = of
	id = object
	setup(of.kind)
	add_child(model)
	model.setup(of, wheels)
	seat.position = of.kind.shape.seat
	seat.beside = Vector3(-0.95, -of.kind.shape.seat.y, 0.05)
	add_child(seat)
	lamps.setup(self)
	add_child(lamps)
	voice.setup(self)
	add_child(voice)


func _ready() -> void:
	model.dress(id)
	model.rain = Game.weather.get_rain()


# --- What a driver can do ---------------------------------------------------------------------------

func start() -> void:
	if is_on:
		return
	is_on = true
	_start_left = 0.75
	voice.start()


func stop() -> void:
	if not is_on:
		return
	is_on = false
	engine.running = false
	voice.stop()


func open_door(right := false) -> void:
	_move_door(right, 1.0)


func shut_door(right := false) -> void:
	_move_door(right, 0.0)


func _move_door(right: bool, goal: float) -> void:
	var axis := 1 if right else 0
	if is_equal_approx(door_goal[axis], goal):
		return
	door_goal[axis] = goal
	if goal > 0.5:
		Sfx.play_3d(&"car_door_open", get_door(right))


## Middle of the opening of a front door.
func get_door(right := false) -> Vector3:
	var s := look.kind.shape
	return global_transform * Vector3((s.size.x if right else -s.size.x) * 0.5, s.seat.y + 0.25, s.hinge_low.z + s.door_length * 0.6)


## Up, and slower than somebody walks.
func is_upright() -> bool:
	return global_basis.y.y > 0.55


## The car as an object of the world, where it stands now.
func describe() -> WorldObject:
	var out := Game.world.get_object(id) if id >= 0 else null
	if out == null:
		out = WorldObject.new()
		out.id = id
		out.kind = kind.thing
		out.model = kind.shape.model
		out.size = kind.shape.size
	out.place = global_transform
	return out


func get_condition() -> float:
	return engine.health


# --- Every step ---------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _start_left > 0.0:
		_start_left -= delta
		if _start_left <= 0.0 and is_on:
			engine.running = true
	for axis in 2:
		var was := model.doors[axis]
		model.doors[axis] = move_toward(was, door_goal[axis], delta / DOOR_TIME)
		if was > 0.0 and model.doors[axis] <= 0.0:
			Sfx.play_3d(&"car_door_close", get_door(axis == 1))
	seat.steer = steering.now
	model.steer = steering.now
	model.speed = speed
	model.revs = engine.revs / engine.kind.top_revs if engine.running else 0.0
	model.pedal = maxf(pedal, back if is_backing else 0.0)
	model.brake = brake if is_braking else 0.0
	model.gear = engine.gear
	model.lamps = lamps.get_glow()
	if is_on:
		var depth := Game.world.get_water_height(global_position.x, global_position.z) - global_position.y
		if depth > DROWNS and depth < 30.0:
			Sfx.play_3d(&"engine_fail", global_position)
			engine.health = minf(engine.health, 0.15)
			stop()
