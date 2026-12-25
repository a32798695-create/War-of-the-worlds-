class_name PlayerView
extends GameView
## The eyes: looking, breathing, bobbing, leaning, shaking, zooming. The camera sits in them, or
## follows a few steps behind (PlayerFollow).
##
## The body moves in physics steps; the view follows its interpolated position
## every frame, so motion stays smooth at any frame rate.
##
## This node always stays where the eyes are and looks where they look, in every mode: hands,
## lamp, reach and everything else that asks for the view keep working. Only the camera moves.

const PITCH_LIMIT := deg_to_rad(87.0)
const ZOOM_FOV := Vector2(24.0, 6.0)
## So many degrees wider does the lens behind the person see in a room, where it cannot stand far away.
const UNDER_ROOF := 6.0
## Radians a second the view swings behind somebody who walks to the side, and the seconds it
## waits after a thumb has turned it.
const SWING := 0.95
const HANDS_OFF := 0.7

@export var body: PlayerBody

## 0 naked eye .. 1 glasses fully up.
var zoom := 0.0
## 0 widest .. 1 strongest magnification.
var magnification := 0.25
var raising_glasses := false
## Swing of the view this frame, for hands that lag behind (radians).
var sway := Vector2.ZERO

var _eye := 1.66
var _step_offset := 0.0
var _dip := 0.0
var _dip_speed := 0.0
var _roll := 0.0
var _lean := 0.0
var _clock := 0.0
var _shakes: Array[Dictionary] = []
var _noise := FastNoiseLite.new()
var _follow: PlayerFollow
## How far steps and trembling have moved the head from its place.
var _nod := Vector3.ZERO
var _widened := 0.0
var _untouched := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	yaw = body.rotation.y
	body.rotation = Vector3.ZERO
	_eye = body.stand_eye
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2
	Events.camera_shake.connect(shake)
	body.landed.connect(func(speed: float) -> void: _dip_speed -= minf(speed, 11.0) * 0.16)
	body.jumped.connect(func() -> void: _dip_speed -= 0.25)
	_follow = PlayerFollow.new(self)
	settle()
	take_over()


func get_modes() -> Array[StringName]:
	return [&"behind", &"eyes"]


func get_mode() -> StringName:
	return &"eyes" if int(Settings.get_value(&"gameplay", &"human_view")) == 1 else &"behind"


func set_mode(mode: StringName) -> void:
	Settings.set_value(&"gameplay", &"human_view", 1 if mode == &"eyes" else 0)
	Settings.save_settings()
	mode_changed.emit(mode)


## Nobody sees their own back through field glasses, nor with a wall so close behind them that the
## camera touches the head.
func shows_player() -> bool:
	return _follow.shows_figure()


## Metres the body was lifted over an edge and the eyes have not followed yet, below 0.
func get_step_offset() -> float:
	return _step_offset


func set_heading(new_yaw: float) -> void:
	yaw = new_yaw
	pitch = 0.0


## Jump straight to the body without easing.
func settle() -> void:
	_step_offset = 0.0
	_dip = 0.0
	_dip_speed = 0.0
	_place(body.global_position)
	_follow.reset(_wants_behind())
	camera.global_transform = _follow.place(global_transform, _nod, _wants_behind(), 0.0)


func soften_step(height: float) -> void:
	_step_offset -= height


## Tip the head sideways for a moment.
func roll(angle: float) -> void:
	_roll += angle


## strength about 1 is a machine's foot landing close by.
func shake(at: Vector3, strength: float, radius: float, duration: float) -> void:
	var near := 1.0 - clampf(at.distance_to(body.global_position) / maxf(radius, 1.0), 0.0, 1.0)
	if near > 0.0 and strength > 0.0:
		_shakes.append({"power": strength * near * near, "left": duration, "length": maxf(duration, 0.05), "seed": randf() * 1000.0})


## With the glasses up: closer (up to 1) or wider (down to -1). Otherwise the camera behind
## comes nearer or goes farther away.
func magnify(by: float) -> void:
	if zoom > 0.5:
		magnification = clampf(magnification + by, 0.0, 1.0)
	elif get_mode() == &"behind":
		Settings.set_value(&"gameplay", &"human_distance", float(Settings.get_value(&"gameplay", &"human_distance")) - by)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if not is_in_charge():
		return
	if event.is_action_pressed(&"zoom_in"):
		magnify(0.12)
	elif event.is_action_pressed(&"zoom_out"):
		magnify(-0.12)


func _process(delta: float) -> void:
	_clock += delta
	# Glasses slow the hand down in step with their magnification.
	var turn := take_turn(delta, camera.fov / float(Settings.get_value(&"graphics", &"fov")))
	if is_in_charge() and (body.can_move or raising_glasses):
		_look(turn + _swing_behind(turn, delta), delta)
	_spring(delta)
	_place(body.get_global_transform_interpolated().origin)
	camera.global_transform = _follow.place(global_transform, _nod, _wants_behind(), delta)
	_fit_lens(delta)


func _wants_behind() -> bool:
	return get_mode() == &"behind" and not raising_glasses


