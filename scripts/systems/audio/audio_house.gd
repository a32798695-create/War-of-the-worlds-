class_name AudioHouse
extends Node3D
## What a house says by itself while somebody is in it: the refrigerator, the clock, a stair that gives, and
## panes that rattle when something heavy sets its foot down outside. And what burns near by, heard from
## anywhere.

## From so far away, metres, a machine's foot, its horn and thunder still move the panes.
const FOOT_REACH := 380.0
const HORN_REACH := 700.0
const BOLT_REACH := 1500.0
## The panes answer no more often than this, seconds.
const PANES_REST := 0.7
## A stair gives after so many metres of walking on it, at least and at most.
const CREAKS := Vector2(1.1, 2.9)
## Fires heard at once, and from how far.
const FIRES := 2
const FIRE_REACH := 260.0
## A fire so close to a voice of fire that belongs to somebody else has its voice already, metres across the
## ground: the house one is in burns with one of its own, and its flames on the roof are the same fire.
const VOICED := 14.0
## A fire that is heard already gives way only to one that is so much louder.
const KEEPS := 1.3
const SILENT := -55.0

var _house := -1
var _things: Array[Node3D] = []
var _hum: AudioStreamPlayer3D
var _last := Vector3.INF
var _walked := 0.0
var _creaks := 1.6
## Shakes on their way through the air: when they arrive, and how strong they are.
var _coming: Array[Vector2] = []
var _rested := 0.0
var _clock := 0.0
var _scan := 0.0
var _burning: Array[AudioStreamPlayer3D] = []
var _loud: Array[float] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.machine_footfall.connect(func(_machine: Node3D, position_: Vector3, strength: float) -> void: _shake(position_, strength, FOOT_REACH))
	Events.machine_horn.connect(func(_machine: Node3D, position_: Vector3) -> void: _shake(position_, 0.9, HORN_REACH))
	Events.lightning_struck.connect(func(position_: Vector3, intensity: float) -> void: _shake(position_, intensity, BOLT_REACH))
	Events.ground_impact.connect(func(position_: Vector3, _radius: float, strength: float) -> void: _shake(position_, strength, FOOT_REACH))


func update(delta: float, scene: AudioScene) -> void:
	_clock += delta
	if scene.house != _house:
		_move_in(scene.house)
	if _hum:
		_hum.volume_db = lerpf(_hum.volume_db, Sfx.get_entry(&"fridge_hum").volume_db if Game.weather.get_power() > 0.5 else SILENT, 1.0 - exp(-delta * 4.0))
	_rattle(scene)
	if _house >= 0:
		_climb(scene.eye)
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.5
		_find_fires(scene)
	for i in _burning.size():
		_burning[i].volume_db = move_toward(_burning[i].volume_db, _loud[i], delta * 24.0)


## Hang up the clock and plug in the refrigerator of the house one is in now.
func _move_in(house: int) -> void:
	for thing in _things:
		thing.queue_free()
	_things.clear()
	_hum = null
	_coming.clear()
	_house = house
	_last = Vector3.INF
	if house < 0:
		return
	var ticks := false
	for room: Dictionary in Game.interiors.get_rooms(house):
		var middle: Vector3 = room["place"]
		var aside: float = (room["size"] as Vector2)[(room["size"] as Vector2).min_axis_index()] * 0.3
		if room["kind"] == &"kitchen" and _hum == null:
			_hum = _put(&"fridge_hum", middle + Vector3(aside, 0.7, 0.0))
		elif not ticks and room["kind"] in [&"living", &"hall"]:
			ticks = _put(&"clock_tick", middle + Vector3(0.0, 1.8, aside)) != null


func _put(id: StringName, at: Vector3) -> AudioStreamPlayer3D:
	var spot := Node3D.new()
	add_child(spot)
	spot.global_position = at
	_things.append(spot)
	return Sfx.attach(id, spot)


## Every few steps on the stairs one of them gives, less under somebody who creeps.
func _climb(at: Vector3) -> void:
	var gone := at.distance_to(_last) if _last != Vector3.INF else 0.0
	_last = at
	if gone > 1.0 or Game.interiors.get_room(at) != &"stairs":
		return
	_walked += gone
	if _walked < _creaks:
		return
	_walked = 0.0
	_creaks = _rng.randf_range(CREAKS.x, CREAKS.y)
	var person := Game.player as PlayerBody
	var creeps := person != null and person.crouched
	Sfx.play_3d(&"stair_creak", at, -11.0 if creeps else _rng.randf_range(-4.0, 0.0), _rng.randf_range(0.92, 1.08))


