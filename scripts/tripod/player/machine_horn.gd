class_name MachineHorn
extends RefCounted
## The four signals of the horn. Each means something to those who hear it.
##
##   call     others answer, one after the other, from wherever they stand
##   gather   others leave what they are doing and come
##   warning  three short notes: people leave their houses and the place in good time
##   long     one note that makes glass and ground tremble; whoever hears it close by runs

signal sounded(id: StringName)
## Another machine has answered.
signal answered(other: Harrow)

const SIGNALS: Array[Dictionary] = [
	{"id": &"call", "title": "Call", "sound": &"horn_call", "seconds": 4.5, "cools": 11.0},
	{"id": &"gather", "title": "Gather", "sound": &"horn_gather", "seconds": 5.0, "cools": 24.0},
	{"id": &"warning", "title": "Warning", "sound": &"horn_warning", "seconds": 3.6, "cools": 14.0},
	{"id": &"long", "title": "Long note", "sound": &"horn_long", "seconds": 6.5, "cools": 30.0},
]
## Everybody within so many metres hears a warning and leaves.
const WARNS := 620.0
## The long note frightens, and shakes the ground, this far.
const SHAKES := 520.0
## Seconds until the next machine answers a call.
const ANSWER_AFTER := Vector2(2.6, 6.5)

## Position in SIGNALS of the one that is chosen.
var chosen := 0
## Seconds left of each signal's rest, and since the last one began.
var waits := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var since := INF
var last: StringName = &""
## How many people have been warned in time.
var warned := 0

var _machine: Harrow
var _rng := RandomNumberGenerator.new()
## Who still has to answer: [seconds, machine].
var _answers: Array[Array] = []
var _glass := 0


func _init(machine: Harrow) -> void:
	_machine = machine
	_rng.seed = 77


func get_signal() -> Dictionary:
	return SIGNALS[chosen]


func choose_next() -> void:
	chosen = (chosen + 1) % SIGNALS.size()


func choose(id: StringName) -> void:
	for i in SIGNALS.size():
		if SIGNALS[i].id == id:
			chosen = i


func is_ready() -> bool:
	return waits[chosen] <= 0.0 and not is_sounding()


func is_sounding() -> bool:
	return since < _lasts(last)


## 0 .. 1 of the rest of the chosen signal.
func get_share() -> float:
	return 1.0 - clampf(waits[chosen] / float(get_signal().cools), 0.0, 1.0)


## Sound the chosen signal. False while it has to rest.
func sound() -> bool:
	if not is_ready():
		return false
	var one := get_signal()
	var at := _machine.get_crown()
	since = 0.0
	last = one.id
	waits[chosen] = float(one.cools)
	if Sfx.has_sound(one.sound):
		Sfx.play_3d(one.sound, at)
	else:
		Sfx.play_3d(&"machine_horn", at, 0.0, [1.0, 0.89, 1.33, 0.75][chosen])
	match last:
		&"call", &"gather":
			_ask_others(last == &"gather")
		&"warning":
			warned += Game.population.rally(_machine.global_position, WARNS)
		&"long":
			Game.population.raise_alarm(_machine.global_position, SHAKES, 1.0)
			_glass = 7
	if last != &"warning":
		Events.machine_horn.emit(_machine, at)
	sounded.emit(last)
	return true


## A machine that hears a call sounds its own horn after a while; one that is gathered comes.
func _ask_others(come: bool) -> void:
	_answers.clear()
	var due := 0.0
	var others := Game.machines.get_machines().filter(func(other: Node3D) -> bool: return other != _machine)
	others.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(_machine.global_position) < b.global_position.distance_squared_to(_machine.global_position))
	for other: Node3D in others:
		due += _rng.randf_range(ANSWER_AFTER.x, ANSWER_AFTER.y)
		_answers.append([due, other])
		if come and (other as Harrow).thinking:
			(other as Harrow).brain.answer(_machine.global_position)


func advance(dt: float) -> void:
	since += dt
	for i in waits.size():
		waits[i] = maxf(waits[i] - dt, 0.0)
	for i in range(_answers.size() - 1, -1, -1):
		_answers[i][0] = float(_answers[i][0]) - dt
		if float(_answers[i][0]) <= 0.0:
			var other: Variant = _answers[i][1]
			_answers.remove_at(i)
			if is_instance_valid(other):
				_answer(other as Harrow)
	if last == &"long" and since < _lasts(last):
		_tremble(dt)


func _answer(other: Harrow) -> void:
	var fellow := other.driver as MachineFellow
	if fellow:
		fellow.sound()
	else:
		Sfx.play_3d(&"horn_answer" if Sfx.has_sound(&"horn_answer") else &"machine_horn", other.get_crown())
		Events.machine_horn.emit(other, other.get_crown())
	answered.emit(other)


## The long note goes through the ground and the windows.
func _tremble(dt: float) -> void:
	var share := since / _lasts(last)
	if fmod(since, 0.35) < dt:
		Events.camera_shake.emit(_machine.global_position, 0.55 * sin(share * PI), 260.0, 0.6)
	if _glass > 0 and since > 0.5 and _rng.randf() < dt * 1.6:
		_glass -= 1
		var at := _machine.global_position + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)) * 90.0
		var near := Game.world.get_blockers(at, 25.0)
		if near.size() >= 6:
			Sfx.play_3d(&"glass_break", Vector3(near[0], near[5] - 3.0, near[1]))


static func _lasts(id: StringName) -> float:
	for one in SIGNALS:
		if one.id == id:
			return float(one.seconds)
	return 0.0
