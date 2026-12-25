class_name TrafficCar
extends AnimatableBody3D
## A car that somebody else drives. It has no physics of its own: it runs along the lanes of the road
## graph with its wheels on the ground, keeps its distance and stops for whoever is in the way. When
## something terrible comes near, its driver brakes at the side of the road, gets out and runs, and
## the car stays there with its door open.

signal abandoned(car: TrafficCar)

enum State { DRIVES, STOPS, LEFT }

## Metres a second squared: pulling away, braking as one does, and as hard as it goes.
const GO := 1.7
const EASY := 2.4
const HARD := 7.0
## What a driver takes in a bend, sideways.
const BEND := 2.8
## Seconds he keeps behind the one in front, and metres when both stand.
const HEADWAY := 1.4
const STAND := 2.6
## The model with an inside is shown up to this distance from the camera.
const NEAR := 42.0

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
var lights := false
## Which door stands open, 0..1.
var door := 0.0
## Points of the lane from behind the car to well ahead of it, and what one drives there. The car runs
## on the smooth curve through the middles between them.
var way := PackedVector3Array()
var paces := PackedFloat32Array()
## Metres along `way` at which the front axle is.
var along := 0.0

## Metres along the way to each point, and to the middle after it; the most one can drive at a point.
var _long := PackedFloat32Array()
var _mids := PackedFloat32Array()
var _tops := PackedFloat32Array()
var _aside := 0.0
var _aside_goal := 0.0
var _clock := 0.0
var _change := 0.0
var _wheels: Array[CarWheel] = []
var _model: CarModel
var _far: MeshInstance3D
var _driver: PersonFigure
var _motor: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _keeps_door := true


func dress_up(of: CarLook, parked: Mesh, object: int) -> void:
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
	_far.mesh = parked
	_far.visibility_range_end = 480.0
	add_child(_far)
	if object >= 0:
		Game.world.dress_object(_far, object)


## Begins to drive along these points, at this speed.
func start(points: PackedVector3Array, fast: PackedFloat32Array, begin: float) -> void:
	way = points
	paces = fast
	_measure()
	state = State.DRIVES
	speed = begin
	_aside = 0.0
	_aside_goal = 0.0
	door = 0.0
	gap = INF
	person = INF
	along = kind.shape.wheelbase() + 1.0
	_stand()
	reset_physics_interpolation()


## More road ahead; what lies behind is forgotten.
func go_on(points: PackedVector3Array, fast: PackedFloat32Array) -> void:
	var drop := 0
	while drop < way.size() - 2 and _long[drop + 1] < along - kind.shape.wheelbase() - 6.0:
		drop += 1
	along -= _long[drop]
	way = way.slice(drop)
	paces = paces.slice(drop)
	way.append_array(points)
	paces.append_array(fast)
	_measure()


## Metres of road that are still known ahead.
func left_ahead() -> float:
	return _long[_long.size() - 1] - along if _long.size() > 0 else 0.0


## The driver has seen something no one should stay near. room: metres to the edge of the road.
func flee(room: float) -> void:
	if state != State.DRIVES:
		return
	state = State.STOPS
	_aside_goal = clampf(room - kind.shape.size.x * 0.5 + 0.25, 0.0, 1.4)
	_keeps_door = id % 4 != 0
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
	var object := Game.world.get_object(id)
	if object:
		object.place = global_transform
	return object


## The place this many metres ahead of the front axle, in the middle of its way.
func place_at(ahead: float) -> Vector3:
	return _on(along + ahead)


# --- Every step ------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_clock += delta
	match state:
		State.DRIVES, State.STOPS:
			_drive(delta)
			if state == State.STOPS and speed <= 0.0:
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
	_stand()