func _shake(from: Vector3, strength: float, reach: float) -> void:
	if _house < 0:
		return
	var away := from.distance_to(_last if _last != Vector3.INF else Game.get_focus_position())
	var felt := clampf(strength, 0.0, 1.3) * (1.0 - away / reach)
	if felt > 0.12:
		_coming.append(Vector2(_clock + away / Sfx.SPEED_OF_SOUND, felt))


func _rattle(scene: AudioScene) -> void:
	for i in range(_coming.size() - 1, -1, -1):
		if _coming[i].x > _clock:
			continue
		var felt := _coming[i].y
		_coming.remove_at(i)
		if _clock < _rested or _house < 0:
			continue
		_rested = _clock + PANES_REST
		var pane := _nearest_pane(scene.ears)
		if pane != Vector3.INF:
			Sfx.play_3d(&"window_rattle", pane, linear_to_db(clampf(felt, 0.1, 1.2)), _rng.randf_range(0.94, 1.06))


func _nearest_pane(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for spot: Dictionary in Game.interiors.get_spots(_house):
		if spot["kind"] == &"window":
			var stands: Transform3D = spot["place"]
			var pane := stands * Vector3(0.0, 1.4, -0.5)
			if best == Vector3.INF or pane.distance_squared_to(from) < best.distance_squared_to(from):
				best = pane
	return best


## The loudest fires near by roar and crackle; one that is no longer among them falls silent before it gives
## its place to another.
func _find_fires(scene: AudioScene) -> void:
	var fires := _choose_fires(scene)
	var own := Sfx.get_entry(&"house_burning").volume_db
	for i in range(_burning.size() - 1, -1, -1):
		_loud[i] = SILENT
		for k in fires.size():
			if _is_at(_burning[i], fires[k]):
				_loud[i] = own + linear_to_db(clampf(fires[k].w, 0.05, 1.2))
				fires.remove_at(k)
				break
		if _loud[i] <= SILENT and _burning[i].volume_db < SILENT + 2.0:
			_burning[i].queue_free()
			_burning.remove_at(i)
			_loud.remove_at(i)
	for fire in fires:
		if _burning.size() >= FIRES:
			break
		var voice := Sfx.attach(&"house_burning", self)
		if voice == null:
			break
		voice.global_position = Vector3(fire.x, fire.y, fire.z)
		voice.volume_db = SILENT + 15.0
		_burning.append(voice)
		_loud.append(own + linear_to_db(clampf(fire.w, 0.05, 1.2)))


## Those that are loudest where the ears are and have no voice of somebody else.
func _choose_fires(scene: AudioScene) -> Array[Vector4]:
	var fires: Array[Vector4] = []
	if not scene.in_session or not Game.world.has_method(&"get_fires"):
		return fires
	var worth: Dictionary[Vector4, float] = {}
	var theirs := Sfx.get_attached(&"house_burning", self)
	for fire: Vector4 in Game.world.call(&"get_fires", scene.ears, FIRE_REACH):
		var voiced := false
		for place in theirs:
			voiced = voiced or Vector2(fire.x - place.x, fire.z - place.z).length() < VOICED
		if voiced or fire.w < 0.05:
			continue
		worth[fire] = fire.w / maxf(Vector3(fire.x, fire.y, fire.z).distance_to(scene.ears), 4.0)
		for voice in _burning:
			if _is_at(voice, fire):
				worth[fire] *= KEEPS
		fires.append(fire)
	fires.sort_custom(func(one: Vector4, other: Vector4) -> bool: return worth[one] > worth[other])
	fires.resize(mini(fires.size(), FIRES))
	return fires


func _is_at(voice: AudioStreamPlayer3D, fire: Vector4) -> bool:
	return Vector3(fire.x, fire.y, fire.z).distance_to(voice.global_position) < 8.0


func silence() -> void:
	_move_in(-1)
	for voice in _burning:
		voice.queue_free()
	_burning.clear()
	_loud.clear()
