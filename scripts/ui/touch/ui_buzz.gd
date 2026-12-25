class_name UiBuzz
extends Node
## Short pulses in the hand for whoever steers something heavy: blows against the car, the machine's own
## steps, its stamp and its horn, the ray while it gathers and burns. A person on foot has PlayerBuzz.
##
## Never a hum: every pulse is followed by a pause longer than itself, and of all that happens in the
## meantime only the strongest is felt.

## Seconds between the starts of two pulses at least.
const PAUSE := 0.18
## Weaker pulses are not felt and only cost battery.
const FAINT := 0.05
## Weakest and strongest pulse.
const SECONDS := Vector2(0.02, 0.12)
const FORCE := Vector2(0.18, 1.0)
## Seconds between two beats of the ray: when it begins to gather, and when it burns.
const BEATS := Vector2(0.7, 0.30)
const STEP := 0.22
const HORN := 0.45

## Runs the motor for a time in seconds at 0..1. Tests put themselves in between.
var motor: Callable = _run_motor

## Whose steps and weapon are felt. Its machine comes later than the player.
var player: MachinePlayer

var _waiting := 0.0
var _pause := 0.0
var _beat := 0.0
## 0 while the ray rests, up to 1 while it gathers, 1 as long as it burns.
var _ray := 0.0
var _gathers := 0.0


func _ready() -> void:
	Events.vehicle_crashed.connect(_on_crash)
	Events.machine_footfall.connect(func(machine: Node3D, _at: Vector3, strength: float) -> void: _own(machine, STEP * clampf(strength, 0.5, 1.5)))
	Events.machine_horn.connect(func(machine: Node3D, _at: Vector3) -> void: _own(machine, HORN))
	Events.machine_weapon_charging.connect(_on_charging)
	Events.machine_weapon_fired.connect(func(machine: Node3D, _from: Vector3, _to: Vector3) -> void:
		if _is_own(machine):
			_gathers = 0.0
			_ray = 1.0
			feel(0.8))
	Events.machine_weapon_stopped.connect(func(machine: Node3D) -> void:
		if _is_own(machine):
			_gathers = 0.0
			_ray = 0.0)
	Events.camera_shake.connect(_on_shake)


## Something was felt, 0..1.
func feel(strength: float) -> void:
	_waiting = maxf(_waiting, minf(strength, 1.0))


func _is_own(machine: Node3D) -> bool:
	return is_instance_valid(player) and machine != null and player.get_machine() == machine


func _own(machine: Node3D, strength: float) -> void:
	if _is_own(machine):
		feel(strength)


func _on_crash(vehicle: Node3D, _at: Vector3, strength: float) -> void:
	if vehicle == Game.vehicles.get_driven():
		feel(lerpf(0.3, 1.0, clampf(strength, 0.0, 1.0)))


func _on_charging(machine: Node3D, seconds: float) -> void:
	if _is_own(machine):
		_ray = 0.01
		_gathers = 1.0 / maxf(seconds, 0.1)


## What makes the ground under the machine tremble: its stamp, a house that falls beside it.
func _on_shake(at: Vector3, strength: float, radius: float, _duration: float) -> void:
	if strength <= 0.5 or not is_instance_valid(player):
		return
	var near := 1.0 - clampf(at.distance_to(player.global_position) / maxf(radius, 1.0), 0.0, 1.0)
	feel(strength * near * near * 0.8)


func _process(delta: float) -> void:
	_pause -= delta
	_beat -= delta
	_ray = minf(_ray + _gathers * delta, 1.0)
	if _ray > 0.0 and _beat <= 0.0:
		_beat = lerpf(BEATS.x, BEATS.y, _ray)
		feel(lerpf(0.10, 0.5, _ray))
	if _pause > 0.0 or _waiting < FAINT:
		return
	var seconds := lerpf(SECONDS.x, SECONDS.y, _waiting)
	if Settings.get_value(&"controls", &"vibration"):
		motor.call(seconds, lerpf(FORCE.x, FORCE.y, _waiting))
	_waiting = 0.0
	_pause = maxf(PAUSE, seconds * 2.2)


func _run_motor(seconds: float, force: float) -> void:
	if UiDevice.is_touch():
		Input.vibrate_handheld(roundi(seconds * 1000.0), force)
	elif UiDevice.is_pad():
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, force * 0.5, force, seconds)
