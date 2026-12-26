class_name MachineFx
extends Node3D
## Every puff, clod, spark, glow and lamp beam of every machine, in five draw calls.
##
## Particles have no state on the processor: spawning writes one instance into a
## ring buffer and the vertex shader works out where it is from its birth on. An
## effect that began in the past is spawned with an `age`, which is how the
## emergence can start in the middle. Glows and beams are drawn anew every frame:
## call show_glow() and show_beam() from _process, this node commits them last.

const GRAVITY := 9.81
const MAX_GLOWS := 72
const MAX_BEAMS := 12
## Metres from a foot in which the houses tremble.
const SHUDDERS := 17.0

## Puffs, chunks and sparks at full particle quality. MEDIUM uses 60 per cent.
@export var most_puffs := 300
@export var most_chunks := 200
@export var most_sparks := 260

@export_group("Styles")
@export var dust: MachinePuffStyle
@export var mud: MachinePuffStyle
@export var spray: MachinePuffStyle
@export var steam: MachinePuffStyle
@export var crown_smoke: MachinePuffStyle
@export var burnt: MachinePuffStyle
@export var pit_dust: MachinePuffStyle

@onready var _puffs := $Puffs as MultiMeshInstance3D
@onready var _chunks := $Chunks as MultiMeshInstance3D
@onready var _sparks := $Sparks as MultiMeshInstance3D
@onready var _glows := $Glows as MultiMeshInstance3D
@onready var _beams := $Beams as MultiMeshInstance3D

## Seconds on the clock all particles are born on. Stands still while paused.
var clock := 0.0
## Puffs given out since the start.
var born := 0
## Wind at this moment, m/s. The gale of the storm blows with 20 m/s; smoke that
## followed it all the way would be gone before one sees it.
var wind: Vector3:
	get:
		return Game.weather.get_wind().limit_length(12.0) if Game.weather else Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _next := PackedInt32Array([0, 0, 0])
var _size := PackedInt32Array([1, 1, 1])
var _until := PackedFloat32Array([0.0, 0.0, 0.0])
var _materials: Array[ShaderMaterial] = []
var _glow_count := 0
var _beam_count := 0


func _ready() -> void:
	process_priority = 1000
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for node: MultiMeshInstance3D in [_puffs, _chunks, _sparks]:
		_materials.append(node.material_override as ShaderMaterial)
	for node: MultiMeshInstance3D in [_puffs, _chunks, _sparks, _glows, _beams]:
		node.visible = false
	_glows.multimesh.instance_count = MAX_GLOWS
	_beams.multimesh.instance_count = MAX_BEAMS
	_resize()
	Events.settings_changed.connect(_on_settings_changed)


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_resize()


func _resize() -> void:
	var share := float(Settings.gfx(&"particles"))
	var i := 0
	for node: MultiMeshInstance3D in [_puffs, _chunks, _sparks]:
		var count := maxi(24, int([most_puffs, most_chunks, most_sparks][i] * share))
		if count != node.multimesh.instance_count:
			node.multimesh.instance_count = count
			_size[i] = count
			_next[i] = 0
			for k in count:  # born and gone long ago
				node.multimesh.set_instance_transform(k, Transform3D(Vector3.ZERO, Vector3(-1000.0, 1.0, 1.0), Vector3(-1000.0, 1.0, 1.0), Vector3.ZERO))
		i += 1


func _process(delta: float) -> void:
	clock += delta
	for i in 3:
		_materials[i].set_shader_parameter(&"clock", clock)
	_puffs.visible = clock < _until[0]
	_chunks.visible = clock < _until[1]
	_sparks.visible = clock < _until[2]
	_glows.multimesh.visible_instance_count = _glow_count
	_glows.visible = _glow_count > 0
	_beams.multimesh.visible_instance_count = _beam_count
	_beams.visible = _beam_count > 0
	_glow_count = 0
	_beam_count = 0


## Share of the full number of particles to spawn at the chosen quality.
func share() -> float:
	return float(_size[0]) / most_puffs


