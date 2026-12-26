class_name Car
extends CarBody
## A car somebody can sit in: the body with its model, the driver's seat, doors, lamps and voice.
## It knows nothing about who drives it.

## Its doors take this long, seconds.
const DOOR_TIME := 0.42
## Deeper water than this drowns the engine, metres above the wheels' lowest point.
const DROWNS := 0.62
## Seconds somebody who was driving it sits there after a crash before he gets out.
const DAZED := 0.5
## Seconds after which a driver who has left his seat is solid for the car again.
const APART := 0.3
## Seconds at rest after which a car that nobody drives is part of the ground.
const PARKED := 0.6
## Lower things pass under the car.
const KERB := 0.13
## Houses, things, trunks and posts.
const TIGHT := 1 << 0 | 1 << 1 | 1 << 6 | 1 << 9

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
var damage := CarDamage.new()
## Where its dust and smoke go, or null.
var dust: CarDust
## Who brings the cars it is about to strike to life, or null.
var fleet: VehicleFleet
## Somebody of the valley sits at the wheel, who gets out as soon as the car stands; his figure if he
## can be seen.
var is_manned := false

var _start_left := 0.0
var _told := -100
var _watch := CarWatch.new()
var _ram := CarRam.new()
var _rescue := CarRescue.new()
var _crew: PersonFigure
## Who may pass through the body, and for how long he has not been in the seat.
var _guest: PlayerBody
var _apart := 0.0
## Stands in something solid, as cars parked tight against a hedge do: until it is out of there
## neither houses nor things stop it.
var _wedged := false
var _look := 0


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
	struck.connect(_on_struck)
	damage.setup(self)


func _ready() -> void:
	model.dress(id)
	model.rain = Game.weather.get_rain()


# --- What a driver can do ---------------------------------------------------------------------------

func start() -> void:
	if is_on:
		return
	if engine.health <= CarDamage.DIES:
		Sfx.play_3d(&"engine_fail", global_position)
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


## The player's car has hit something: whoever listens is told how hard, 0..1 for 1 to 10 m/s. One blow
## is told once, even when it takes a few steps.
func _on_struck(at: Vector3, change: Vector3) -> void:
	var hard := change.length()
	var now := Engine.get_physics_frames()
	if _guest == null or hard < 1.0 or now < _told + 11:
		return
	_told = now
	Events.vehicle_crashed.emit(self, at, clampf((hard - 1.0) / 9.0, 0.0, 1.0))


## Something light broke that it ran into: where, and what that took of its speed, m/s.
func brushed(at: Vector3, loss: float) -> void:
	var now := Engine.get_physics_frames()
	if now < _told + 6:
		return
	_told = now
	if dust:
		dust.burst(at, linear_velocity, 3)
	if loss > 0.6:
		damage.add_dent(CarDamage.as_dent(self, at, 0.025 + loss * 0.012))
	if _guest:
		Events.vehicle_crashed.emit(self, at, clampf(loss / 9.0, 0.02, 0.4))


## Somebody was driving it when it was struck. figure: he, or null when he could not be seen.
func carry(figure: PersonFigure) -> void:
	is_manned = true
	_crew = figure
	if figure:
		add_child(figure)


## Whoever sat in it gets out and runs, once the car stands.
func _mind_crew() -> void:
	if rested < DAZED:
		return
	open_door()
	if model.doors.x < 0.7:
		return
	is_manned = false
	if _crew:
		_crew.queue_free()
		_crew = null
	var at := global_transform * Vector3(-kind.shape.size.x * 0.5 - 0.55, 0.0, kind.shape.seat.z)
	at.y = Game.world.get_floor_height(at.x, at.z)
	Game.population.step_out(at, global_rotation.y + PI * 0.5, 1.0)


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


## Let somebody climb in. His body is put into the seat and out of it in a single step, which would
## strike the car like a shell; so the two do not touch until he stands beside it.
func admit(who: PlayerBody) -> void:
	if _guest != who:
		_dismiss()
		_guest = who
		model.is_own = true
		add_collision_exception_with(who)
	_apart = 0.0


func _dismiss() -> void:
	if is_instance_valid(_guest):
		remove_collision_exception_with(_guest)
	_guest = null
	model.is_own = false


## Left by its driver and at rest: it may become a part of the world again.
func is_parked() -> bool:
	return freeze or (_guest == null and not is_on and handbrake > 0.5 and rested > PARKED)


## From now on it moves by itself.
func release() -> void:
	freeze = false
	_wedged = _is_in_something()
	collision_mask = MASK & ~TIGHT if _wedged else MASK


## Whether anything but the ground itself reaches into the car, from just over the kerbs to the roof.
func _is_in_something() -> bool:
	var s := look.kind.shape
	var box := BoxShape3D.new()
	box.size = Vector3(s.size.x - 0.06, s.size.y - KERB - 0.09, s.size.z - 0.06)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = TIGHT
	query.exclude = [get_rid()]
	query.transform = global_transform.translated_local(Vector3(0.0, KERB + box.size.y * 0.5, 0.0))
	return not is_free(get_world_3d().direct_space_state, query)


## Whether nothing but the ground itself is where the query looks.
static func is_free(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D) -> bool:
	for hit in space.intersect_shape(query, 8):
		var shape := PhysicsServer3D.body_get_shape(hit.rid, hit.shape)
		if PhysicsServer3D.shape_get_type(shape) != PhysicsServer3D.SHAPE_HEIGHTMAP:
			return false
	return true


# --- Every step ---------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not freeze:
		_watch.look(self, delta)
		if fleet:
			_ram.look(self, fleet, delta)
		if dust:
			dust.trail(self, delta)
	if not freeze or _rescue.is_busy():
		_rescue.look(self, delta)
	damage.work(delta)
	if is_manned:
		_mind_crew()
	if _guest:
		_apart = _apart + delta if is_instance_valid(_guest) and _guest.seat != seat else 0.0
		if _apart > APART or not is_instance_valid(_guest):
			_dismiss()
	elif not freeze and is_parked() and not _rescue.is_waiting():
		# Parked for good: nothing pushes it about any more, and it costs nothing.
		freeze = true
	if _wedged:
		_look += 1
		if _look % 6 == 0 and not _is_in_something():
			_wedged = false
			collision_mask = MASK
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
