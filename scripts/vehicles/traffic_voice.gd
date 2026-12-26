class_name TrafficVoice
extends RefCounted
## Engine and tyres of a car that somebody else drives, as long as it is near enough to be heard.

const FAR := 90.0

var _car: TrafficCar
var _motor: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D


func _init(of: TrafficCar) -> void:
	_car = of


## far: metres to whoever listens; revs: 0..1.
func hear(far: float, revs: float) -> void:
	if far > FAR:
		for one: AudioStreamPlayer3D in [_motor, _roll]:
			if one and one.playing:
				one.stop()
		return
	if _motor == null:
		_motor = Sfx.attach(_car.kind.engine_sound, _car, false)
		_roll = Sfx.attach(&"tyre_roll_asphalt", _car, false)
	if _motor and _car.state != TrafficCar.State.LEFT:
		if not _motor.playing:
			_motor.play()
		_motor.pitch_scale = clampf(revs * _car.kind.top_revs / 2000.0, 0.4, 2.2)
	if _roll:
		var pace := absf(_car.speed)
		if pace > 1.0 and not _roll.playing:
			_roll.play()
		elif pace <= 1.0 and _roll.playing:
			_roll.stop()
		_roll.pitch_scale = clampf(0.6 + pace / 28.0, 0.6, 1.6)


## The engine of a car that was left goes on for a while and dies.
func stop_engine() -> void:
	if _motor:
		_motor.stop()
