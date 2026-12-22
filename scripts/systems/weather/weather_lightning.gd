class_name WeatherLightning
extends Node3D
## Draws exactly one bolt for each strike it is told about.
##
## Shapes are built on worker threads before they are needed. During an
## emergence the stepped leader comes down in the last moments before the strike,
## placed by the event's own schedule, and the strike signal fires the bolt.

const BOLT_SHADER: Shader = preload("res://shaders/weather/bolt.gdshader")
const SLOTS := 5
## The leader is visible for this long before contact.
const LEADER_SECONDS := 0.20
const PREPARE_AHEAD := 3

signal struck(bolt: WeatherBolt, position: Vector3, power: float, distance: float)

@export var flash_light: DirectionalLight3D
@export var ground_light: OmniLight3D
@export var impact: WeatherImpact

## Bolts drawn since the scene started. Tests compare this with the strikes.
var bolts_fired := 0
## xyz position, w strength of the brightest flash this frame, for the sky.
var flash := Vector4.ZERO

var _slots: Array[MeshInstance3D] = []
var _strikes: Array[WeatherStrike] = []
var _next_slot := 0
## Bolts being built or waiting, by "event:index".
var _jobs: Dictionary[String, BoltJob] = {}
## The land around each site that is being struck, by event id.
var _land: Dictionary[int, WeatherRelief] = {}
var _leader: MeshInstance3D
var _rng := RandomNumberGenerator.new()


class BoltJob:
	var task := -1
	var bolt: WeatherBolt

	func run(seed_value: int, from: Vector3, to: Vector3, power: float, relief: WeatherRelief) -> void:
		bolt = WeatherBolt.build(seed_value, from, to, power, relief)


func _ready() -> void:
	_rng.seed = 9026
	for i in SLOTS + 1:
		var slot := MeshInstance3D.new()
		slot.mesh = ArrayMesh.new()
		slot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slot.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		slot.layers = 16
		slot.extra_cull_margin = 200.0
		slot.visible = false
		var material := ShaderMaterial.new()
		material.shader = BOLT_SHADER
		slot.material_override = material
		add_child(slot)
		if i < SLOTS:
			_slots.append(slot)
			_strikes.append(null)
		else:
			_leader = slot
	Events.emergence_strike.connect(_on_emergence_strike)


func _exit_tree() -> void:
	for key: String in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
	_jobs.clear()


## 0..1 growth of the storm over the strikes; the last one is the greatest.
static func power_of(index: int, total: int) -> float:
	if index >= total:
		return 1.7
	var s := float(index - 1) / maxf(total - 1, 1)
	return lerpf(0.78, 1.18, s * s) + 0.14 * sin(index * 2.4)


## Fire one bolt now.
func strike(position: Vector3, power: float, bolt: WeatherBolt = null) -> void:
	if bolt == null:
		bolt = WeatherBolt.build(_rng.randi(), _cloud_point(position, _rng), position, power, WeatherRelief.around(position))
	bolts_fired += 1
	var gentle: bool = Settings.get_value(&"gameplay", &"reduce_flashes")
	var i := _next_slot
	_next_slot = (_next_slot + 1) % SLOTS
	_show(_slots[i], bolt)
	_strikes[i] = WeatherStrike.create(bolt, power, _rng.randi(), gentle)
	if impact:
		impact.burst(position, power, gentle)
	var distance := Game.get_focus_position().distance_to(position)
	struck.emit(bolt, position, power, distance)
	Events.lightning_struck.emit(position, power)


func _process(delta: float) -> void:
	_prepare()
	_draw_leader()
	var brightest := 0.0
	var at := Vector3.ZERO
	for i in SLOTS:
		var strike_now := _strikes[i]
		if strike_now == null:
			continue
		if strike_now.is_over():
			_strikes[i] = null
			_slots[i].visible = false
			continue
		strike_now.frame = minf(delta, 0.05)
		var material := _slots[i].material_override as ShaderMaterial
		material.set_shader_parameter(&"leader", 1.0)
		material.set_shader_parameter(&"current", strike_now.current())
		material.set_shader_parameter(&"ember", strike_now.afterglow())
		material.set_shader_parameter(&"soften", 0.35 if strike_now.gentle else 1.0)
		var strength := strike_now.light()
		if strength > brightest:
			brightest = strength
			at = strike_now.light_position()
		strike_now.age += delta
	_light(at, brightest)


