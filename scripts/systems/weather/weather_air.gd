class_name WeatherAir
extends Node3D
## Everything that falls or flies: rain near and far, splashes, leaves, blown
## dust and the ring of dust around an emergence.
##
## Particles live in boxes that follow the eye and wrap round, so amounts can
## change instantly and nothing needs a warm-up.

@export var drops: GPUParticles3D
@export var splashes: GPUParticles3D
@export var sheets: Array[MeshInstance3D] = []
@export var leaves: GPUParticles3D
@export var dust: GPUParticles3D
@export var wall: GPUParticles3D
@export var floor_map: GPUParticlesCollisionHeightField3D

const DROPS := 5200
const LEAVES := 520
const DUST := 90
const WALL := 150
## Speed at which the streak texture passes, in texture heights per second.
const SHEET_SPEED: Array[float] = [1.15, 0.95, 0.72]

## 1 with a roof over the eye. Changes over a second or so, as eyes do.
var indoors := 0.0
## The same for the pupil, which takes longer: nothing may pulse along the edge of a wood.
var pupil := 0.0

var _clock := 0.0
var _scroll := PackedFloat32Array([0.0, 0.0, 0.0])
var _covered := false
var _probe := 0.0


func apply_settings() -> void:
	var amount := float(Settings.gfx(&"particles"))
	drops.amount = maxi(int(DROPS * amount), 200)
	leaves.amount = maxi(int(LEAVES * amount), 40)
	dust.amount = maxi(int(DUST * amount), 16)
	wall.amount = maxi(int(WALL * amount), 40)


func update(delta: float, look: WeatherLook, storm: WeatherStorm, wind: WeatherWind, light: Color, flash: float, eye: Vector3) -> void:
	_clock += delta
	var velocity := wind.velocity()
	_probe -= delta
	if _probe <= 0.0:
		_probe = 0.35
		_covered = Game.world.is_sheltered(eye)
	indoors = move_toward(indoors, 1.0 if _covered else 0.0, delta * 0.9)
	pupil = move_toward(pupil, 1.0 if _covered else 0.0, delta * 0.4)
	var glow := light + Color(0.72, 0.82, 1.0) * flash * 0.9
	_rain(delta, look.rain, velocity, glow, eye)
	_carried(leaves, look.leaves, velocity, eye + Vector3.UP * 2.0)
	_carried(dust, look.dust, velocity, eye + Vector3.UP * 1.5)
	_ring(storm, velocity)
	floor_map.global_position = eye.snapped(Vector3(2.0, 4.0, 2.0))


func _rain(delta: float, amount: float, velocity: Vector3, glow: Color, eye: Vector3) -> void:
	var on := amount > 0.01
	drops.visible = on
	splashes.visible = on
	for sheet: MeshInstance3D in sheets:
		sheet.visible = on
	if not on:
		return
	var fall := Vector3(velocity.x * 0.42, -12.5 - 2.0 * amount, velocity.z * 0.42)
	var tone := Vector3(glow.r, glow.g, glow.b)
	var process := drops.process_material as ShaderMaterial
	drops.global_position = eye
	process.set_shader_parameter(&"center", eye + Vector3.UP * 3.0)
	process.set_shader_parameter(&"fall", fall)
	process.set_shader_parameter(&"share", clampf(amount * 1.15, 0.0, 1.0))
	(drops.material_override as ShaderMaterial).set_shader_parameter(&"light", tone)
	(splashes.material_override as ShaderMaterial).set_shader_parameter(&"light", tone)
	splashes.global_position = eye
	var lean := Vector2(fall.x, fall.z) / -fall.y
	for i in sheets.size():
		var sheet := sheets[i]
		sheet.global_position = eye + Vector3.UP * 11.0
		_scroll[i] = fposmod(_scroll[i] + delta * SHEET_SPEED[i], 100.0)
		var material := sheet.material_override as ShaderMaterial
		material.set_shader_parameter(&"amount", amount * (1.0 - indoors * (0.9 if i == 0 else 0.0)))
		material.set_shader_parameter(&"scroll", _scroll[i])
		material.set_shader_parameter(&"lean", lean)
		material.set_shader_parameter(&"light", tone)


func _carried(particles: GPUParticles3D, amount: float, velocity: Vector3, at: Vector3) -> void:
	particles.visible = amount > 0.01
	if not particles.visible:
		return
	particles.global_position = at
	var process := particles.process_material as ShaderMaterial
	process.set_shader_parameter(&"center", at)
	process.set_shader_parameter(&"wind", velocity)
	process.set_shader_parameter(&"share", clampf(amount, 0.0, 1.0))
	process.set_shader_parameter(&"clock", _clock)


## Dust standing round the site while the ground opens, turning with the storm.
func _ring(storm: WeatherStorm, velocity: Vector3) -> void:
	wall.visible = storm.dust_wall > 0.01
	if not wall.visible:
		return
	wall.global_position = storm.center
	var process := wall.process_material as ShaderMaterial
	process.set_shader_parameter(&"center", storm.center)
	process.set_shader_parameter(&"share", storm.dust_wall)
	process.set_shader_parameter(&"clock", _clock)
	process.set_shader_parameter(&"wind", velocity)
