class_name TrafficCar
extends AnimatableBody3D
## A car that somebody else drives. It has no physics of its own: it runs along the lanes of the road
## graph with its wheels on the ground, keeps its distance and stops for whoever is in the way. When
## something terrible comes near, its driver brakes at the side of the road, gets out and runs, and
## the car stays there with its door open.

signal abandoned(car: TrafficCar)

enum State { DRIVES, STOPS, LEFT }
## How a driver stops who has seen a machine: at the side, across the road, or after going back a little.
enum Manner { ASIDE, ACROSS, BACK }

## Metres a second squared: pulling away, braking as one does, and as hard as it goes.
const GO := 1.7
const EASY := 2.4
const HARD := 7.0
## Seconds he keeps behind the one in front, and metres when both stand.
const HEADWAY := 1.4
const STAND := 2.6
## Metres he goes back before he gives up, how fast, and how far the car turns across the road (radians).
const RETREAT := 13.0
const BACKWARDS := 4.8
const SKEW := 0.55
## The model with an inside is shown up to this distance from the camera (LOW, MEDIUM, HIGH, ULTRA).
const NEAR: Array[float] = [24.0, 42.0, 55.0, 70.0]
## The same for one that stands with its door open: that shows from farther away.
const NEAR_OPEN: Array[float] = [48.0, 75.0, 90.0, 110.0]
## From here on the coarsest one will do.
const SPECK: Array[float] = [75.0, 130.0, 190.0, 260.0]

var kind: CarKind
var look: CarLook
## The parked car of the world that drives here, and where it had stood.
var id := -1
var home := Transform3D.IDENTITY
var state := State.DRIVES
var speed := 0.0
## Metres that are free ahead, and how fast the one in front goes (VehicleTraffic tells).
var gap := INF
var leading := 0.0
## Metres to somebody on foot who is in the way. For him the car always stops in time.
var person := INF
## It waits before a narrow place for somebody who comes the other way; how long it has stood by now;
## and how long until its driver looks again for things that stand on the road.
var waits := false
## Up to here it has the narrow place it is in for itself; INF when it is in none.
var claim := Vector3.INF
var waited := 0.0
var unseen := 0.0
## How much faster than usual its driver wants to go.
var hurry := 1.0
var lights := false
## Which door stands open, 0..1.
var door := 0.0
var way: TrafficWay
## Metres along `way` at which the front axle is.
var along := 0.0

var _aside := 0.0
var _aside_goal := 0.0
var _skew := 0.0
var _skew_goal := 0.0
## Seconds until the driver reacts, INF when he has seen nothing; and metres he still goes back.
var _fright := INF
var _retreat := 0.0
var _clock := 0.0
var _change := 0.0
var _wheels: Array[CarWheel] = []
var _model: CarModel
## The same in one piece, for a look from farther away.
var _far: MeshInstance3D
var _driver: PersonFigure
var _motor: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _keeps_door := true


func dress_up(of: CarLook, object: int) -> void:
	look = of
	kind = of.kind
	id = object
	sync_to_physics = false
	collision_layer = 1 << 1
	collision_mask = 0
	var s := kind.shape
	var box := BoxShape3D.new()
	box.size = Vector3(s.size.x - 0.05, s.size.y - 0.35, s.size.z - 0.05)
	var part := CollisionShape3D.new()
	part.shape = box
	part.position.y = 0.3 + box.size.y * 0.5
	add_child(part)
	for i in 4:
		_wheels.append(CarWheel.new(s.hub(i), s.wheel_radius, [] as Array[RID]))
	_far = MeshInstance3D.new()
	_far.mesh = of.still
	_far.visibility_range_end = 480.0
	add_child(_far)
	if object >= 0:
		Game.world.dress_object(_far, object)