## One puff. ground is the height it may not sink below, age the seconds it has
## already lived, glow overrides the light from inside.
func puff(style: MachinePuffStyle, at: Vector3, velocity: Vector3, ground: float, scale := 1.0, age := 0.0, opacity := 1.0, glow := NAN) -> void:
	var life := _rng.randf_range(style.life.x, style.life.y) * sqrt(scale)
	if age >= life:
		return
	born += 1
	var i := _next[0]
	_next[0] = (i + 1) % _size[0]
	var jitter := Vector3(_rng.randfn(0.0, 0.5), _rng.randfn(0.0, 0.35), _rng.randfn(0.0, 0.5)) * style.spread
	var settle := wind * style.wind + Vector3(0.0, style.rise, 0.0) + jitter * 0.3
	var born := clock - age
	var bulk := scale * _rng.randf_range(0.8, 1.2)
	var light := style.glow if is_nan(glow) else glow
	var pack := floorf(absf(light) * 8.0) + _rng.randf() * 0.98
	var mesh := _puffs.multimesh
	mesh.set_instance_transform(i, Transform3D(velocity + jitter, settle, Vector3(born, life, style.drag), at))
	mesh.set_instance_color(i, Color(style.tint.srgb_to_linear(), style.opacity * opacity))
	mesh.set_instance_custom_data(i, Color(style.size.x * bulk, style.size.y * bulk, ground, pack if light >= 0.0 else -pack))
	_until[0] = maxf(_until[0], born + life)


## One solid piece that flies, bounces once and lies still. ground is the height
## it falls to.
func chunk(at: Vector3, velocity: Vector3, size: float, tone: Color, ground: float, life := 7.0, bounce := 0.22, age := 0.0) -> void:
	if age >= life:
		return
	var i := _next[1]
	_next[1] = (i + 1) % _size[1]
	var born := clock - age
	var spin := Vector3(_rng.randfn(), _rng.randfn() * 0.5, _rng.randfn()) * (5.0 / (0.6 + size))
	var mesh := _chunks.multimesh
	mesh.set_instance_transform(i, Transform3D(velocity, Vector3(born, life, size), spin, at))
	mesh.set_instance_color(i, tone * _rng.randf_range(0.75, 1.2))
	mesh.set_instance_custom_data(i, Color(ground, bounce, _rng.randf_range(0.45, 1.0), _rng.randf()))
	_until[1] = maxf(_until[1], born + life)


## One streak of light, or of water when the colour is dim.
func spark(at: Vector3, velocity: Vector3, width: float, light: Color, life: float, gravity := GRAVITY, drag := 0.6, trail := 0.05) -> void:
	var i := _next[2]
	_next[2] = (i + 1) % _size[2]
	var mesh := _sparks.multimesh
	mesh.set_instance_transform(i, Transform3D(velocity, Vector3(clock, life, gravity), Vector3(width, trail, drag), at))
	mesh.set_instance_color(i, light)
	_until[2] = maxf(_until[2], clock + life)


## A round light for this frame only. lift pulls it towards the eye, in radii;
## flat 1 lays it on the ground like the patch under a lamp.
func show_glow(at: Vector3, radius: float, light: Color, lift := 0.3, flat := 0.0) -> void:
	if _glow_count >= MAX_GLOWS:
		return
	var mesh := _glows.multimesh
	mesh.set_instance_transform(_glow_count, Transform3D(Basis.from_scale(Vector3.ONE * radius), at))
	mesh.set_instance_color(_glow_count, light)
	mesh.set_instance_custom_data(_glow_count, Color(lift, flat, 0.0, 0.0))
	_glow_count += 1


## The glass of a searchlight for this frame only. facing is 1 when it looks straight at the eye:
## a small hot core then, and a wide faint halo around it. One big bright glow is a white disc.
func show_lamp(at: Vector3, facing: float, light: Color) -> void:
	var near := pow(facing, 10.0)
	show_glow(at, 1.6 + 1.5 * near, light * (0.45 + 2.6 * near), 0.4)
	var straight := pow(facing, 24.0)
	if straight > 0.02:
		show_glow(at, 3.0 + 5.0 * straight, light * (0.42 * straight), 0.4)


## A lamp beam for this frame only: from `at` along the -Z axis of `aim`.
func show_beam(at: Vector3, aim: Basis, length: float, radius: float, light: Color, haze: float) -> void:
	if _beam_count >= MAX_BEAMS:
		return
	var mesh := _beams.multimesh
	mesh.set_instance_transform(_beam_count, Transform3D(aim * Basis.from_scale(Vector3(radius, radius, length)), at))
	mesh.set_instance_color(_beam_count, light)
	mesh.set_instance_custom_data(_beam_count, Color(haze, 0.0, 0.0, 0.0))
	_beam_count += 1


