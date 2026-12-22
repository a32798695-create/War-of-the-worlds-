class_name WeatherImpact
extends Node3D
## The burst where a bolt meets the ground: a ball of light, its shine on the land,
## sparks, a skirt of dust. Several bursts can overlap when strikes follow each
## other quickly.

const BURST: PackedScene = preload("res://effects/weather/strike_burst.tscn")
const POOL := 3

var _bursts: Array[Node3D] = []
var _ages := PackedFloat32Array()
var _powers := PackedFloat32Array()
var _next := 0


func _ready() -> void:
	for i in POOL:
		var burst := BURST.instantiate() as Node3D
		burst.visible = false
		add_child(burst)
		_bursts.append(burst)
		_ages.append(INF)
		_powers.append(0.0)


func burst(position_: Vector3, power: float, gentle: bool) -> void:
	var node := _bursts[_next]
	node.global_position = position_
	node.visible = true
	_ages[_next] = 0.0
	_powers[_next] = power * (0.25 if gentle else 1.0)
	_next = (_next + 1) % POOL
	for child: Node in node.get_children():
		if child is GPUParticles3D:
			(child as GPUParticles3D).amount_ratio = clampf(power * 0.6 * float(Settings.gfx(&"particles")), 0.1, 1.0)
			(child as GPUParticles3D).restart()


func _process(delta: float) -> void:
	for i in POOL:
		if _ages[i] == INF:
			continue
		_ages[i] += delta
		var glow := _bursts[i].get_node(^"Glow") as MeshInstance3D
		var strength := _powers[i] * (exp(-_ages[i] / 0.07) + 0.25 * exp(-_ages[i] / 0.35))
		glow.visible = strength > 0.01
		glow.scale = Vector3.ONE * (18.0 + 26.0 * smoothstep(0.0, 0.12, _ages[i]))
		(glow.material_override as ShaderMaterial).set_shader_parameter(&"strength", strength)
		var pool := _bursts[i].get_node(^"Pool") as MeshInstance3D
		pool.visible = glow.visible
		(pool.material_override as ShaderMaterial).set_shader_parameter(&"strength", strength)
		if _ages[i] > 6.0:
			_ages[i] = INF
			_bursts[i].visible = false