## Begins to drive along this way, at this speed.
func start(on: TrafficWay, begin: float) -> void:
	way = on
	state = State.DRIVES
	speed = begin
	_aside = 0.0
	_aside_goal = 0.0
	_skew = 0.0
	_skew_goal = 0.0
	_fright = INF
	_retreat = 0.0
	hurry = 1.0
	door = 0.0
	gap = INF
	person = INF
	waits = false
	claim = Vector3.INF
	waited = 0.0
	along = kind.shape.wheelbase() + 1.0
	_stand()
	reset_physics_interpolation()


## Begins from where it is parked at the kerb. False: this way does not pass there.
func pull_out(on: TrafficWay, from: Transform3D) -> bool:
	start(on, 0.0)
	var axle := from * Vector3(0.0, 0.0, kind.shape.front_axle)
	var where := on.locate(axle, along, 40.0, 4.0)
	if where.x == INF or where.x < along:
		return false
	along = where.x
	on.kerb = Vector2(where.y, along + 0.5)
	_stand()
	reset_physics_interpolation()
	return true


## More road ahead; what lies behind is forgotten.
func go_on(points: PackedVector3Array, fast: PackedFloat32Array) -> void:
	along -= way.extend(points, fast, along - kind.shape.wheelbase() - RETREAT - 6.0)


## Metres of road that are still known ahead.
func left_ahead() -> float:
	return way.length() - along if way else 0.0


## The place this many metres ahead of the front axle.
func place_at(ahead: float) -> Vector3:
	return way.at(along + ahead)


## How far the front end is along the way.
func front() -> float:
	return along + kind.shape.size.z * 0.5 + kind.shape.front_axle


## The driver has seen something no one should stay near, and his foot is on the brake after so many
## seconds. room: metres to the edge of the road.
func flee(room: float, manner := Manner.ASIDE, after := 0.0) -> void:
	if state != State.DRIVES or is_scared():
		return
	_fright = after
	_aside_goal = 0.0
	match manner:
		Manner.ASIDE:
			_aside_goal = clampf(room - kind.shape.size.x * 0.5 + 0.25, 0.0, 1.4)
		Manner.ACROSS:
			_skew_goal = SKEW * (0.55 + 0.45 * fposmod(id * 0.31, 1.0))
		Manner.BACK:
			_retreat = RETREAT
	_keeps_door = id % 4 != 0


func is_scared() -> bool:
	return _fright < INF


func _stop_now() -> void:
	state = State.STOPS
	if speed > 7.0:
		Sfx.play_3d(&"tyre_skid", global_position)


## As it stood when a stored day was left.
func stand_left(at: Transform3D, open: float) -> void:
	state = State.LEFT
	speed = 0.0
	door = open
	global_transform = at
	reset_physics_interpolation()


func describe() -> WorldObject:
	var out := WorldObject.new()
	out.id = id
	out.kind = kind.thing
	out.model = kind.shape.model
	out.size = kind.shape.size
	out.place = global_transform
	return out


## Whether its brake lamps are lit.
func is_stopping() -> bool:
	return (_change < -0.6 and speed > -0.05) or (state == State.DRIVES and speed < 0.1)


## Its driver, to sit on in a car that is no longer one of the traffic; null when he cannot be seen.
func take_driver() -> PersonFigure:
	var figure := _driver
	_driver = null
	if figure:
		remove_child(figure)
	return figure


## Whether its driver is gone.
func is_empty() -> bool:
	return state == State.LEFT and _driver == null


# --- Every step ------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_clock += delta
	if state == State.DRIVES and is_scared():
		_fright -= delta
		if _fright <= 0.0:
			_stop_now()
	match state:
		State.DRIVES, State.STOPS:
			if state == State.STOPS and speed <= 0.0 and _retreat > 0.0:
				_go_back(delta)
			else:
				_drive(delta)
			if state == State.STOPS and speed <= 0.0 and _retreat <= 0.0:
				_climb_out()
		State.LEFT:
			var goal := 1.0 if _clock < 1.6 or _keeps_door else 0.0
			door = move_toward(door, goal, delta * 1.8)
			if _driver and door > 0.7:
				_step_out()
			if _motor and _clock > 9.0 + float(id % 11):
				_motor.stop()
	for w in _wheels:
		w.spin = speed / w.radius
		w.turned = fposmod(w.turned + w.spin * delta, TAU)