# --- Composed effects ----------------------------------------------------------
## Tone of what flies up from a kind of ground.
static func tone_of(surface: WorldProvider.Surface) -> Color:
	match surface:
		WorldProvider.Surface.ASPHALT:
			return Color(0.10, 0.10, 0.105)
		WorldProvider.Surface.CONCRETE, WorldProvider.Surface.GRAVEL:
			return Color(0.34, 0.33, 0.31)
		WorldProvider.Surface.ROCK:
			return Color(0.27, 0.26, 0.25)
		WorldProvider.Surface.SAND:
			return Color(0.46, 0.38, 0.27)
		WorldProvider.Surface.FOREST:
			return Color(0.13, 0.10, 0.07)
	return Color(0.17, 0.12, 0.08)


## A foot has come down: a skirt of dust or spray and what it knocked loose.
func footfall(at: Vector3, strength: float, surface: WorldProvider.Surface, water: float, near: bool) -> void:
	var some := share() * (1.0 if near else 0.5)
	if water > 0.25:
		_splash(at, strength, water, some)
		return
	var wet := Game.weather.get_rain() if Game.weather else 0.0
	var style := mud if wet > 0.35 and surface != WorldProvider.Surface.ASPHALT and surface != WorldProvider.Surface.CONCRETE else dust
	var tone := tone_of(surface)
	var count := int(ceilf(9.0 * some))
	var turn := _rng.randf() * TAU
	for k in count:
		var a := turn + TAU * k / count + _rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0.0, sin(a))
		puff(style, at + out * 2.4 + Vector3.UP * 0.5, (out * _rng.randf_range(5.0, 8.5) + Vector3.UP * _rng.randf_range(0.8, 2.6)) * strength, at.y - 0.3, 0.7 + strength * 0.4, 0.0, lerpf(1.0, 0.45, wet) * strength)
	if not near:
		return
	for k in int(16.0 * some * strength):
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		chunk(at + out * _rng.randf_range(1.0, 3.6) + Vector3.UP * 0.2, (out * _rng.randf_range(1.5, 6.0) + Vector3.UP * _rng.randf_range(3.0, 8.0)) * strength, 0.08 + 0.26 * pow(_rng.randf(), 2.5), tone, at.y, _rng.randf_range(4.0, 7.0))

	_shudder(at, strength)


## The houses round a heavy step tremble: dust runs from the eaves, and tiles slide off the roof on
## the side of the foot.
func _shudder(at: Vector3, strength: float) -> void:
	var houses := Game.world.get_blockers(at, SHUDDERS + 12.0)
	var left := 5
	for i in range(0, houses.size(), 6):
		var far := HarrowFooting.distance_to_box(at.x, at.z, houses, i)
		var tall := houses[i + 5] - at.y
		if left == 0 or far > SHUDDERS or far < 0.5 or tall < 3.0:
			continue
		left -= 1
		var place := Transform3D(Basis(Vector3.UP, houses[i + 4]), Vector3(houses[i], at.y, houses[i + 1]))
		var half := Vector2(houses[i + 2], houses[i + 3])
		var foot := place.affine_inverse() * at
		var along_x := absf(foot.z) - half.y > absf(foot.x) - half.x
		var out := Vector3(0.0, 0.0, signf(foot.z)) if along_x else Vector3(signf(foot.x), 0.0, 0.0)
		var hard := strength * share() * (1.0 - far / SHUDDERS)
		var eaves := minf(tall * 0.62, 9.0)
		for k in int(ceilf(9.0 * hard)):
			var side := _rng.randf_range(-1.0, 1.0)
			var edge := out * Vector3(half.x, 0.0, half.y) * 1.03 + (Vector3(half.x * side, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, half.y * side))
			var from := place * (edge + Vector3.UP * eaves)
			var way := place.basis * out
			if k % 3 == 0:
				puff(dust, from, way * 0.7 + Vector3.DOWN * _rng.randf_range(0.6, 2.2), at.y, _rng.randf_range(0.5, 0.95), 0.0, 0.4 + 0.5 * hard)
			else:
				chunk(from + Vector3.UP * 0.3, way * _rng.randf_range(0.8, 2.6) + Vector3.UP * _rng.randf_range(0.0, 1.2), _rng.randf_range(0.14, 0.32), Color(0.27, 0.14, 0.10) if k % 2 else Color(0.13, 0.13, 0.15), at.y, _rng.randf_range(5.0, 8.0), 0.2)


