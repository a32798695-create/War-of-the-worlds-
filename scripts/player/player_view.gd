class_name PlayerView
extends Node3D
## The eyes: looking, breathing, bobbing, leaning, shaking, zooming.
##
## The body moves in physics steps; the view follows its interpolated position
## every frame, so motion stays smooth at any frame rate.

const PITCH_LIMIT := deg_to_rad(87.0)
const ZOOM_FOV := Vector2(24.0, 6.0)

@export var body: PlayerBody
@export var camera: Camera3D

var yaw := 0.0
var pitch := 0.0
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
var _mouse := Vector2.ZERO
var _finger := Vector2.ZERO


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
	settle()


func set_heading(new_yaw: float) -> void:
	yaw = new_yaw
	pitch = 0.0


## Jump straight to the body without easing.
func settle() -> void:
	_step_offset = 0.0
	_dip = 0.0
	_dip_speed = 0.0
	_place(body.global_position)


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


## Turn by an angle in degrees, as a finger does it: x to the right, y down.
func drag(by: Vector2) -> void:
	_finger += by


## Move the glasses closer (up to 1) or wider (down to -1).
func magnify(by: float) -> void:
	magnification = clampf(magnification + by, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# Fingers also arrive as a made-up mouse. They turn the view through drag().
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.device != InputEvent.DEVICE_ID_EMULATION:
			_mouse += (event as InputEventMouseMotion).screen_relative
	elif zoom > 0.5:
		if event.is_action_pressed(&"zoom_in"):
			magnify(0.12)
		elif event.is_action_pressed(&"zoom_out"):
			magnify(-0.12)


func _process(delta: float) -> void:
	_clock += delta
	if body.can_move or raising_glasses:
		_look(delta)
	_mouse = Vector2.ZERO
	_finger = Vector2.ZERO
	_spring(delta)
	_place(body.get_global_transform_interpolated().origin)
	_fit_lens(delta)


func _look(delta: float) -> void:
	var before := Vector2(yaw, pitch)
	# Glasses slow the hand down in step with their magnification.
	var slow := camera.fov / float(Settings.get_value(&"graphics", &"fov"))
	var mouse := _mouse * deg_to_rad(float(Settings.get_value(&"controls", &"mouse_sensitivity"))) * 0.55
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	stick *= stick.length() * float(Settings.get_value(&"controls", &"stick_sensitivity")) * delta
	var finger := Vector2(deg_to_rad(_finger.x), deg_to_rad(_finger.y))
	var turn := (mouse + stick + finger) * slow
	if Settings.get_value(&"controls", &"invert_y"):
		turn.y = -turn.y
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
	var bob := _bob()
	var tremble := _tremble()
	var turn := Basis(Vector3.UP, yaw)
	global_position = at + Vector3.UP * (_eye + _step_offset + _dip + bob.y) + turn.x * bob.x
	basis = turn * Basis(Vector3.RIGHT, pitch - _lean + tremble.x + bob.z * 0.35) * Basis(Vector3.BACK, _roll + tremble.z + bob.x * 0.22)
	rotate(Vector3.UP, tremble.y)
	global_position += turn * Vector3(tremble.z, tremble.x, 0.0) * 0.5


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
	var goal := lerpf(wide + hurry, close, smoothstep(0.35, 1.0, zoom))
	camera.fov = lerpf(camera.fov, goal, 1.0 - exp(-delta * 16.0))
