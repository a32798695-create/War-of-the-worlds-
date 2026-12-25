class_name AudioBeds
extends Node
## The constant layers: wind, leaves, rain, birds, insects, traffic. Each layer
## is one looping voice whose loudness follows AudioScene. A layer nobody hears
## stops, and after a while its recording leaves the memory.

const LAYERS: Array[StringName] = [
	&"wind_calm", &"wind_gust", &"wind_gale", &"wind_trees", &"wind_wires", &"leaves_rustle",
	&"rain_light", &"rain_heavy", &"rain_roof", &"birds_day", &"insects_night", &"traffic", &"crowd_panic",
]

## Seconds a silent layer stays ready.
const KEEP := 25.0
## A layer so much weaker than the loudest one cannot be told from it, and rests.
const MASKED := 0.09

var _voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _idle: Dictionary[StringName, float] = {}
var _levels: Dictionary[StringName, float] = {}
var _targets: Dictionary[StringName, float] = {}


func _ready() -> void:
	for id: StringName in LAYERS:
		_levels[id] = 0.0
		_targets[id] = 0.0


## Loudness of every layer for a moment, 0..1.
static func levels_for(s: AudioScene) -> Dictionary[StringName, float]:
	var w := s.wind
	# A roof keeps out half of the wind, the walls of a house most of it.
	var open := 1.0 - maxf(0.55 * s.sheltered, maxf(0.82 * s.walled, 0.6 * s.cabin))
	var calm_day := (1.0 - s.night) * (1.0 - smoothstep(0.02, 0.35, s.gloom))
	var lift := 1.0 + 0.5 * smoothstep(4.0, 60.0, s.height)
	var low := 1.0 - 0.6 * smoothstep(15.0, 70.0, s.height)
	var under := maxf(s.sheltered, s.cabin * 0.8)
	return {
		&"wind_calm": (0.22 + 0.55 * smoothstep(0.02, 0.22, w)) * (1.0 - smoothstep(0.3, 0.75, w)) * open * lift,
		&"wind_gust": smoothstep(0.16, 0.62, w) * (1.0 - 0.45 * smoothstep(0.85, 1.25, w)) * (0.55 + 0.45 * s.gust) * open * minf(lift, 1.25),
		&"wind_gale": smoothstep(0.6, 1.2, w) * (0.62 + 0.38 * s.gust) * open,
		&"wind_trees": s.trees * smoothstep(0.04, 0.75, w) * (0.6 + 0.4 * s.gust) * open,
		&"wind_wires": (0.35 + 0.5 * s.town + 0.5 * s.works) * smoothstep(0.35, 0.95, w) * 0.55 * open,
		&"leaves_rustle": s.trees * smoothstep(0.3, 1.0, w) * s.gust * 0.5 * open,
		&"rain_light": smoothstep(0.01, 0.2, s.rain) * (1.0 - 0.55 * smoothstep(0.35, 0.8, s.rain)) * (1.0 - 0.7 * under) * low,
		&"rain_heavy": smoothstep(0.25, 0.9, s.rain) * (1.0 - 0.7 * under) * low,
		&"rain_roof": smoothstep(0.02, 0.5, s.rain) * under,
		&"birds_day": calm_day * (0.35 + 0.65 * s.trees) * (1.0 - 0.6 * s.works) * (1.0 - smoothstep(0.35, 0.8, w)) * (1.0 - s.rain * 0.7) * open * low,
		&"insects_night": s.night * (1.0 - s.gloom) * (1.0 - 0.6 * s.town) * (1.0 - smoothstep(0.3, 0.7, w)) * (1.0 - s.rain) * open * low,
		&"traffic": calm_day * (0.30 + 0.5 * s.town + 0.25 * s.works) * (1.0 - 0.6 * s.trees) * open,
		&"crowd_panic": smoothstep(0.35, 0.95, s.panic) * 0.32 * open,
	}


func update(delta: float, scene: AudioScene, muted: float) -> void:
	var wanted: Dictionary[StringName, float] = {}
	if scene.in_session:
		wanted = levels_for(scene)
	var loudest := 0.0
	for id in wanted:
		loudest = maxf(loudest, wanted[id])
	for id: StringName in LAYERS:
		var loud: float = wanted.get(id, 0.0)
		_targets[id] = loud * (1.0 - muted) if loud > loudest * MASKED else 0.0
		var level := lerpf(_levels[id], _targets[id], 1.0 - exp(-delta * 1.4))
		_levels[id] = level
		_apply(id, level)
		_idle[id] = 0.0 if level >= 0.004 else float(_idle.get(id, 0.0)) + delta
		if _idle[id] > KEEP and _voices.has(id):
			_voices[id].queue_free()
			_voices.erase(id)


func get_level(id: StringName) -> float:
	return _levels.get(id, 0.0)


func _apply(id: StringName, level: float) -> void:
	var voice: AudioStreamPlayer = _voices.get(id)
	if level < 0.004:
		if voice and voice.playing and _targets[id] < 0.004:
			voice.stop()
		return
	if voice == null:
		var entry := Sfx.get_entry(id)
		if entry == null or entry.is_silent() or not entry.fetch():
			return
		voice = AudioStreamPlayer.new()
		voice.stream = entry.pick()
		voice.bus = entry.bus
		voice.set_meta(&"gain", entry.volume_db)
		add_child(voice)
		_voices[id] = voice
	if not voice.playing:
		voice.play(randf() * voice.stream.get_length() * 0.95)
	voice.volume_db = linear_to_db(level) + float(voice.get_meta(&"gain"))
