class_name AudioDirector
extends Node
## Mixes the whole game by ear: who may be loud now, what walls and fear do to
## hearing, and when everything falls quiet. Lives under the Sfx autoload.

## How far a horn or a close bolt pushes other sound down, in dB.
const DUCK_AMBIENCE := 7.0
const DUCK_MUSIC := 9.0
const DUCK_CROWD := 5.0
const OPEN_HZ := 20500.0

var scene := AudioScene.new()
var beds := AudioBeds.new()
var places := AudioPlaces.new()
var people := AudioPeople.new()
var score := AudioScore.new()

var _duck := 0.0
var _duck_hold := 0.0
var _dull := 0.0
var _exposure := 0.0
var _gather := 0.0
var _heart := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for part: Node in [beds, places, people, score]:
		add_child(part)
	Events.machine_horn.connect(func(_machine: Node3D, position: Vector3) -> void: duck(1.0 - smoothstep(300.0, 2200.0, _away(position)), 3.0))
	Events.lightning_struck.connect(func(position: Vector3, intensity: float) -> void: duck(0.8 * intensity * (1.0 - smoothstep(200.0, 2600.0, _away(position))), 0.9))
	Events.player_exposure_changed.connect(func(ratio: float) -> void: _exposure = ratio)
	Events.game_phase_changed.connect(func(phase: int, _previous: int) -> void:
		if phase == Game.Phase.LOADING or phase == Game.Phase.MENU:
			_exposure = 0.0)


## Push ambience, music and voices down for a moment. amount 0..1.
func duck(amount: float, hold: float) -> void:
	if amount > _duck:
		_duck = clampf(amount, 0.0, 1.0)
	_duck_hold = maxf(_duck_hold, hold * amount)


func _away(position: Vector3) -> float:
	return Game.get_focus_position().distance_to(position)


func _process(delta: float) -> void:
	_gather += delta
	if _gather >= 0.1:
		scene.gather(_gather)
		_gather = 0.0
	# Paused, the world holds its breath but the score goes on.
	var muted := 1.0 if get_tree().paused else 0.0
	beds.update(delta, scene, muted)
	if not get_tree().paused:
		places.update(delta, scene)
		people.update(delta, scene)
	score.update(delta, scene)
	_mix(delta)
	_heartbeat(delta)


func _mix(delta: float) -> void:
	_duck_hold -= delta
	if _duck_hold <= 0.0:
		_duck = move_toward(_duck, 0.0, delta * 0.45)
	# Towards the end of the wait even the wind seems far away.
	var hush := scene.hush * 9.0 if scene.in_session else 0.0
	_amplify(&"Ambience", -DUCK_AMBIENCE * _duck - hush)
	_amplify(&"Music", -DUCK_MUSIC * _duck)
	_amplify(&"Crowd", -DUCK_CROWD * _duck - hush * 0.4)
	var indoors := scene.sheltered if scene.in_session else 0.0
	_cutoff(&"Ambience", OPEN_HZ * pow(0.10, indoors))
	_cutoff(&"Machines", OPEN_HZ * pow(0.17, indoors))
	# The beam takes hearing away until only one's own blood is left.
	_dull = lerpf(_dull, _exposure, 1.0 - exp(-delta * (6.0 if _exposure > _dull else 1.1)))
	_cutoff(&"World", OPEN_HZ * pow(0.022, smoothstep(0.05, 1.0, _dull)))


func _heartbeat(delta: float) -> void:
	var strain := maxf(_dull, smoothstep(0.55, 1.0, scene.threat) * 0.7) if Game.is_in_session() and not get_tree().paused else 0.0
	if strain < 0.12:
		_heart = 0.0
		return
	_heart -= delta
	if _heart <= 0.0:
		_heart = lerpf(1.05, 0.46, strain)
		Sfx.play_ui(&"heartbeat", lerpf(-16.0, 1.0, strain))


func _amplify(bus: StringName, decibels: float) -> void:
	var effect := _effect(bus, "AudioEffectAmplify") as AudioEffectAmplify
	if effect:
		effect.volume_db = decibels


func _cutoff(bus: StringName, hertz: float) -> void:
	var effect := _effect(bus, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
	if effect:
		effect.cutoff_hz = clampf(hertz, 120.0, OPEN_HZ)


var _effects: Dictionary[String, AudioEffect] = {}


func _effect(bus: StringName, type: String) -> AudioEffect:
	var key := bus + type
	if not _effects.has(key):
		_effects[key] = null
		var index := AudioServer.get_bus_index(bus)
		for i in (AudioServer.get_bus_effect_count(index) if index >= 0 else 0):
			if AudioServer.get_bus_effect(index, i).is_class(type):
				_effects[key] = AudioServer.get_bus_effect(index, i)
				break
	return _effects[key]