## How hard the driver pulls away or brakes: as fast as the road allows, and as far from the one in
## front as he needs.
func _wish() -> float:
	if person < INF:
		# However late somebody steps into the road: harder than any real car if it has to be.
		return -maxf(HARD * 0.8, speed * speed / (2.0 * maxf(person - 0.9, 0.05)))
	var push := GO * (1.0 - pow(speed / _top_at(along), 4.0))
	if gap < 200.0:
		var keep := STAND + maxf(speed * HEADWAY + speed * (speed - leading) / (2.0 * sqrt(GO * EASY)), 0.0)
		push -= GO * pow(keep / maxf(gap, 0.3), 2.0)
	return clampf(push, -HARD, GO)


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
	var turn := Basis.looking_at(ahead, up)
	# The model's origin lies where its axles say.
	global_transform = Transform3D(turn, rear - turn * Vector3(0.0, 0.0, s.rear_axle))
	var steer := ahead.signed_angle_to(_heading(along + 0.5), Vector3.UP)
	_wheels[0].angle = clampf(steer, -0.6, 0.6)
	_wheels[1].angle = _wheels[0].angle


func _footed(s: float) -> Vector3:
	var at := _on(s)
	if _aside > 0.0:
		at += _heading(s).cross(Vector3.UP) * _aside
	var ground := Game.world.get_floor_height(at.x, at.z)
	# On a bridge or under one the road itself knows better.
	if absf(ground - at.y) < 1.2:
		at.y = ground
	return at


## Which piece of the curve is at s: it bends round the point after the middle that lies behind.
func _piece(s: float) -> int:
	return clampi(_mids.bsearch(s, false) - 1, 0, way.size() - 3)


func _on(s: float) -> Vector3:
	var i := _piece(s)
	var t := (s - _mids[i]) / maxf(_mids[i + 1] - _mids[i], 0.01)
	var from := (way[i] + way[i + 1]) * 0.5
	var to := (way[i + 1] + way[i + 2]) * 0.5
	if t <= 0.0:
		return from + (way[i + 1] - way[i]).normalized() * (s - _mids[i])
	return from.lerp(way[i + 1], t).lerp(way[i + 1].lerp(to, t), t)


func _heading(s: float) -> Vector3:
	var i := _piece(s)
	var t := clampf((s - _mids[i]) / maxf(_mids[i + 1] - _mids[i], 0.01), 0.0, 1.0)
	var ahead := (way[i + 1] - way[i]).lerp(way[i + 2] - way[i + 1], t)
	ahead.y = 0.0
	return ahead.normalized() if ahead.length_squared() > 0.01 else -global_basis.z


func _top_at(s: float) -> float:
	var i := clampi(_long.bsearch(s, false) - 1, 0, way.size() - 2)
	return maxf(lerpf(_tops[i], _tops[i + 1], clampf((s - _long[i]) / maxf(_long[i + 1] - _long[i], 0.01), 0.0, 1.0)), 2.0)


## Lengths, and how fast one may be at each point so that all bends after it can still be taken.
func _measure() -> void:
	var count := way.size()
	_long.resize(count)
	_mids.resize(count - 1)
	_tops = paces.duplicate()
	_long[0] = 0.0
	for i in range(1, count):
		_long[i] = _long[i - 1] + Vector2(way[i].x - way[i - 1].x, way[i].z - way[i - 1].z).length()
		_mids[i - 1] = (_long[i - 1] + _long[i]) * 0.5
	for i in range(1, count - 1):
		var into := Vector2(way[i].x - way[i - 1].x, way[i].z - way[i - 1].z) * 0.5
		var out := Vector2(way[i + 1].x - way[i].x, way[i + 1].z - way[i].z) * 0.5
		var bend := 4.0 * absf(into.cross(out)) / maxf(pow((into + out).length(), 3.0), 0.01)
		_tops[i] = minf(_tops[i], sqrt(BEND / maxf(bend, 0.001)))
	for i in range(count - 2, -1, -1):
		# Slow already half a piece before the point, where the curve round it begins.
		_tops[i] = minf(_tops[i], sqrt(_tops[i + 1] * _tops[i + 1] + 2.0 * EASY * 0.75 * (_long[i + 1] - _long[i])))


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
	var near := far < (NEAR if _model == null or not _model.visible else NEAR + 6.0)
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
	var stops := _change < -0.6 or (state == State.DRIVES and speed < 0.1)
	_model.lamps = Vector4(1.0 if lights else 0.0, (0.35 if lights else 0.0) + (0.65 if stops else 0.0), 0.0, 0.0)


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