## A house comes down: dust is pressed out of every opening and rolls away over the ground,
## a brown cloud stands up over the heap, and pieces of the roof jump about.
func collapse(place: Transform3D, size: Vector3, char_ := 1.0) -> void:
	var some := share() * clampf(sqrt(size.x * size.z) / 9.0, 0.4, 1.6)
	var wet := Game.weather.get_rain() if Game.weather else 0.0
	var low := place.origin.y
	var rim := func(a: float, y: float) -> Vector3: return place * Vector3(cos(a) * size.x * 0.52, y, sin(a) * size.z * 0.52)
	for k in int(ceilf(24.0 * some)):
		var a := TAU * k / ceilf(24.0 * some) + _rng.randf_range(-0.15, 0.15)
		var from: Vector3 = rim.call(a, _rng.randf_range(0.4, size.y * 0.3))
		var out := (from - place.origin).slide(Vector3.UP).normalized()
		puff(dust, from, out * _rng.randf_range(4.0, 9.5) + Vector3.UP * _rng.randf_range(0.2, 1.6), low - 0.4, _rng.randf_range(1.5, 2.3), 0.0, lerpf(1.0, 0.6, wet))
	# The heart of the house goes last and highest.
	for k in int(ceilf(11.0 * some)):
		var from: Vector3 = rim.call(_rng.randf() * TAU, 0.0)
		from = from.lerp(place.origin, _rng.randf_range(0.3, 0.9)) + Vector3.UP * size.y * _rng.randf_range(0.1, 0.6)
		var black := k % 3 == 0 and char_ > 0.3
		puff(burnt if black else pit_dust, from, Vector3(_rng.randfn(), _rng.randf_range(1.5, 5.5), _rng.randfn()), low - 0.4, _rng.randf_range(1.4, 2.2), 0.0, 0.9, 0.5 if black else 0.0)
	for k in int(46.0 * some):
		var from: Vector3 = rim.call(_rng.randf() * TAU, _rng.randf_range(0.2, 0.8) * size.y)
		var out := (from - place.origin).slide(Vector3.UP).normalized()
		chunk(from, out * _rng.randf_range(0.5, 4.5) + Vector3.UP * _rng.randf_range(-1.0, 4.0), 0.10 + 0.5 * pow(_rng.randf(), 2.5), Color(0.20, 0.13, 0.10) if k % 2 else Color(0.09, 0.075, 0.065), low, _rng.randf_range(6.0, 10.0), 0.18)
	for k in int(34.0 * some * smoothstep(0.2, 0.9, char_)):
		var from: Vector3 = rim.call(_rng.randf() * TAU, _rng.randf_range(0.2, 0.7) * size.y)
		spark(from.lerp(place.origin + Vector3.UP * 2.0, 0.5), Vector3(_rng.randfn(), _rng.randf_range(2.0, 9.0), _rng.randfn()), 0.045, Color(1.0, 0.42, 0.12) * _rng.randf_range(0.5, 1.4), _rng.randf_range(1.2, 3.2), -0.6, 0.9, 0.03)


func _splash(at: Vector3, strength: float, water: float, some: float) -> void:
	var top := at.y + water
	for k in int(ceilf(8.0 * some)):
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		puff(spray, Vector3(at.x, top + 0.4, at.z) + out * 2.2, (out * 4.0 + Vector3.UP * _rng.randf_range(4.0, 9.0)) * strength, top - 0.4, 1.0)
	for k in int(34.0 * some):
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		spark(Vector3(at.x, top, at.z) + out * _rng.randf_range(1.0, 3.0), (out * _rng.randf_range(2.0, 7.0) + Vector3.UP * _rng.randf_range(6.0, 14.0)) * strength, 0.07, Color(0.16, 0.19, 0.21), 1.8)


## Short hiss of steam from a joint or valve.
func vent(at: Vector3, way: Vector3, strength := 1.0) -> void:
	for k in int(ceilf(4.0 * share())):
		puff(steam, at + way * k * 0.35, way * _rng.randf_range(4.0, 9.0) * strength, at.y - 60.0, strength)
