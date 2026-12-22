class_name AudioScore
extends Node
## Plays the score: one looping stem per mood, faded against each other as the
## story and the danger change. Music leaves long silences on purpose; the
## valley and the aftermath only sing now and then.

const PATH := "res://audio/music/%s.ogg"
const STEMS: Array[StringName] = [&"title", &"valley", &"unease", &"storm", &"wait", &"emergence", &"pursuit", &"aftermath"]
## Seconds to fade in and out.
const FADES: Dictionary[StringName, Vector2] = {
	&"title": Vector2(5, 3), &"valley": Vector2(6, 7), &"unease": Vector2(8, 8), &"storm": Vector2(7, 6),
	&"wait": Vector2(9, 5), &"emergence": Vector2(3, 8), &"pursuit": Vector2(1.6, 6), &"aftermath": Vector2(9, 9),
}
## Threat that starts and ends the chase music, and how long it holds on.
const CHASE_ON := 0.42
const CHASE_OFF := 0.20
const CHASE_HOLD := 9.0

var chasing := false

var _voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _levels: Dictionary[StringName, float] = {}
var _stinger: AudioStreamPlayer
var _calm := 0.0
## Song and silence for the moods that rest.
var _rest_clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id: StringName in STEMS:
		_levels[id] = 0.0
	_stinger = AudioStreamPlayer.new()
	_stinger.bus = &"Music"
	add_child(_stinger)
	Events.game_phase_changed.connect(_on_phase_changed)


## How loud each stem should be, 0..1, for a moment. rest is true in the silent
## stretches of the quiet moods.
static func levels_for(phase: int, s: AudioScene, chase: bool, rest: bool) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	var p := s.event_progress
	match phase:
		Game.Phase.MENU:
			out[&"title"] = 1.0
		Game.Phase.PROLOGUE:
			out[&"valley"] = 0.0 if rest else 0.8
		Game.Phase.STORM:
			match s.event_phase:
				EmergenceEvent.Phase.DARK_CLOUDS:
					out[&"unease"] = smoothstep(0.0, 0.25, p) * (1.0 - 0.6 * smoothstep(0.6, 1.0, p))
					out[&"storm"] = smoothstep(0.55, 1.0, p) * 0.75
				EmergenceEvent.Phase.YELLOW_CLOUDS:
					out[&"unease"] = 0.4
					out[&"storm"] = 0.9
				EmergenceEvent.Phase.LIGHTNING:
					out[&"storm"] = lerpf(0.75, 1.0, p)
		Game.Phase.WAIT:
			out[&"wait"] = 1.0 - 0.75 * smoothstep(0.82, 0.99, p)
		Game.Phase.EMERGENCE:
			out[&"emergence"] = 1.0
		Game.Phase.INVASION:
			if chase:
				out[&"pursuit"] = 1.0
			else:
				out[&"aftermath"] = 0.0 if rest else 0.85
				out[&"unease"] = 0.5 * smoothstep(0.08, 0.3, s.threat)
		Game.Phase.ENDED:
			out[&"aftermath"] = 0.6
	return out


func update(delta: float, scene: AudioScene) -> void:
	_rest_clock += delta
	if scene.threat > CHASE_ON:
		chasing = true
		_calm = 0.0
	elif chasing and scene.threat < CHASE_OFF:
		_calm += delta
		chasing = _calm < CHASE_HOLD
	var wanted := levels_for(Game.phase, scene, chasing, fmod(_rest_clock, 170.0) > 100.0)
	for id: StringName in STEMS:
		var goal := float(wanted.get(id, 0.0))
		var level := _levels[id]
		var fade := FADES[id]
		level = move_toward(level, goal, delta / (fade.x if goal > level else fade.y))
		_levels[id] = level
		_apply(id, level)


func get_level(id: StringName) -> float:
	return _levels.get(id, 0.0)


func _apply(id: StringName, level: float) -> void:
	var voice: AudioStreamPlayer = _voices.get(id)
	if level <= 0.001:
		if voice:
			voice.queue_free()
			_voices.erase(id)
		return
	if voice == null:
		var path := PATH % id
		if not ResourceLoader.exists(path):
			return
		voice = AudioStreamPlayer.new()
		voice.stream = load(path)
		voice.bus = &"Music"
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
		voice.play()
		_voices[id] = voice
	# Equal-power curve, so two stems crossing do not dip.
	voice.volume_db = linear_to_db(maxf(sin(level * PI * 0.5), 0.0001))


func _on_phase_changed(phase: int, previous: int) -> void:
	_rest_clock = 0.0
	if phase == Game.Phase.MENU or phase == Game.Phase.LOADING:
		chasing = false
		_calm = 0.0
	if phase == Game.Phase.ENDED and previous != Game.Phase.MENU:
		var path := PATH % Game.outcome
		if ResourceLoader.exists(path):
			_stinger.stream = load(path)
			_stinger.play()
