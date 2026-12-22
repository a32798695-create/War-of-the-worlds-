class_name WeatherThunder
extends Node
## The sound and shudder that follow a bolt. Sound travels, so both arrive late;
## near bolts crack and slam, far ones only roll.

## Up to this distance the air itself snaps.
const NEAR := 420.0
const MIDDLE := 1700.0
const FAR := 6000.0

var _pending: Array[Dictionary] = []
var _clock := 0.0


## Queue what a bolt at a position sounds and feels like from here.
func roll(position: Vector3, power: float, distance: float) -> void:
	var loud := linear_to_db(clampf(power, 0.4, 1.8)) * 0.8
	var from := position + Vector3.UP * 120.0
	if distance < NEAR:
		Sfx.play_3d(&"lightning_crack", from, loud)
		Sfx.play_3d(&"thunder_close", from, loud)
	elif distance < MIDDLE:
		var t := inverse_lerp(NEAR, MIDDLE, distance)
		Sfx.play_3d(&"thunder_close", from, loud - 4.0 - 14.0 * t)
		Sfx.play_3d(&"thunder_mid", from, loud - 5.0 * (1.0 - t))
	elif distance < FAR:
		var t := inverse_lerp(MIDDLE, FAR, distance)
		Sfx.play_3d(&"thunder_mid", from, loud - 3.0 - 12.0 * t)
		Sfx.play_3d(&"thunder_far", from, loud - 3.0 * (1.0 - t))
	else:
		Sfx.play_3d(&"thunder_far", from, loud - 3.0)
	if distance < 2400.0:
		_pending.append({"at": _clock + distance / Sfx.SPEED_OF_SOUND, "position": position, "power": power})


func _process(delta: float) -> void:
	_clock += delta
	for i in range(_pending.size() - 1, -1, -1):
		var item := _pending[i]
		if item.at <= _clock:
			_pending.remove_at(i)
			Events.camera_shake.emit(item.position, 0.55 * float(item.power), 2400.0, 0.9)
