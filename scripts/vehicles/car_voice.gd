class_name CarVoice
extends Node3D
## What one hears of a car: the engine idling and pulling, tyres on what they roll on, skids, wind,
## blows, springs at the end of their way, water, and paint along a wall.

## The loops of the engine were made at this many revolutions a minute.
const MADE_AT := 2000.0
const SILENT := -60.0
## Loops of the tyres, by what they roll on: 0 tarmac, 1 gravel and soil, 2 grass.
const ROLLS: Array[StringName] = [&"tyre_roll_asphalt", &"tyre_roll_gravel", &"tyre_roll_grass"]

## Knocks of the springs, splashes and scrapes come no more often than this, seconds.
const KNOCKS := 0.2
const SPLASHES := 0.5
const SCRAPES := 0.6

var _car: CarBody
var _hum: AudioStreamPlayer3D
var _pull: AudioStreamPlayer3D
var _roll: Array[AudioStreamPlayer3D] = []
var _skid: AudioStreamPlayer3D
var _slip: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _sounds := false
var _gear := 0
var _quiet_until := 0.0
var _knocks_from := 0.0
var _splashes_from := 0.0
var _scrapes_from := 0.0
## Whether each wheel was at the end of its spring.
var _ends := PackedByteArray([0, 0, 0, 0])
var _clock := 0.0


func setup(car: CarBody) -> void:
	_car = car
	car.struck.connect(_on_struck)


func start() -> void:
	_wake()
	Sfx.play_3d(&"engine_start", global_position + global_basis.y * 0.6)


func stop() -> void:
	Sfx.play_3d(&"engine_stop", global_position + global_basis.y * 0.6)


## The loops exist only while somebody drives.
func _wake() -> void:
	if _sounds:
		return
	_sounds = true
	_hum = _loop(_car.kind.engine_sound)
	_pull = _loop(_car.kind.load_sound)
	for id in ROLLS:
		_roll.append(_loop(id))
	_skid = _loop(&"tyre_skid")
	_slip = _loop(&"tyre_skid_loose")
	_wind = _loop(&"car_wind")


func sleep() -> void:
	for player: AudioStreamPlayer3D in [_hum, _pull, _skid, _slip, _wind] + _roll:
		if player:
			player.queue_free()
	_hum = null
	_pull = null
	_skid = null
	_slip = null
	_wind = null
	_roll.clear()
	_sounds = false


func _loop(id: StringName) -> AudioStreamPlayer3D:
	var player := Sfx.attach(id, self, true)
	if player:
		player.volume_db = SILENT
	return player


func _process(delta: float) -> void:
	_clock += delta
	if not _sounds:
		return
	var engine := _car.engine
	_notice_gear(engine.gear)
	var turning := engine.running
	var pitch := clampf(engine.revs / MADE_AT, 0.35, 3.2)
	var effort := clampf(engine.effort, 0.0, 1.0)
	_tune(_hum, lerpf(-9.0, -5.0, clampf(engine.revs / _car.kind.top_revs, 0.0, 1.0)) - effort * 5.0 if turning else SILENT, pitch, delta)
	_tune(_pull, lerpf(-22.0, -3.0, sqrt(effort)) if turning else SILENT, pitch, delta)
	var fast := absf(_car.speed)
	var on := _ground()
	for i in _roll.size():
		var loud := lerpf(-34.0, -8.0, sqrt(clampf(fast / 32.0, 0.0, 1.0))) if i == on and fast > 0.8 and _car.footing > 0 else SILENT
		_tune(_roll[i], loud, clampf(0.72 + fast / 45.0, 0.7, 1.5), delta)
	var slides := clampf((_car.slide - 1.2) / 5.0, 0.0, 1.0) if _car.footing > 0 else 0.0
	_tune(_skid, lerpf(-26.0, -4.0, sqrt(slides)) if slides > 0.02 and on == 0 else SILENT, 0.88 + slides * 0.25, delta)
	_tune(_slip, lerpf(-24.0, -4.0, sqrt(slides)) if slides > 0.02 and on != 0 else SILENT, 0.9 + slides * 0.2, delta)
	_tune(_wind, lerpf(-40.0, -9.0, clampf(fast / 42.0, 0.0, 1.0)) if fast > 9.0 else SILENT, 0.8 + fast / 70.0, delta)

	_knock()
	_splash(fast)
	_scrape(fast)


## A spring has come to the end of its way: over a kerb, or down from a crest.
func _knock() -> void:
	for i in _ends.size():
		var w := _car.wheels[i]
		var ends := w.touching and w.lift > w.bump
		if ends and _ends[i] == 0 and _clock > _knocks_from:
			_knocks_from = _clock + KNOCKS
			Sfx.play_3d(&"suspension_knock", w.at, clampf(absf(w.kick) * 6.0 - 9.0, -9.0, 1.0))
		_ends[i] = int(ends)


## Puddles, fords and the shore.
func _splash(fast: float) -> void:
	if fast < 2.5 or _clock < _splashes_from:
		return
	_splashes_from = _clock + 0.1
	var w := _car.wheels[0 if _car.speed > 0.0 else 2]
	if w.touching and Game.world.get_water_depth(w.at.x, w.at.z) > 0.04:
		_splashes_from = _clock + SPLASHES
		Sfx.play_3d(&"car_splash", w.at, lerpf(-12.0, 1.0, clampf(fast / 14.0, 0.0, 1.0)))


## The body goes along a wall, a hedge or another car.
func _scrape(fast: float) -> void:
	if fast < 1.5 or _clock < _scrapes_from or _car.get_contact_count() == 0:
		return
	_scrapes_from = _clock + SCRAPES
	Sfx.play_3d(&"car_scrape", global_position + global_basis.y * 0.5, lerpf(-14.0, 0.0, clampf(fast / 12.0, 0.0, 1.0)))


func _tune(player: AudioStreamPlayer3D, loud: float, pitch: float, delta: float) -> void:
	if player == null:
		return
	player.volume_db = lerpf(player.volume_db, loud, 1.0 - exp(-delta * 9.0))
	player.pitch_scale = lerpf(player.pitch_scale, pitch, 1.0 - exp(-delta * 16.0))


func _ground() -> int:
	match _car.wheels[2].surface:
		WorldProvider.Surface.ASPHALT, WorldProvider.Surface.CONCRETE, WorldProvider.Surface.TILE, WorldProvider.Surface.METAL, WorldProvider.Surface.WOOD, WorldProvider.Surface.ROCK:
			return 0
		WorldProvider.Surface.GRASS, WorldProvider.Surface.FIELD, WorldProvider.Surface.FOREST:
			return 2
	return 1


func _notice_gear(to: int) -> void:
	if to != _gear and to != 0 and _gear != 0:
		Sfx.play_3d(&"gear_shift", global_position, -14.0)
	_gear = to


func _on_struck(at: Vector3, change: Vector3) -> void:
	var hard := change.length()
	if _clock < _quiet_until or hard < 0.8:
		return
	_quiet_until = _clock + 0.18
	if hard > 5.0:
		Sfx.play_3d(&"car_crash_heavy", at, clampf(hard - 9.0, -4.0, 3.0))
	else:
		Sfx.play_3d(&"car_crash_light", at, clampf(hard * 3.0 - 14.0, -12.0, 0.0))