## Whoever walks to the side with one thumb alone sees where they go: the view turns after them.
func _swing_behind(turn: Vector2, delta: float) -> Vector2:
	_untouched = 0.0 if turn != Vector2.ZERO else _untouched + delta
	if _untouched < HANDS_OFF or _follow.out < 1.0 or body.seat or not bool(Settings.get_value(&"gameplay", &"swing_behind")):
		return Vector2.ZERO
	var side := Input.get_axis(&"move_left", &"move_right")
	var hurry := clampf(body.get_ground_speed() / body.run_speed, 0.0, 1.0)
	return Vector2(side * absf(side) * hurry * SWING * smoothstep(0.0, 0.6, _untouched - HANDS_OFF) * delta, 0.0)


func _look(turn: Vector2, delta: float) -> void:
	var before := Vector2(yaw, pitch)
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, -PITCH_LIMIT, PITCH_LIMIT)
	sway = sway.lerp(Vector2(angle_difference(before.x, yaw), pitch - before.y) / maxf(delta, 0.001), 1.0 - exp(-delta * 14.0))


## Knees and neck: soft landings, stairs without jolts, leaning into a run.
func _spring(delta: float) -> void:
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-delta * 13.0))
	var step := minf(delta, 0.033)
	_dip_speed += (-_dip * 150.0 - _dip_speed * 17.0) * step
	_dip = clampf(_dip + _dip_speed * step, -0.42, 0.2)
	var running := body.pace == PlayerBody.Pace.RUN
	_lean = lerpf(_lean, 0.022 if running else 0.0, 1.0 - exp(-delta * 4.0))
	var side := body.velocity.dot(Basis(Vector3.UP, yaw).x) / body.run_speed
	_roll = lerpf(_roll, -side * 0.020 - clampf(sway.x, -4.0, 4.0) * (0.006 if running else 0.0015), 1.0 - exp(-delta * 6.0))
	var goal := body.crouch_eye if body.crouched else body.stand_eye
	_eye = lerpf(_eye, goal, 1.0 - exp(-delta * 9.0))


func _place(at: Vector3) -> void:
	if body.seat and is_instance_valid(body.seat):
		at = body.seat.get_global_transform_interpolated().origin - Vector3.UP * (_eye - PlayerBody.SEAT_EYE)
	var bob := _bob()
	var tremble := _tremble()
	var turn := Basis(Vector3.UP, yaw)
	_nod = Vector3.UP * bob.y + turn.x * bob.x + turn * Vector3(tremble.z, tremble.x, 0.0) * 0.5
	global_position = at + Vector3.UP * (_eye + _step_offset + _dip) + _nod
	basis = turn * Basis(Vector3.RIGHT, pitch - _lean + tremble.x + bob.z * 0.35) * Basis(Vector3.BACK, _roll + tremble.z + bob.x * 0.22)
	rotate(Vector3.UP, tremble.y)


## Sideways, vertical and nodding motion of the head from the walking cycle.
func _bob() -> Vector3:
	var amount := float(Settings.get_value(&"gameplay", &"head_bob"))
	var breath := sin(_clock * 1.5) * 0.004 * (1.0 + 2.6 * (1.0 - body.stamina)) * (1.0 + zoom)
	if body.feet == null:
		return Vector3(0, breath, 0)
	var cycle := body.feet.cycle * PI
	var push := body.feet.effort * amount * (1.0 - 0.7 * zoom)
	return Vector3(sin(cycle) * 0.020 * push, breath * amount - absf(cos(cycle)) * 0.050 * push + 0.025 * push, sin(cycle * 2.0) * 0.010 * push)


func _tremble() -> Vector3:
	var total := Vector3.ZERO
	var delta := get_process_delta_time()
	for i in range(_shakes.size() - 1, -1, -1):
		var one := _shakes[i]
		one.left -= delta
		if one.left <= 0.0:
			_shakes.remove_at(i)
			continue
		var age: float = one.length - one.left
		var fade := pow(float(one.left) / float(one.length), 1.6) * smoothstep(0.0, 0.04, age + 0.01)
		var t := age * 13.0 + float(one.seed)
		total += Vector3(_noise.get_noise_1d(t), _noise.get_noise_1d(t + 90.0) * 0.6, _noise.get_noise_1d(t + 190.0) * 0.7) * float(one.power) * fade
	var limit := float(Settings.get_value(&"gameplay", &"camera_shake"))
	var strain := body.exposure.ratio * 0.006 if body.exposure else 0.0
	total += Vector3(sin(_clock * 31.0), cos(_clock * 27.0), sin(_clock * 23.0)) * strain
	return (total * 0.075 * limit).limit_length(0.10)


func _fit_lens(delta: float) -> void:
	zoom = move_toward(zoom, 1.0 if raising_glasses else 0.0, delta * 5.5)
	var wide := float(Settings.get_value(&"graphics", &"fov"))
	var hurry := smoothstep(body.walk_speed + 0.6, body.run_speed, body.get_ground_speed()) * 5.0
	var close := lerpf(ZOOM_FOV.x, ZOOM_FOV.y, magnification)
	_widened = move_toward(_widened, _follow.get_cover() * UNDER_ROOF, delta * 8.0)
	var goal := lerpf(wide + hurry + _widened, close, smoothstep(0.35, 1.0, zoom))
	camera.fov = lerpf(camera.fov, goal, 1.0 - exp(-delta * 16.0))