func _drive(delta: float) -> void:
	var wish := _wish()
	if state == State.STOPS:
		wish = minf(-HARD * 0.85, wish)
	_change = move_toward(_change, wish, delta * (200.0 if person < 6.0 else 14.0))
	speed = maxf(speed + _change * delta, 0.0)
	if speed == 0.0 and _change < 0.0:
		_change = 0.0
	along += speed * delta
	gap = maxf(gap - (speed - leading) * delta, 0.1)
	person = maxf(person - speed * delta, 0.0)
	_aside = move_toward(_aside, _aside_goal, delta * minf(speed * 0.18, 1.5))
	if state == State.STOPS:
		_skew = move_toward(_skew, _skew_goal, delta * minf(speed * 0.10, 0.75))
	_stand()


## Backwards, away from what he has seen, until he loses heart.
func _go_back(delta: float) -> void:
	_change = -1.0
	speed = maxf(speed - 2.6 * delta, -minf(BACKWARDS, sqrt(2.0 * 5.0 * maxf(_retreat, 0.02))))
	var step := maxf(speed * delta, kind.shape.wheelbase() + 0.6 - along)
	along += step
	_retreat += step
	if _retreat < 0.05 or step > -0.0001:
		_retreat = 0.0
		speed = 0.0
	_stand()


## How hard the driver pulls away or brakes: as fast as the road allows, and as far from the one in
## front as he needs.
func _wish() -> float:
	if person < INF:
		# However late somebody steps into the road: harder than any real car if it has to be.
		return -maxf(HARD * 0.8, speed * speed / (2.0 * maxf(person - 0.9, 0.05)))
	var push := GO * hurry * (1.0 - pow(speed / (way.top_at(along) * hurry), 4.0))
	if gap < 200.0:
		var keep := STAND + maxf(speed * HEADWAY + speed * (speed - leading) / (2.0 * sqrt(GO * EASY)), 0.0)
		push -= GO * pow(keep / maxf(gap, 0.3), 2.0)
	return clampf(push, -HARD, GO * hurry)


## Both axles on the lane, all wheels on the ground.
func _stand() -> void:
	var s := kind.shape
	var front := _footed(along)
	var rear := _footed(along - s.wheelbase())
	var ahead := front - rear
	if ahead.length_squared() < 0.01:
		return
	ahead = ahead.normalized()
	var middle := (front + rear) * 0.5
	var up := Game.world.get_normal(middle.x, middle.z)
	if up.y < 0.85:
		up = Vector3.UP
	var turn := Basis.looking_at(ahead.rotated(up, _skew) if _skew != 0.0 else ahead, up)
	# The model's origin lies where its axles say.
	global_transform = Transform3D(turn, rear - turn * Vector3(0.0, 0.0, s.rear_axle))
	if _model and _model.visible:
		# The front wheels point where the front axle goes.
		_wheels[0].angle = clampf(ahead.signed_angle_to(_footed(along + 0.6) - front, Vector3.UP), -0.6, 0.6)
		_wheels[1].angle = _wheels[0].angle


func _footed(s: float) -> Vector3:
	var at := way.at(s)
	if _aside > 0.0:
		at += way.heading(s).cross(Vector3.UP) * _aside
	var ground := Game.world.get_floor_height(at.x, at.z)
	# On a bridge or under one the road itself knows better.
	if absf(ground - at.y) < 1.2:
		at.y = ground
	return at


# --- The driver --------------------------------------------------------------------------------------------------

