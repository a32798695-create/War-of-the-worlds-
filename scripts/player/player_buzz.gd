class_name PlayerBuzz
extends Node
## Short pulses in the hand for what shakes the ground: footfalls, strikes, the
## beam. The phone's motor under fingers, the gamepad's motors otherwise.
##
## Never a hum: every pulse is followed by a pause longer than itself, and of all
## that happens in the meantime only the strongest is felt.

## Seconds between the starts of two pulses at least.
const PAUSE := 0.18
## Weaker pulses are not felt and only cost battery.
const FAINT := 0.05
## Weakest and strongest pulse.
const SECONDS := Vector2(0.02, 0.12)
const FORCE := Vector2(0.18, 1.0)
## Strikes are felt up to this far, metres.
const STRIKE_REACH := 1400.0
## Seconds between two beats while the beam holds the player, faint and strong.
const BEATS := Vector2(0.85, 0.34)

@export var body: PlayerBody

## Runs the motor for a time in seconds at 0..1. Tests put themselves in between.
var motor: Callable = _run_motor

var _waiting := 0.0
var _pause := 0.0
## How much light the beam has poured on the player, 0 as soon as it grows no more.
var _held := 0.0
var _last_ratio := 0.0
var _hold := 0.0
var _beat := 0.0


func _ready() -> void:
	Events.camera_shake.connect(_on_shake)
	Events.lightning_struck.connect(_on_strike)
	Events.player_exposure_changed.connect(_on_exposure)
	body.landed.connect(func(speed: float) -> void: feel(remap(speed, 5.0, 14.0, 0.0, 0.7)))


## Something was felt, 0..1.
func feel(strength: float) -> void:
	_waiting = maxf(_waiting, minf(strength, 1.0))


func _on_shake(at: Vector3, strength: float, radius: float, _duration: float) -> void:
	var near := 1.0 - clampf(at.distance_to(body.global_position) / maxf(radius, 1.0), 0.0, 1.0)
	feel(strength * near * near)


func _on_strike(at: Vector3, intensity: float) -> void:
	var near := 1.0 - clampf(at.distance_to(body.global_position) / STRIKE_REACH, 0.0, 1.0)
	feel(0.8 * intensity * near * near)


func _on_exposure(ratio: float) -> void:
	# Only while it grows: recovering is silence.
	_held = ratio if ratio > _last_ratio else 0.0
	_last_ratio = ratio
	_hold = 0.4


func _process(delta: float) -> void:
	_pause -= delta
	_beat -= delta
	_hold -= delta
	if _held > 0.0 and _hold > 0.0:
		if _beat <= 0.0:
			_beat = lerpf(BEATS.x, BEATS.y, _held)
			feel(lerpf(0.12, 0.75, _held))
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
