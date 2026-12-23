class_name AudioPeople
extends Node3D
## What the people of the valley sound like from here: groups that talk, then
## worry, then scream, and single voices that answer a strike, a horn or the
## light. Asks the population place by place and never follows single persons.

## Groups heard at once.
const GROUPS := 2
## Where to listen: round the player, near and further away.
const RINGS: Array[Vector3i] = [Vector3i(0, 1, 26), Vector3i(48, 6, 26), Vector3i(105, 8, 44)]
## Fear from which a group sounds uneasy, and from which it screams.
const UNEASY := 0.20
const PANIC := 0.58
## A handful of people make no crowd.
const FEWEST := 3
## How long one waits for the next cry of a frightened crowd, calm and in panic.
const CRIES := Vector2(7.0, 0.8)


class Group:
	var place := Vector3.INF
	var count := 0
	## How they should sound now, and what is playing.
	var mood: StringName = &""
	var kind: StringName = &""
	var voice: AudioStreamPlayer3D
	var level := 0.0


var _spots: PackedVector3Array = []
var _found: Array[Vector4] = []
var _next_spot := 0
var _groups: Array[Group] = []
var _answers: Array[Dictionary] = []
var _next_cry := 3.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for i in GROUPS:
		_groups.append(Group.new())
	for ring: Vector3i in RINGS:
		for i in ring.y:
			var way := Vector2.from_angle(TAU * i / ring.y + ring.x) * ring.x
			_spots.append(Vector3(way.x, ring.z, way.y))
	Events.lightning_struck.connect(func(position: Vector3, _intensity: float) -> void: _startle(&"civilian_gasp", position, 900.0, 3))
	Events.machine_horn.connect(func(_machine: Node3D, position: Vector3) -> void: _startle(&"civilian_shout", position, 700.0, 3))
	Events.machine_weapon_fired.connect(func(_machine: Node3D, _origin: Vector3, target: Vector3) -> void: _startle(&"civilian_shout", target, 260.0, 3))


func update(delta: float, scene: AudioScene) -> void:
	_clock += delta
	if not scene.in_session:
		_silence()
		return
	_ask(scene)
	for group in _groups:
		_sound(group, delta)
	_cries(delta, scene)


## One spot per picture; after a full round the two that matter most are heard.
func _ask(scene: AudioScene) -> void:
	var spot := _spots[_next_spot]
	var at := scene.eye + Vector3(spot.x, 0.0, spot.z)
	var count := Game.population.count_in_radius(at, spot.y)
	if count >= FEWEST:
		# Somebody who stands there. Those who hide indoors are quiet.
		var who := Game.population.find_nearest(at, spot.y)
		if who != Vector3.INF:
			_found.append(Vector4(who.x, who.y, who.z, count))
	_next_spot += 1
	if _next_spot < _spots.size():
		return
	_next_spot = 0
	_found.sort_custom(func(a: Vector4, b: Vector4) -> bool: return _weight(a, scene.eye) > _weight(b, scene.eye))
	for i in GROUPS:
		var group := _groups[i]
		if i >= _found.size():
			group.count = 0
			group.mood = &""
			continue
		group.place = Vector3(_found[i].x, _found[i].y + 1.5, _found[i].z)
		group.count = int(_found[i].w)
		group.mood = mood(Game.population.get_panic_at(group.place, 45.0), group.mood)
	_found.clear()


static func _weight(found: Vector4, eye: Vector3) -> float:
	return found.w / (12.0 + eye.distance_to(Vector3(found.x, found.y, found.z)))


## How a group sounds, by its fear. It does not change its mind at every breath.
static func mood(fear: float, before: StringName = &"") -> StringName:
	var ease := 0.05
	if fear >= PANIC - (ease if before == &"crowd_panic" else 0.0):
		return &"crowd_panic"
	return &"crowd_uneasy" if fear >= UNEASY - (ease if before == &"crowd_uneasy" else 0.0) else &"crowd_murmur"


func _sound(group: Group, delta: float) -> void:
	var wanted := group.mood
	var goal := sqrt(clampf(group.count / 34.0, 0.04, 1.0)) if wanted == group.kind and group.count > 0 else 0.0
	group.level = move_toward(group.level, goal, delta * 0.7)
	if group.voice == null or group.level <= 0.01:
		if goal <= 0.0 and group.voice:
			group.voice.queue_free()
			group.voice = null
		if group.voice == null and wanted != &"" and Sfx.get_entry(wanted).fetch():
			group.kind = wanted
			group.voice = Sfx.attach(wanted, self)
			group.voice.global_position = group.place
	if group.voice:
		group.voice.global_position = group.voice.global_position.lerp(group.place, 1.0 - exp(-delta * 1.2))
		var entry := Sfx.get_entry(group.kind)
		group.voice.volume_db = entry.volume_db + linear_to_db(maxf(group.level, 0.001))
		# A few people do not talk louder because one of them stands beside us.
		group.voice.max_db = group.voice.volume_db + entry.near_db


## A few of those near the player cry out, one after the other.
func _startle(id: StringName, cause: Vector3, reach: float, most: int) -> void:
	var eye := Game.get_focus_position()
	if not Game.is_in_session() or eye.distance_to(cause) > reach:
		return
	for i in most:
		_answers.append({"at": _clock + 0.25 + _rng.randf() * 0.9, "id": id})


func _cries(delta: float, scene: AudioScene) -> void:
	for i in range(_answers.size() - 1, -1, -1):
		if _clock >= float(_answers[i].at):
			_voice(_answers[i].id, scene.eye, 34.0)
			_answers.remove_at(i)
	if scene.panic < UNEASY:
		return
	_next_cry -= delta
	if _next_cry <= 0.0:
		_next_cry = lerpf(CRIES.x, CRIES.y, smoothstep(UNEASY, 0.9, scene.panic)) * _rng.randf_range(0.6, 1.5)
		_voice(&"civilian_shout" if scene.panic > 0.4 or _rng.randf() < 0.3 else &"civilian_gasp", scene.eye, 80.0)


## Somebody near a chance spot round the player.
func _voice(id: StringName, eye: Vector3, reach: float) -> void:
	var way := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * reach
	var who := Game.population.find_nearest(eye + Vector3(way.x, 0.0, way.y), reach * 0.6)
	if who != Vector3.INF:
		Sfx.play_3d(id, who + Vector3.UP * 1.5)


func _silence() -> void:
	_answers.clear()
	_found.clear()
	for group in _groups:
		group.count = 0
		group.level = 0.0
		if group.voice:
			group.voice.queue_free()
			group.voice = null
