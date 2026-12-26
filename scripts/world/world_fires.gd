class_name WorldFires
extends Node3D
## Fires and smouldering remains. Any number may burn; the few that matter most to the
## viewer get flames, smoke and a light from a small pool.

const POOL := 7
const REACH := 1100.0
const MERGE := 5.0
const FLAME := "res://shaders/world/flame.gdshader"
const SMOKE := "res://shaders/world/smoke.gdshader"

class Fire:
	var position := Vector3.ZERO
	var spread := Vector3.ONE
	var age := 0.0
	## Seconds with open flames, then seconds of smoke alone.
	var life := 60.0
	var ash := 120.0

class Emitter:
	var root: Node3D
	var flames: GPUParticles3D
	var sparks: GPUParticles3D
	var smoke: GPUParticles3D
	var light: OmniLight3D
	var fire: Fire
	var seed_ := 0.0

var fires: Array[Fire] = []

var _emitters: Array[Emitter] = []
var _wait := 0.0
var _time := 0.0


func setup(world: ValleyWorld) -> void:
	var noise := world.materials.texture(&"macro_noise")
	var flame := ShaderMaterial.new()
	flame.shader = load(FLAME)
	flame.set_shader_parameter(&"macro_noise", noise)
	var smoke := ShaderMaterial.new()
	smoke.shader = load(SMOKE)
	smoke.set_shader_parameter(&"macro_noise", noise)
	for i in POOL:
		_emitters.append(_build(flame, smoke, i))


## Starts a fire, or feeds one that is already burning there.
func add(position: Vector3, spread: Vector3, life: float, ash: float) -> void:
	for fire in fires:
		if fire.position.distance_to(position) < MERGE:
			fire.life = maxf(fire.life, fire.age + life * 0.6)
			return
	var fire := Fire.new()
	fire.position = position
	fire.spread = spread
	fire.life = life
	fire.ash = ash
	fires.append(fire)
	_wait = 0.0


## A house has come down: what burnt under its roof burns on in the heap.
func sink(place: Vector3, reach: float) -> void:
	for fire in fires:
		if Vector2(fire.position.x - place.x, fire.position.z - place.z).length() < reach:
			fire.position.y = place.y + 0.9
			fire.life = maxf(fire.life, fire.age + 50.0)
			for e in _emitters:
				if e.fire == fire:
					e.root.position = fire.position


