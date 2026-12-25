class_name HarrowLamps
extends RefCounted
## The two searchlights: where they look, how their gimbals get there, and the
## light they make.
##
## Each lamp hangs from a cart on a rail around the bell. The gimbal is heavy: it
## speeds up, coasts and overshoots a little. A lamp follows a point it was given,
## or sweeps the ground ahead on its own.

const LAMPS := 2
const PODS: Array[StringName] = [&"lamp_a_pod", &"lamp_b_pod"]
## Home side of each cart on the rail, relative to the front of the yoke.
const SIDE: PackedFloat32Array = [-PI * 0.5, PI * 0.5]
const CART_LIMIT := 1.35
const REST_PITCH := -0.45

## Points to look at, or INF to sweep.
var targets: Array[Vector3] = [Vector3.INF, Vector3.INF]
## Direction the sweeping lamps favour, as a world yaw.
var ahead := 0.0
## How far out they sweep, metres.
var sweep_range := 75.0
## 0 dark .. 1 lit. Follows `lit` like a filament.
var power := PackedFloat32Array([0.0, 0.0])
var lit := false
## Height of the ground where there is no world to ask, as in the menu.
var floor_level := 0.0
## Where each beam meets the ground.
var spots: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Fastest turn of the gimbals, rad/s, and how quickly it builds up.
var rate := 0.0
var gain := 0.0

var _config: HarrowConfig
var _yaw := PackedFloat32Array([0.0, 0.0])
var _pitch := PackedFloat32Array([-0.5, -0.5])
var _yaw_rate := PackedFloat32Array([0.0, 0.0])
var _pitch_rate := PackedFloat32Array([0.0, 0.0])
var _rail := PackedFloat32Array([0.0, 0.0])
var _phase := PackedFloat32Array([0.0, 0.0])
## Length of each beam in the last picture.
var _far := PackedFloat32Array([40.0, 40.0])
var _clock := 0.0
var _lights: Array[SpotLight3D] = []


func _init(config: HarrowConfig, seed_value: int) -> void:
	_config = config
	rate = config.lamp_rate
	gain = config.lamp_acceleration
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 5
	for i in LAMPS:
		_phase[i] = rng.randf() * TAU


## Look straight at the ground ahead without any motion to get there.
func reset(yaw: float) -> void:
	ahead = yaw
	for i in LAMPS:
		_yaw[i] = yaw + SIDE[i] * 0.4
		_pitch[i] = REST_PITCH
		_yaw_rate[i] = 0.0
		_pitch_rate[i] = 0.0
		_rail[i] = 0.0


func light_now() -> void:
	lit = true
	power.fill(1.0)


## Move the gimbals and write them into the pose.
func advance(dt: float, pose: HarrowPose) -> void:
	_clock += dt
	var yoke_yaw := pose.yoke.basis.get_euler().y
	for i in LAMPS:
		power[i] = move_toward(power[i], 1.0 if lit else 0.0, dt / (1.7 if lit else 0.8))
		var from := pose.yoke.origin + Vector3(0.0, -6.4, 0.0) + Basis(Vector3.UP, yoke_yaw + SIDE[i] + _rail[i]) * Vector3(0.0, 0.0, -6.15)
		var goal_yaw: float
		var goal_pitch: float
		if targets[i] != Vector3.INF:
			var to := targets[i] - from
			goal_yaw = atan2(-to.x, -to.z)
			goal_pitch = atan2(to.y, Vector2(to.x, to.z).length())
		else:
			# Two slow waves that never quite repeat, one lamp near, one far.
			var t := _clock * (0.23 + 0.05 * i) + _phase[i]
			goal_yaw = ahead + SIDE[i] * 0.42 + sin(t) * 0.62 + sin(t * 2.63) * 0.2
			var out := sweep_range * (1.0 + 0.45 * sin(t * 0.71 + 1.0) + 0.35 * i)
			goal_pitch = -atan2(24.0, out)
		_yaw_rate[i] = _servo(angle_difference(_yaw[i], goal_yaw), _yaw_rate[i], dt)
		_pitch_rate[i] = _servo(clampf(goal_pitch, -1.45, 0.5) - _pitch[i], _pitch_rate[i], dt)
		_yaw[i] += _yaw_rate[i] * dt
		_pitch[i] += _pitch_rate[i] * dt
		# The cart moves once the lamp looks far past its own side of the bell.
		var past := angle_difference(yoke_yaw + SIDE[i] + _rail[i], _yaw[i])
		if absf(past) > 0.7:
			_rail[i] = move_toward(_rail[i], clampf(_rail[i] + past, -CART_LIMIT, CART_LIMIT), _config.cart_rate * dt)
		pose.lamp_rail[i] = _rail[i]
		pose.lamp_aim[i] = Vector3(-sin(_yaw[i]) * cos(_pitch[i]), sin(_pitch[i]), -cos(_yaw[i]) * cos(_pitch[i]))


