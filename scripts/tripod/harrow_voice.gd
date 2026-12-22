class_name HarrowVoice
extends RefCounted
## The sounds of one walking machine: feet, joints, straining plates, the furnace.
##
## Far away only the feet carry. Joints and furnace start when the machine comes
## close and stop when it leaves, so distant machines cost no voices.

const FAR_STEP := 520.0
const NEAR := 330.0

var _machine: Harrow
var _rng := RandomNumberGenerator.new()
var _hum: AudioStreamPlayer3D
var _groan_due := 6.0
var _check_due := 0.0


func _init(machine: Harrow) -> void:
	_machine = machine
	_rng.seed = machine.seed_value * 13 + 5
	_groan_due = _rng.randf_range(3.0, 12.0)
	machine.walk.foot_lifted.connect(_on_foot_lifted)


func step(at: Vector3, strength: float) -> void:
	var far := Game.get_focus_position().distance_to(at) > FAR_STEP
	Sfx.play_3d(&"machine_step_far" if far else &"machine_step", at, linear_to_db(clampf(strength, 0.4, 1.2)))


func _on_foot_lifted(leg: int) -> void:
	if _machine.tier == Harrow.Tier.NEAR:
		Sfx.play_3d(&"machine_servo", _machine.rig.hip[leg], 0.0, clampf(0.86 + _machine.walk.velocity.length() * 0.022, 0.8, 1.2))


func advance(dt: float) -> void:
	_check_due -= dt
	if _check_due > 0.0:
		return
	_check_due = 0.5
	var near := Game.get_focus_position().distance_to(_machine.shown.yoke.origin) < NEAR
	if near and _hum == null:
		_hum = Sfx.attach(&"machine_idle", _machine)
		if _hum:
			_hum.position = Vector3.UP * 24.0
	elif not near and _hum:
		quiet()
	if _hum:
		_hum.pitch_scale = lerpf(_hum.pitch_scale, 0.94 + 0.16 * _machine.breath.agitation, 0.2)
	_groan_due -= 0.5
	if near and _groan_due <= 0.0:
		_groan_due = _rng.randf_range(9.0, 22.0)
		Sfx.play_3d(&"machine_groan", _machine.shown.yoke.origin, -3.0)


## Let the furnace go silent.
func quiet() -> void:
	if _hum:
		_hum.queue_free()
		_hum = null
