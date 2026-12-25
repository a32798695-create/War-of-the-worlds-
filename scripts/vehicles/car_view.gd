class_name CarView
extends GameView
## The camera of whoever drives: on a soft pole behind the car, or in the driver's eyes. A finger
## turns it; left alone it comes back behind the car by itself.

## Pivot over the middle of the car, as a share of its height, and the pole's length behind it.
const OVER := 0.98
const POLE := 5.4
## Looks this far down from level when nobody touches it.
const REST := deg_to_rad(-10.5)
const EYES_REST := deg_to_rad(-4.5)
const PITCH := Vector2(deg_to_rad(-55.0), deg_to_rad(18.0))
## Seconds without a finger until it goes back.
const WAIT := 1.4
## Seconds the picture takes from the walker's camera to this one, and back.
const TAKE := 1.0
const GIVE := 0.75

var car: Car

## Where the finger has turned it to, seen from the car: 0 is straight on.
var _aside := 0.0
var _tilt := REST
var _heading := 0.0
var _still := 10.0
var _boom := CameraBoom.new()
var _out := 1.0
var _from := Transform3D.IDENTITY
var _from_fov := 70.0
var _blend := 1.0
var _giving := false
var _push := Vector3.ZERO
var _speed := 0.0
var _shakes: Array[Dictionary] = []
var _noise := FastNoiseLite.new()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 20
	_noise.frequency = 1.0
	_boom.quickness = 2.2
	_boom.room = 0.25
	_boom.clearance = 0.45
	Events.camera_shake.connect(_shake)
	set_process(false)


# --- In charge ----------------------------------------------------------------------------------------------

## Starts where the picture is now and moves over to the car.
func follow(to: Car) -> void:
	car = to
	var before := get_viewport().get_camera_3d()
	_from = before.global_transform if before else to.global_transform
	_from_fov = before.fov if before else 70.0
	_blend = 0.0
	_giving = false
	_heading = to.global_rotation.y
	# The finger's turn is kept: the camera swings round slowly from where the walker looked.
	_aside = clampf(angle_difference(_heading, _from.basis.get_euler().y), -2.6, 2.6)
	_tilt = REST
	_still = 0.6
	_speed = 0.0
	_push = Vector3.ZERO
	_out = 1.0 if get_mode() == &"behind" else 0.0
	_boom.exclude = [to.get_rid(), (Game.player as CollisionObject3D).get_rid()]
	_boom.reset(_length())
	set_process(true)


## Without any way over.
func settle() -> void:
	_blend = 1.0
	_aside = 0.0
	_boom.reset(_length())


## Back to the eyes of the walker.
func give_back() -> void:
	if not is_in_charge():
		set_process(false)
		return
	_giving = true
	_from = camera.global_transform
	_from_fov = camera.fov
	_blend = 0.0


func get_modes() -> Array[StringName]:
	return [&"behind", &"eyes"]


func get_mode() -> StringName:
	return &"eyes" if int(Settings.get_value(&"gameplay", &"drive_view")) == 1 else &"behind"


func set_mode(mode: StringName) -> void:
	Settings.set_value(&"gameplay", &"drive_view", 1 if mode == &"eyes" else 0)
	Settings.save_settings()
	mode_changed.emit(mode)


func shows_player() -> bool:
	return _out > 0.3 or _blend < 0.6


func magnify(by: float) -> void:
	var far := float(Settings.get_value(&"gameplay", &"drive_distance"))
	Settings.set_value(&"gameplay", &"drive_distance", clampf(far - by, 0.5, 2.0))


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if not is_in_charge():
		return
	if event.is_action_pressed(&"zoom_in"):
		magnify(0.12)
	elif event.is_action_pressed(&"zoom_out"):
		magnify(-0.12)


# --- Every picture ----------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_instance_valid(car):
		if is_in_charge():
			_hand_over()
		return
	var turn := take_turn(delta)
	_look(turn, delta)
	var at := car.get_global_transform_interpolated()
	_speed = lerpf(_speed, car.speed, 1.0 - exp(-delta * 4.0))
	_out = move_toward(_out, 1.0 if get_mode() == &"behind" else 0.0, delta * 3.2)
	var share := smoothstep(0.0, 1.0, _out)
	var eyes := _eyes(at)
	var goal := eyes if _out <= 0.0 else _behind(at, delta)
	if _out > 0.0 and _out < 1.0:
		goal = eyes.interpolate_with(goal, share)
	var wide := float(Settings.get_value(&"graphics", &"fov"))
	var fov := wide + smoothstep(8.0, 38.0, absf(_speed)) * lerpf(5.0, 9.0, share)
	goal = _trembled(goal, delta)
	_blend = minf(_blend + delta / (GIVE if _giving else TAKE), 1.0)
	var ease_ := smoothstep(0.0, 1.0, _blend)
	if _giving:
		var back := (Game.player as PlayerBody).view
		goal = _from.interpolate_with(back.camera.global_transform, ease_)
		fov = lerpf(_from_fov, back.camera.fov, ease_)
	elif _blend < 1.0:
		goal = _from.interpolate_with(goal, ease_)
		fov = lerpf(_from_fov, fov, ease_)
	global_transform = goal
	camera.fov = fov
	yaw = goal.basis.get_euler().y
	pitch = goal.basis.get_euler().x
	if _giving and _blend >= 1.0:
		_hand_over()


