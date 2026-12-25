class_name MachineColumns
extends RefCounted
## Tall columns of smoke and steam that stand over the valley and lean with the wind. From the
## height of a machine they are what one sees of a fire or of a works, from miles away. Each is one
## ribbon, the same as the trail behind a crown (MachinePlume), so it costs one draw call.

enum Kind { SMOKE, STEAM }

const PLUME := preload("res://effects/tripod/machine_plume.tscn")
## What the ribbon of a crown would have to change: colour of fresh and of old smoke, the glow at its
## foot, how thick its middle is, and how much of it has thinned out at the end.
const LOOKS: Dictionary[Kind, Dictionary] = {
	Kind.SMOKE: {&"fresh": Color(0.15, 0.135, 0.125), &"stale": Color(0.27, 0.26, 0.255), &"ember": Color(5.0, 1.7, 0.35), &"heart": 1.7, &"thins": 0.5},
	Kind.STEAM: {&"fresh": Color(0.93, 0.94, 0.95), &"stale": Color(0.80, 0.82, 0.84), &"ember": Color.BLACK, &"heart": 2.0, &"thins": 0.8},
}
## Upward speed, m/s, share of the wind they drift with, and size: steeper and broader than behind a
## crown.
const LIFT := 6.2
const DRIFT := 0.5
const BULK := 1.45
## Seconds until a column stands and until it has thinned out.
const COMES := 7.0
const GOES := 40.0


class Column:
	var plume: MachinePlume
	var at := Vector3.ZERO
	var kind := Kind.SMOKE
	## Seconds since it began, and seconds it lasts; INF for one that is told how thick it is.
	var age := 0.0
	var lasts := INF
	## 0 .. 1.
	var thick := 1.0


var all: Array[Column] = []


func add(host: Node3D, at: Vector3, kind: Kind, lasts := INF, age := 0.0) -> Column:
	var one := Column.new()
	one.at = at
	one.kind = kind
	one.lasts = lasts
	one.age = age
	one.plume = PLUME.instantiate() as MachinePlume
	one.plume.lift = LIFT
	one.plume.drift = DRIFT
	one.plume.bulk = BULK
	host.add_child(one.plume)
	var material := one.plume.material_override as ShaderMaterial
	for key: StringName in LOOKS[kind]:
		material.set_shader_parameter(key, LOOKS[kind][key])
	all.append(one)
	return one


func advance(dt: float, fx: MachineFx) -> void:
	for i in range(all.size() - 1, -1, -1):
		var one := all[i]
		var first := one.age == 0.0
		one.age += dt
		if one.age > one.lasts + MachinePlume.LIFE:
			one.plume.queue_free()
			all.remove_at(i)
			continue
		if one.lasts < INF:
			one.thick = smoothstep(0.0, COMES, one.age) * (1.0 - smoothstep(one.lasts - GOES, one.lasts, one.age))
		if first:
			# The air over the roof was clear until now.
			one.plume.fill(one.at, 0.0, fx.clock, fx.wind)
		one.plume.advance(one.at, one.thick, 0.35, fx.clock, fx.wind, dt)