## Those with open flames near a place, the nearest first: where, and how fiercely, 0 to 1.
func burning(center: Vector3, radius: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for fire in fires:
		var fierce := _heat(fire) * clampf(0.35 + fire.spread.length() * 0.08, 0.0, 1.0)
		if fierce > 0.03 and fire.position.distance_to(center) < radius:
			out.append(Vector4(fire.position.x, fire.position.y, fire.position.z, fierce))
	out.sort_custom(func(a: Vector4, b: Vector4) -> bool:
		return Vector3(a.x, a.y, a.z).distance_squared_to(center) < Vector3(b.x, b.y, b.z).distance_squared_to(center))
	return out


## A fire grows in a few seconds and dies down towards the end of its life.
func _heat(fire: Fire) -> float:
	return clampf(fire.age / 4.0, 0.15, 1.0) * (1.0 - smoothstep(fire.life * 0.75, fire.life, fire.age))


## Position, spread, age, life and ash of the last `limit` fires.
func save(limit: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for fire: Fire in fires.slice(-limit):
		out.append_array([fire.position.x, fire.position.y, fire.position.z, fire.spread.x, fire.spread.y, fire.spread.z, fire.age, fire.life, fire.ash])
	return out


func restore(saved: PackedFloat32Array) -> void:
	for o in range(0, saved.size() - 8, 9):
		add(Vector3(saved[o], saved[o + 1], saved[o + 2]), Vector3(saved[o + 3], saved[o + 4], saved[o + 5]), saved[o + 7], saved[o + 8])
		fires[-1].age = saved[o + 6]


func follow(focus: Vector3, delta: float) -> void:
	if fires.is_empty():
		return
	_time += delta
	for i in range(fires.size() - 1, -1, -1):
		fires[i].age += delta
		if fires[i].age > fires[i].life + fires[i].ash:
			fires.remove_at(i)
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.5
		_assign(focus)
	for e in _emitters:
		if e.fire != null:
			_drive(e)


func _assign(focus: Vector3) -> void:
	var near := fires.filter(func(f: Fire) -> bool: return f.position.distance_to(focus) < REACH)
	near.sort_custom(func(a: Fire, b: Fire) -> bool: return _weight(a, focus) < _weight(b, focus))
	near.resize(mini(near.size(), _emitters.size()))
	for e in _emitters:
		if e.fire != null and not near.has(e.fire):
			e.fire = null
			e.flames.emitting = false
			e.sparks.emitting = false
			e.smoke.emitting = false
			e.light.visible = false
	for fire: Fire in near:
		if _emitters.any(func(e: Emitter) -> bool: return e.fire == fire):
			continue
		for e in _emitters:
			if e.fire == null:
				_start(e, fire)
				break


## Near and large first.
func _weight(fire: Fire, focus: Vector3) -> float:
	var worth := 1.0 + fire.spread.x + (2.0 if fire.age < fire.life else 0.0)
	return fire.position.distance_to(focus) / worth


func _start(e: Emitter, fire: Fire) -> void:
	e.fire = fire
	e.root.position = fire.position
	var wide := maxf(fire.spread.x, fire.spread.z)
	(e.flames.process_material as ParticleProcessMaterial).emission_box_extents = fire.spread
	(e.sparks.process_material as ParticleProcessMaterial).emission_box_extents = fire.spread
	(e.smoke.process_material as ParticleProcessMaterial).emission_box_extents = fire.spread * 0.8
	var scale_ := clampf(0.7 + wide * 0.38, 0.8, 2.4)
	(e.flames.process_material as ParticleProcessMaterial).scale_min = scale_ * 0.7
	(e.flames.process_material as ParticleProcessMaterial).scale_max = scale_ * 1.35
	(e.smoke.process_material as ParticleProcessMaterial).scale_min = scale_ * 0.75
	(e.smoke.process_material as ParticleProcessMaterial).scale_max = scale_ * 1.3
	e.light.omni_range = 9.0 + wide * 3.2
	for p: GPUParticles3D in [e.flames, e.sparks, e.smoke]:
		p.visibility_aabb = AABB(Vector3(-60, -8, -60), Vector3(120, 90, 120))
		p.restart()


func _drive(e: Emitter) -> void:
	var fire := e.fire
	var heat := _heat(fire)
	var haze := 1.0 - smoothstep(fire.life + fire.ash * 0.4, fire.life + fire.ash, fire.age)
	var share := clampf(float(Settings.gfx(&"particles")), 0.25, 1.0)
	e.flames.emitting = heat > 0.05
	e.sparks.emitting = heat > 0.35
	e.flames.amount_ratio = clampf(heat, 0.2, 1.0) * share
	e.smoke.emitting = haze > 0.04
	e.smoke.amount_ratio = clampf(haze * (0.55 + 0.45 * heat), 0.15, 1.0) * share
	var wind := Game.weather.get_wind() if Game.weather != null else Vector3(1.2, 0, 0.4)
	(e.smoke.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x, 0, wind.z) * 0.16 + Vector3.UP * 0.35
	e.light.visible = heat > 0.03
	e.light.light_energy = heat * (2.6 + 0.9 * sin(_time * 11.0 + e.seed_) * sin(_time * 7.3 + e.seed_ * 2.0) + 0.5 * sin(_time * 23.0 + e.seed_))


func _build(flame: ShaderMaterial, smoke: ShaderMaterial, index: int) -> Emitter:
	var e := Emitter.new()
	e.seed_ = index * 2.7
	e.root = Node3D.new()
	e.root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(e.root)
	e.flames = _particles(e.root, 46, 0.95, flame, Vector2(1.0, 1.7))
	var m := e.flames.process_material as ParticleProcessMaterial
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 2.6
	m.gravity = Vector3(0, 3.4, 0)
	m.scale_curve = _curve([Vector2(0, 0.25), Vector2(0.25, 1.0), Vector2(1, 0.30)])
	e.sparks = _particles(e.root, 20, 2.4, flame, Vector2(0.05, 0.05))
	m = e.sparks.process_material as ParticleProcessMaterial
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 5.0
	m.spread = 38.0
	m.gravity = Vector3(0.5, 0.9, 0.2)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.6
	m.turbulence_noise_scale = 3.0
	e.smoke = _particles(e.root, 58, 9.0, smoke, Vector2(1.0, 1.0))
	m = e.smoke.process_material as ParticleProcessMaterial
	m.initial_velocity_min = 2.6
	m.initial_velocity_max = 4.4
	m.spread = 9.0
	m.damping_min = 0.10
	m.damping_max = 0.22
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.3, 3.6), Vector2(1, 8.5)])
	e.smoke.preprocess = 0.0
	e.smoke.sorting_offset = -2.0
	e.light = OmniLight3D.new()
	e.light.light_color = Color(1.0, 0.50, 0.16)
	e.light.omni_attenuation = 1.3
	e.light.position = Vector3(0, 1.0, 0)
	e.light.visible = false
	e.light.distance_fade_enabled = true
	e.light.distance_fade_begin = 220.0
	e.light.distance_fade_length = 80.0
	e.root.add_child(e.light)
	return e


func _particles(parent: Node3D, amount: int, life: float, material: ShaderMaterial, size: Vector2) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.randomness = 0.4
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 1
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	p.draw_pass_1 = quad
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.direction = Vector3.UP
	m.spread = 14.0
	m.lifetime_randomness = 0.3
	p.process_material = m
	parent.add_child(p)
	return p


func _curve(points: Array[Vector2]) -> CurveTexture:
	var curve := Curve.new()
	curve.max_value = 10.0
	for point in points:
		curve.add_point(point)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture
