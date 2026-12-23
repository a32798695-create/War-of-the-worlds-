class_name MachineRay
extends Node3D
## What one sees of a firing weapon: the ray, the light where it lands, and the
## glare at both ends. Every machine owns one; it costs nothing while it is off.

@export var light_energy := 9.0

@onready var _ribbon := $Ribbon as MeshInstance3D
@onready var _light := $Light as OmniLight3D

var _material: ShaderMaterial
var _clock := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	_material = (_ribbon.material_override as ShaderMaterial).duplicate()
	_ribbon.material_override = _material
	put_out()


func put_out() -> void:
	_ribbon.visible = false
	_light.visible = false


## Draw the ray for this frame. power 0..1 fades it in and out.
func shine(from: Vector3, to: Vector3, power: float, fx: MachineFx, delta: float) -> void:
	_clock = fmod(_clock + delta, 600.0)
	_ribbon.visible = power > 0.01
	_light.visible = _ribbon.visible
	if not _ribbon.visible:
		return
	_material.set_shader_parameter(&"from", from)
	_material.set_shader_parameter(&"to", to)
	_material.set_shader_parameter(&"power", power)
	_material.set_shader_parameter(&"clock", _clock)
	var calm: bool = Settings.get_value(&"gameplay", &"reduce_flashes")
	_material.set_shader_parameter(&"beat", floorf(_clock * (5.0 if calm else 22.0)))
	var flicker := 1.0 if calm else 0.85 + 0.15 * sin(_clock * 47.0) * sin(_clock * 31.0)
	_light.global_position = to + (from - to).normalized() * 3.5
	_light.light_energy = light_energy * power * flicker
	fx.show_glow(to + (from - to).normalized() * 1.2, 7.5 * flicker, Color(0.28, 0.52, 1.0) * (0.95 * power), 0.5)
	fx.show_glow(to, 16.0, Color(0.16, 0.36, 0.95) * (0.55 * power), 0.4, 1.0)
	fx.show_glow(from, 5.5 * flicker, Color(0.32, 0.58, 1.0) * (1.2 * power), 0.6)


## The emitter before the ray breaks out: a light that grows and shivers.
func gather(at: Vector3, share: float, fx: MachineFx, delta: float) -> void:
	_clock = fmod(_clock + delta, 600.0)
	var shiver := 1.0 + 0.25 * share * sin(_clock * 60.0)
	fx.show_glow(at, (1.0 + 5.0 * share) * shiver, Color(0.22, 0.48, 1.0) * (0.25 + 1.1 * share * share), 0.6)