## New rate of a heavy motor that brakes in time for its goal.
func _servo(error: float, now: float, dt: float) -> float:
	var fastest := minf(rate, sqrt(2.0 * gain * absf(error)) * 0.9)
	return move_toward(now, signf(error) * fastest, gain * dt)


## Show this frame's light. real adds true light sources, for the machines the
## viewer is next to; the others lay a soft patch on the ground.
func show(rig: HarrowRig, fx: MachineFx, host: Node3D, eye: Vector3, real: bool) -> void:
	if real != not _lights.is_empty():
		_set_real(real, host)
	var haze := 0.10 + 0.22 * (Game.weather.get_darkness() if Game.weather else 0.0)
	for i in LAMPS:
		var bright := power[i] * power[i]
		if bright < 0.01:
			if real:
				_lights[i].visible = false
			continue
		var pod := rig.bone_transform(PODS[i])
		var aim := -pod.basis.z
		var at := pod.origin + aim * 1.0
		_far[i] = _reach(at, aim, _far[i])
		var reach := _far[i]
		spots[i] = at + aim * reach
		var length := minf(reach * 1.06, _config.beam_length)
		var light := _config.lamp_color
		fx.show_beam(at, pod.basis, length, length * _config.beam_spread, light * (bright * 1.5), haze)
		# The glass flares when it looks at you.
		var facing := maxf(aim.dot((eye - at).normalized()), 0.0)
		fx.show_lamp(at, facing, light * bright)
		if real:
			_lights[i].visible = true
			_lights[i].global_transform = pod
			_lights[i].light_energy = _config.lamp_energy * bright
		elif reach < _config.beam_length:
			fx.show_glow(spots[i], reach * _config.beam_spread * 1.5, light * (0.34 * bright), 0.6, 1.0)


## Distance along a beam to the ground. The last picture's answer is so close to it
## that one look at the land is enough.
func _reach(at: Vector3, aim: Vector3, last: float) -> float:
	if aim.y > -0.04:
		return _config.lamp_range
	var p := at + aim * last
	var level := Game.world.get_height(p.x, p.z) if Game.world else floor_level
	return clampf((at.y - level) / -aim.y, 5.0, _config.lamp_range)


func _set_real(real: bool, host: Node3D) -> void:
	for light: SpotLight3D in _lights:
		light.queue_free()
	_lights.clear()
	if not real:
		return
	for i in LAMPS:
		var light := SpotLight3D.new()
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		light.light_color = _config.lamp_color
		light.spot_range = _config.lamp_range
		light.spot_angle = rad_to_deg(_config.beam_spread) * 1.25
		light.spot_angle_attenuation = 0.55
		light.spot_attenuation = 0.35
		light.light_specular = 0.4
		light.light_cull_mask = 0xFFFFF & ~(1 << 3)
		light.visible = false
		host.add_child(light)
		light.top_level = true
		_lights.append(light)
