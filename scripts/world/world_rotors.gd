class_name WorldRotors
extends Node3D
## Turns the blades of the wind turbines, the sails of the windmills and the rides of the fair.
## Each rotor is a single mesh; the towers themselves are part of the merged scenery.

## Tower -> mesh of the rotor, hub in the model, turns per second in a fresh breeze, sight.
const KINDS: Dictionary[String, Array] = {
	"turbine": [&"turbine_blades", Vector3(0, 62.2, -3.0), 0.17, 4200.0],
	"windmill": [&"sails", Vector3(0, 13.05, -3.3), 0.13, 1500.0],
	"big_wheel": [&"wheel_ring", Vector3(0, 17.6, 0), 0.017, 1800.0],
	"carousel": [&"carousel_top", Vector3.ZERO, 0.075, 500.0],
}
## These run on electricity, not on wind.
const RIDES: Array[String] = ["big_wheel", "carousel"]
## Wind strength at which a rotor reaches the speed above; a storm drives it up to twice as fast.
const FRESH := 0.5
## Farther away a rotor only moves every few frames.
const CLOSE := 700.0


class Rotor:
	var rid: RID
	var row := 0
	var place := Transform3D.IDENTITY
	var pace := 0.0
	var angle := 0.0
	var speed := 0.0
	var axis := Vector3.BACK
	var ride := false


var _rotors: Array[Rotor] = []
var _world: ValleyWorld
var _tick := 0


func build(world: ValleyWorld) -> void:
	_world = world
	var t := world.data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var scenario := world.get_world_3d().scenario
	for name: String in KINDS:
		var kind := world.kit.names.find(name)
		var mesh := world.kit.meshes.get(KINDS[name][0]) as ArrayMesh
		if kind < 0 or mesh == null:
			continue
		var row := kinds.find(kind)
		while row >= 0:
			var rotor := Rotor.new()
			rotor.row = row
			rotor.place = WorldImpacts.transform_at(t["object_xform"], row * 12) * Transform3D(Basis.IDENTITY, KINDS[name][1] as Vector3)
			rotor.pace = float(KINDS[name][2]) * TAU * (0.9 + 0.2 * fposmod(row * 0.618, 1.0))
			rotor.angle = fposmod(row * 1.7, TAU)
			rotor.ride = name in RIDES
			rotor.axis = Vector3.UP if name == "carousel" else Vector3.BACK
			# The fair has been open since the morning.
			rotor.speed = rotor.pace if rotor.ride else 0.0
			rotor.rid = RenderingServer.instance_create2(mesh.get_rid(), scenario)
			RenderingServer.instance_set_transform(rotor.rid, rotor.place.rotated_local(rotor.axis, rotor.angle))
			RenderingServer.instance_geometry_set_material_override(rotor.rid, world.materials.structure_single.get_rid())
			RenderingServer.instance_geometry_set_shader_parameter(rotor.rid, &"self_", Vector4(row, 0, rotor.angle, 0))
			RenderingServer.instance_geometry_set_visibility_range(rotor.rid, 0.0, KINDS[name][3], 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
			_rotors.append(rotor)
			row = kinds.find(kind, row + 1)


## Main thread, every frame. Rotors take their time to follow the wind; a burnt-out one stands.
## Rides roll to a halt when the power fails.
func follow(eye: Vector3, delta: float) -> void:
	_tick += 1
	var wind := clampf((Game.weather.get_wind_strength() if Game.weather != null else 0.3) / FRESH, 0.12, 2.0)
	var power := Game.weather.get_power() if Game.weather != null else 1.0
	for i in _rotors.size():
		var rotor := _rotors[i]
		var at := rotor.place.origin
		var alive: bool = _world.damage.cell(WorldImpacts.key_at(at.x, at.z)).burnt.get(rotor.row, 0.0) < 0.6
		var drive := (1.0 if power > 0.5 else 0.0) if rotor.ride else wind
		rotor.speed = move_toward(rotor.speed, rotor.pace * drive if alive else 0.0, delta * (rotor.pace * 0.15 if rotor.ride else 0.12))
		rotor.angle = fposmod(rotor.angle + rotor.speed * delta, TAU)
		if eye.distance_squared_to(at) > CLOSE * CLOSE and (_tick + i) % 2 != 0:
			continue
		RenderingServer.instance_set_transform(rotor.rid, rotor.place.rotated_local(rotor.axis, rotor.angle))
		if rotor.ride:
			# Cars hang upright and horses gallop: that is up to the vertex shader.
			RenderingServer.instance_geometry_set_shader_parameter(rotor.rid, &"self_", Vector4(rotor.row, 0, rotor.angle, 0))


func _exit_tree() -> void:
	for rotor in _rotors:
		RenderingServer.free_rid(rotor.rid)
	_rotors.clear()