func _climb_out() -> void:
	state = State.LEFT
	_clock = 0.0
	Sfx.play_3d(&"car_door_open", global_transform * kind.shape.seat)
	if _driver == null:
		_step_out()
	abandoned.emit(self)


## Gone from the seat, and a person of the valley runs away from the door.
func _step_out(at := Vector3.INF) -> void:
	if _driver:
		_driver.queue_free()
		_driver = null
	if at == Vector3.INF:
		at = global_transform * Vector3(-kind.shape.size.x * 0.5 - 0.55, 0.0, kind.shape.seat.z)
	at.y = Game.world.get_floor_height(at.x, at.z)
	Game.population.step_out(at, global_rotation.y + PI * 0.5, 1.0)


## A foot is coming down on the car: whoever is still in it is out, and clear of it.
func leave_now(foot: Vector3, clear: float) -> void:
	if state == State.LEFT and _driver == null:
		return
	state = State.LEFT
	speed = 0.0
	var away := global_position - foot
	away.y = 0.0
	away = away.normalized() if away.length() > 0.3 else global_basis.x
	_step_out(foot + away * clear)


# --- What one sees and hears ---------------------------------------------------------------------------------------

## The model with doors, wheels and driver near the camera, the parked one farther away.
func show_for(eye: Vector3) -> void:
	var far := eye.distance_to(global_position)
	var level := Settings.level()
	var near := far < (NEAR if door < 0.05 else NEAR_OPEN)[level] + (6.0 if _model and _model.visible else 0.0)
	if near and _model == null:
		_model = CarModel.new()
		_model.setup(look, _wheels)
		_model.dress(id)
		add_child(_model)
	if near and _driver == null and state != State.LEFT:
		_driver = Game.population.make_figure(1000 + absi(id))
		if _driver:
			add_child(_driver)
			_driver.position = kind.shape.seat - Vector3(0.0, PlayerBody.SEAT_HEIGHT, 0.0)
			_driver.hold(&"drive", 0.5)
			_driver.set_lively(false)
	if _model:
		_model.visible = near
	if _driver:
		_driver.visible = near
	_far.visible = not near
	_far.mesh = look.still if far < SPECK[level] else look.speck
	_hear(far)


func _process(_delta: float) -> void:
	if _model == null or not _model.visible:
		return
	_model.doors = Vector2(door, 0.0)
	_model.steer = -_wheels[0].angle / kind.lock
	_model.speed = speed
	_model.revs = _revs()
	_model.brake = 1.0 if _change < -0.6 else 0.0
	_model.pedal = clampf(_change / GO, 0.0, 1.0)
	_model.gear = 1 + int(speed / 6.5) if speed > 0.2 else 0
	_model.rain = Game.weather.get_rain()
	_model.lamps = Vector4(1.0 if lights else 0.0, (0.35 if lights else 0.0) + (0.65 if is_stopping() else 0.0), 1.0 if speed < -0.05 else 0.0, 0.0)


func _revs() -> float:
	if state == State.LEFT:
		return 0.14
	var share := fmod(speed / 6.5, 1.0) if speed > 6.5 else speed / 6.5
	return 0.16 + 0.42 * share


func _hear(far: float) -> void:
	if far > 90.0:
		for one: AudioStreamPlayer3D in [_motor, _roll]:
			if one and one.playing:
				one.stop()
		return
	if _motor == null:
		_motor = Sfx.attach(kind.engine_sound, self, false)
		_roll = Sfx.attach(&"tyre_roll_asphalt", self, false)
	if _motor and state != State.LEFT:
		if not _motor.playing:
			_motor.play()
		_motor.pitch_scale = clampf(_revs() * kind.top_revs / 2000.0, 0.4, 2.2)
	if _roll:
		if speed > 1.0 and not _roll.playing:
			_roll.play()
		elif speed <= 1.0 and _roll.playing:
			_roll.stop()
		_roll.pitch_scale = clampf(0.6 + speed / 28.0, 0.6, 1.6)
