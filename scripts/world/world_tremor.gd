class_name WorldTremor
extends RefCounted
## The ground trembles: whenever something enormous comes down, a wave runs through it. Trees, bushes and
## wires shiver as it passes, water throws rings. The shaders do the work (ground_tremble() in
## world_common.gdshaderinc); this only remembers the two shocks that matter most to whoever looks.

const SLOTS: Array[StringName] = [&"ground_shock_a", &"ground_shock_b"]
## Seconds after which nothing moves any more.
const LASTS := 5.0
## Metres the wave reaches with strength 1.
const REACH := 150.0
## A step of a machine has this radius; what is wider shakes more.
const STEP := 5.5

## x, z, age, strength of each.
var _shocks: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var _eye := Vector3.ZERO


func _init() -> void:
	quiet()
	Events.ground_impact.connect(_on_ground_impact)


func quiet() -> void:
	for i in SLOTS.size():
		_shocks[i] = Vector4.ZERO
		RenderingServer.global_shader_parameter_set(SLOTS[i], Vector4.ZERO)


func follow(eye: Vector3, delta: float) -> void:
	_eye = eye
	for i in SLOTS.size():
		var shock := _shocks[i]
		if shock.w <= 0.0:
			continue
		shock.z += delta
		if shock.z > LASTS:
			shock = Vector4.ZERO
		_shocks[i] = shock
		RenderingServer.global_shader_parameter_set(SLOTS[i], shock)


## The shocks that can still be felt: x, z, seconds since, strength.
func get_shocks() -> Array[Vector4]:
	return _shocks.filter(func(shock: Vector4) -> bool: return shock.w > 0.0)


func _on_ground_impact(at: Vector3, radius: float, strength: float) -> void:
	var shock := Vector4(at.x, at.z, 0.0, clampf(strength * sqrt(radius / STEP), 0.0, 1.7))
	var weaker := 0 if _felt(_shocks[0]) <= _felt(_shocks[1]) else 1
	if _felt(shock) > _felt(_shocks[weaker]):
		_shocks[weaker] = shock


## How much of a shock is still to be seen from where the eye is.
func _felt(shock: Vector4) -> float:
	var far := Vector2(shock.x - _eye.x, shock.y - _eye.z).length()
	return shock.w * exp(-shock.z * 1.1) / (1.0 + maxf(far - 60.0, 0.0) * 0.02)
