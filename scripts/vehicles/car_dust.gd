class_name CarDust
extends MultiMeshInstance3D
## What cars whirl up: earth from loose ground, spray from a wet road, smoke from tyres that slide and
## from an engine that has had enough. All of it is one drawing. A puff is written down once, when it is
## born; where it is now the graphics chip works out (machine_puff.gdshader).

enum { SMOKE, EARTH, SPRAY, RUBBER, BITS }

## By kind: colour and thickness, width at birth and at the end, shortest and longest life, how quickly
## it loses its first speed, how fast it rises, and its share of the wind.
const TINT: Array[Color] = [Color(0.24, 0.235, 0.23, 0.62), Color(0.47, 0.41, 0.32, 0.30), Color(0.66, 0.69, 0.72, 0.20), Color(0.72, 0.72, 0.72, 0.30), Color(0.34, 0.30, 0.24, 0.42)]
const GROWS: Array[Vector2] = [Vector2(0.30, 2.1), Vector2(0.45, 2.7), Vector2(0.35, 1.9), Vector2(0.30, 1.7), Vector2(0.35, 1.5)]
const LIVES: Array[Vector2] = [Vector2(1.6, 2.8), Vector2(1.1, 2.0), Vector2(0.5, 0.9), Vector2(0.7, 1.3), Vector2(0.6, 1.1)]
const DRAG: Array[float] = [1.2, 1.8, 2.6, 2.2, 2.4]
const RISES: Array[float] = [1.3, 0.35, 0.10, 0.5, 0.15]
const DRIFTS: Array[float] = [0.7, 0.6, 0.35, 0.5, 0.4]
## How dusty each WorldProvider.Surface is when it is dry, and the colour of its dust.
const DUSTY: Array[float] = [0.12, 0.9, 0.2, 0.25, 1.0, 0.8, 0.0, 0.05, 0.75, 0.0, 0.0, 0.0, 0.0, 0.0]
const TONES: Array[Color] = [
	Color(0.36, 0.32, 0.22), Color(0.47, 0.39, 0.28), Color(0.30, 0.24, 0.17), Color(0.44, 0.42, 0.40), Color(0.60, 0.51, 0.37), Color(0.52, 0.50, 0.45), Color(0.42, 0.42, 0.42),
	Color(0.55, 0.54, 0.52), Color(0.42, 0.33, 0.23), Color(0.6, 0.6, 0.6), Color(0.5, 0.45, 0.4), Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5)]
## Puffs in the air at a time with all particles on.
const MOST := 90

var _clock := 0.0
var _until := 0.0
var _next := 0
var _rng := RandomNumberGenerator.new()
## Puffs each car owes, by instance id.
var _owed: Dictionary[int, float] = {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	visible = false
	_resize()
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"graphics":
			_resize())


func _resize() -> void:
	var count := maxi(24, int(MOST * float(Settings.gfx(&"particles"))))
	if multimesh.instance_count == count:
		return
	multimesh.instance_count = count
	_next = 0
	for i in count:
		multimesh.set_instance_transform(i, Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3(-1000.0, 1.0, 1.0), Vector3.ZERO))


func _process(delta: float) -> void:
	_clock += delta
	visible = _clock < _until
	if visible:
		(material_override as ShaderMaterial).set_shader_parameter(&"clock", _clock)


## One puff. bulk: how large, thick: how dense, each 1 for the usual.
func puff(kind: int, at: Vector3, velocity: Vector3, bulk := 1.0, thick := 1.0, tone := Color.TRANSPARENT) -> void:
	var life := _rng.randf_range(LIVES[kind].x, LIVES[kind].y)
	var jitter := Vector3(_rng.randfn(0.0, 0.3), _rng.randfn(0.0, 0.2), _rng.randfn(0.0, 0.3))
	var settle := Game.weather.get_wind().limit_length(9.0) * DRIFTS[kind] + Vector3(0.0, RISES[kind], 0.0) + jitter * 0.4
	var tint := TINT[kind] if tone.a == 0.0 else Color(tone, TINT[kind].a)
	var size := GROWS[kind] * bulk * _rng.randf_range(0.8, 1.2)
	multimesh.set_instance_transform(_next, Transform3D(velocity + jitter, settle, Vector3(_clock, life, DRAG[kind]), at))
	multimesh.set_instance_color(_next, Color(tint.srgb_to_linear(), tint.a * thick))
	multimesh.set_instance_custom_data(_next, Color(size.x, size.y, at.y - 0.4, _rng.randf() * 0.98))
	_next = (_next + 1) % multimesh.instance_count
	_until = maxf(_until, _clock + life)


## What the wheels of a car throw up in this step.
func trail(car: CarBody, delta: float) -> void:
	var w := car.wheels[2 + Engine.get_physics_frames() % 2]
	if not w.touching:
		return
	var pace := car.linear_velocity
	var fast := pace.length()
	var wet := Game.weather.get_rain()
	var hard := w.surface == WorldProvider.Surface.ASPHALT or w.surface == WorldProvider.Surface.CONCRETE
	var kind := EARTH
	var often := 0.0
	var bulk := 1.0
	if hard and wet > 0.2 and fast > 7.0:
		kind = SPRAY
		often = minf(fast * 0.42, 11.0) * wet
		bulk = 0.7 + fast * 0.02
	elif hard and wet < 0.4 and car.slide > 2.5:
		kind = RUBBER
		often = minf(car.slide * 1.6, 12.0)
	elif not hard and fast + car.slide > 3.0:
		var dry := 1.0 - minf(wet * 1.6, 0.85)
		often = minf((fast - 2.0) * 0.55 + car.slide * 1.2, 10.0) * maxf(DUSTY[w.surface] * dry, 0.15 if car.slide > 3.0 else 0.0)
		bulk = 0.7 + minf(fast * 0.03, 0.7)
	if often <= 0.0:
		return
	var id := car.get_instance_id()
	var owed: float = _owed.get(id, 0.0) + often * delta
	if owed >= 1.0:
		owed -= 1.0
		var from := w.at + Vector3(0.0, 0.16, 0.0) + car.global_basis.z * 0.25
		puff(kind, from, pace * (0.35 if kind == SPRAY else 0.22) + Vector3(0.0, 0.7, 0.0), bulk, 1.0, TONES[w.surface] if kind == EARTH else Color.TRANSPARENT)
	_owed[id] = owed


## Something breaks: a few puffs of dust and chips.
func burst(at: Vector3, velocity: Vector3, count: int, bulk := 1.0) -> void:
	for i in count:
		puff(BITS, at + Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.6, 0.6)), velocity * _rng.randf_range(0.2, 0.6) + Vector3(0.0, _rng.randf_range(0.5, 1.8), 0.0), bulk)


func forget(car: Car) -> void:
	_owed.erase(car.get_instance_id())
