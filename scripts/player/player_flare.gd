class_name PlayerFlare
extends RigidBody3D
## A thrown hand flare: it lands, burns for a while, lights the ground around it
## and draws the eye of every machine near enough to see it.

@export var burn_seconds := 48.0
@export var light: OmniLight3D
@export var flame: GPUParticles3D
@export var smoke: GPUParticles3D
@export var core: MeshInstance3D

var _age := 0.0
var _landed := false
var _still := 0.0
var _hiss: AudioStreamPlayer3D


func launch(speed: Vector3) -> void:
	linear_velocity = speed
	angular_velocity = Vector3(randf_range(-9, 9), randf_range(-3, 3), randf_range(-9, 9))
	Sfx.play_3d(&"flare_ignite", global_position)
	_hiss = Sfx.attach(&"flare_loop", self)


func _physics_process(delta: float) -> void:
	_age += delta
	if not _landed:
		_still = _still + delta if linear_velocity.length() < 0.8 else 0.0
		if _still > 0.25 or _age > 6.0:
			_landed = true
			Events.player_flare_landed.emit(global_position, burn_seconds - _age)
	if global_position.y < Game.world.get_water_height(global_position.x, global_position.z) - 0.15:
		_age = maxf(_age, burn_seconds - 0.4)


func _process(_delta: float) -> void:
	var left := burn_seconds - _age
	if left < -8.0:
		queue_free()
		return
	var strength := smoothstep(0.0, 0.25, _age) * smoothstep(0.0, 3.5, left)
	var flicker := 0.86 + 0.14 * sin(_age * 41.0) * sin(_age * 17.3 + 1.0) + randf_range(-0.05, 0.05)
	light.light_energy = 7.0 * strength * flicker
	light.visible = strength > 0.01
	light.position = Vector3(randf_range(-0.03, 0.03), 0.18, randf_range(-0.03, 0.03))
	core.visible = strength > 0.01
	flame.emitting = strength > 0.05
	smoke.emitting = left > 0.5
	if _hiss:
		_hiss.volume_db = linear_to_db(maxf(strength, 0.001)) - 3.0
