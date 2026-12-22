class_name MachineDirector
extends MachineProvider
## Owns every machine: spawns them, spreads their update cost, answers threat
## queries.

const HARROW := preload("res://scenes/tripod/harrow.tscn")

## Distances from the viewer where machines drop to the cheaper tiers.
@export var middle_distance := 260.0
@export var far_distance := 800.0

var _machines: Array[Node3D] = []
var _focus: Node3D
var _next_seed := 7


func get_machines() -> Array[Node3D]:
	return _machines


func get_nearest(at: Vector3) -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for machine: Node3D in _machines:
		var d := machine.global_position.distance_squared_to(at)
		if d < best_distance:
			best_distance = d
			best = machine
	return best


func spawn_machine(at: Vector3, yaw := 0.0) -> Node3D:
	var machine := _create()
	machine.start_at(at, yaw)
	_machines.append(machine)
	Events.machine_spawned.emit(machine)
	return machine


func set_focus(node: Node3D) -> void:
	_focus = node


func _create() -> Harrow:
	var machine := HARROW.instantiate() as Harrow
	machine.seed_value = _next_seed
	machine.name = "Harrow%d" % _next_seed
	_next_seed += 13
	add_child(machine)
	return machine


func _process(_delta: float) -> void:
	var eye := Game.get_focus_position()
	for machine: Harrow in _machines:
		var d := eye.distance_to(machine.global_position + Vector3.UP * 25.0)
		machine.tier = Harrow.Tier.NEAR if d < middle_distance else (Harrow.Tier.MIDDLE if d < far_distance else Harrow.Tier.FAR)
		machine.model.update_lod(eye)