func _hand_over() -> void:
	_giving = false
	car = null
	set_process(false)
	(Game.player as PlayerBody).view.take_over()


func _look(turn: Vector2, delta: float) -> void:
	var rest := REST if get_mode() == &"behind" else EYES_REST
	if turn.length_squared() > 1e-8:
		_still = 0.0
		_aside = wrapf(_aside - turn.x, -PI, PI)
		_tilt = clampf(_tilt - turn.y, PITCH.x, PITCH.y)
	else:
		_still += delta
	if get_mode() == &"eyes":
		_aside = clampf(_aside, -2.3, 2.3)
	# It comes back once the hand is off, the faster the car goes.
	var back := smoothstep(WAIT, WAIT + 1.2, _still) * smoothstep(1.0, 6.0, absf(car.speed))
	_aside *= exp(-delta * 2.4 * back)
	_tilt = lerpf(_tilt, rest, 1.0 - exp(-delta * 1.8 * back))


func _length() -> float:
	var s := car.kind.shape.size.z
	return POLE * (s / 4.4) * float(Settings.get_value(&"gameplay", &"drive_distance"))


## Behind the car on the pole. It swings after the car when that turns and falls back a little when
## it gathers speed.
func _behind(at: Transform3D, delta: float) -> Transform3D:
	var ahead := -at.basis.z
	var flat := Vector2(ahead.x, ahead.z)
	if flat.length() > 0.2:
		var want := atan2(-ahead.x, -ahead.z)
		_heading = lerp_angle(_heading, want, 1.0 - exp(-delta * lerpf(3.0, 5.5, smoothstep(2.0, 22.0, absf(car.speed)))))
	var size := car.kind.shape.size
	var pivot := at * Vector3(0.0, 0.62, 0.05 * size.z) + Vector3.UP * (size.y * OVER - 0.62)
	_boom.length = _length() * (1.0 + 0.10 * smoothstep(3.0, 34.0, absf(_speed)))
	var gaze := Basis(Vector3.UP, _heading + _aside) * Basis(Vector3.RIGHT, _tilt)
	var place := _boom.place(get_world_3d().direct_space_state, pivot, gaze.z, delta)
	# Looks a little over the roof rather than at it.
	return Transform3D(gaze * Basis(Vector3.RIGHT, deg_to_rad(3.0)), place)


## In the driver's eyes: the head leans against the bends and looks into them.
func _eyes(at: Transform3D) -> Transform3D:
	var bob := float(Settings.get_value(&"gameplay", &"head_bob"))
	var local := at.basis.inverse() * car.linear_velocity
	_push = _push.lerp(Vector3(clampf(-local.x * 0.004, -0.03, 0.03), 0.0, 0.0) * bob, 0.2)
	var head := at * (car.seat.position + DriverSeat.EYES + _push)
	var into := -car.steering.now * 0.10 * smoothstep(0.5, 8.0, absf(car.speed))
	var level := Basis(Vector3.UP, at.basis.get_euler().y)
	var frame := at.basis.orthonormalized().slerp(level, 0.35)
	return Transform3D(frame * Basis(Vector3.UP, _aside + into) * Basis(Vector3.RIGHT, _tilt - REST + EYES_REST if get_mode() != &"eyes" else _tilt), head)


# --- What shakes it --------------------------------------------------------------------------------------------------

func _shake(at: Vector3, strength: float, radius: float, duration: float) -> void:
	if car == null or not is_in_charge():
		return
	var near := 1.0 - clampf(at.distance_to(car.global_position) / maxf(radius, 1.0), 0.0, 1.0)
	if near > 0.0 and strength > 0.0:
		_shakes.append({"power": strength * near * near, "left": duration, "length": maxf(duration, 0.05), "seed": randf() * 1000.0})


func _trembled(goal: Transform3D, delta: float) -> Transform3D:
	var total := Vector3.ZERO
	for i in range(_shakes.size() - 1, -1, -1):
		var one := _shakes[i]
		one.left -= delta
		if one.left <= 0.0:
			_shakes.remove_at(i)
			continue
		var age: float = one.length - one.left
		var t := age * 13.0 + float(one.seed)
		total += Vector3(_noise.get_noise_1d(t), _noise.get_noise_1d(t + 90.0) * 0.6, _noise.get_noise_1d(t + 190.0) * 0.5) * float(one.power) * pow(float(one.left) / float(one.length), 1.6)
	if total == Vector3.ZERO:
		return goal
	total = (total * 0.06 * float(Settings.get_value(&"gameplay", &"camera_shake"))).limit_length(0.09)
	goal.basis = goal.basis * Basis.from_euler(total)
	return goal