func _light(at: Vector3, strength: float) -> void:
	flash = Vector4(at.x, at.y, at.z, strength)
	RenderingServer.global_shader_parameter_set(&"lightning_flash", Vector4(at.x, at.y, at.z, clampf(strength, 0.0, 1.0)))
	var on := strength > 0.004
	flash_light.visible = on
	ground_light.visible = on
	if not on:
		return
	var away := at - Game.get_focus_position()
	var distance := maxf(away.length(), 1.0)
	flash_light.light_energy = 2.3 * strength / (1.0 + 0.45 * strength) / (1.0 + pow(distance / 900.0, 2.0))
	flash_light.basis = Basis.looking_at(-away / distance, Vector3.UP if absf(away.y / distance) < 0.98 else Vector3.RIGHT)
	ground_light.global_position = Vector3(at.x, lerpf(ground_light.global_position.y, at.y, 0.5), at.z)
	ground_light.light_energy = 15.0 * strength


func _on_emergence_strike(event: EmergenceEvent, index: int, total: int, position: Vector3) -> void:
	_leader.visible = false
	var key := "%d:%d" % [event.id, index]
	var bolt: WeatherBolt = null
	if _jobs.has(key):
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
		bolt = _jobs[key].bolt
		_jobs.erase(key)
	strike(position, power_of(index, total), bolt)


## Keep the next few shapes of every running storm ready.
func _prepare() -> void:
	for event: EmergenceEvent in Emergence.active:
		if event.phase > EmergenceEvent.Phase.LIGHTNING:
			_forget(event.id)
			continue
		if event.phase < EmergenceEvent.Phase.YELLOW_CLOUDS:
			continue
		for index in range(event.strikes_done + 1, mini(event.strikes_done + PREPARE_AHEAD, EmergenceProfile.STRIKE_COUNT) + 1):
			var key := "%d:%d" % [event.id, index]
			if _jobs.has(key):
				continue
			if not _land.has(event.id):
				_land[event.id] = WeatherRelief.around(event.position())
			var rng := RandomNumberGenerator.new()
			rng.seed = event.profile.random_seed * 1000 + index
			var job := BoltJob.new()
			_jobs[key] = job
			job.task = WorkerThreadPool.add_task(job.run.bind(rng.randi(), _cloud_point(event.position(), rng), event.position(),
				power_of(index, EmergenceProfile.STRIKE_COUNT), _land[event.id]))


func _forget(event_id: int) -> void:
	_land.erase(event_id)
	for key: String in _jobs.keys():
		if key.begins_with("%d:" % event_id):
			WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
			_jobs.erase(key)


## The leader feels its way down just before the strike is due.
func _draw_leader() -> void:
	var showing := false
	if not Settings.get_value(&"gameplay", &"reduce_flashes"):
		for event: EmergenceEvent in Emergence.active:
			if event.phase != EmergenceEvent.Phase.LIGHTNING or event.strikes_done >= EmergenceProfile.STRIKE_COUNT:
				continue
			var due := event.get_strike_time(event.strikes_done + 1) - event.phase_time
			var key := "%d:%d" % [event.id, event.strikes_done + 1]
			if due > LEADER_SECONDS or due <= 0.0 or not _jobs.has(key):
				continue
			var job := _jobs[key]
			if job.bolt == null or not WorkerThreadPool.is_task_completed(job.task):
				continue
			if not _leader.visible:
				_show(_leader, job.bolt)
			var material := _leader.material_override as ShaderMaterial
			material.set_shader_parameter(&"leader", pow(1.0 - due / LEADER_SECONDS, 0.8) * 0.97)
			material.set_shader_parameter(&"current", 0.0)
			material.set_shader_parameter(&"ember", 0.0)
			showing = true
			break
	if not showing:
		_leader.visible = false


func _show(slot: MeshInstance3D, bolt: WeatherBolt) -> void:
	var mesh := slot.mesh as ArrayMesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bolt.arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	(slot.material_override as ShaderMaterial).set_shader_parameter(&"seed", randf() * 10.0)
	slot.visible = true


## Where in the cloud a bolt begins: high in the storm's throat.
func _cloud_point(target: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var around := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 260.0)
	return target + Vector3(around.x, rng.randf_range(640.0, 980.0), around.y)
