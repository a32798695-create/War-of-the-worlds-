class_name UiKnowledge
extends RefCounted
## What the player can know: machines seen or heard, and where. Compass and map
## show this and never the truth, so losing sight of a machine matters.

## Memory of a machine fades after this many seconds.
const FORGET := 150.0
const SIGHT := 1700.0
const EARSHOT := 520.0


class Sighting:
	extends RefCounted
	var position := Vector3.ZERO
	## Seconds since the position was certain.
	var age := 0.0
	var seen := false


var machines: Dictionary[Node3D, Sighting] = {}

var _next := 0
var _wait := 0.0


func _init() -> void:
	Events.machine_horn.connect(func(machine: Node3D, position: Vector3) -> void: _hear(machine, position, 3600.0))
	Events.machine_footfall.connect(func(machine: Node3D, position: Vector3, _strength: float) -> void: _hear(machine, position, EARSHOT))


## 1 fresh .. 0 forgotten.
func certainty(machine: Node3D) -> float:
	var sighting: Sighting = machines.get(machine)
	return 1.0 - clampf(sighting.age / FORGET, 0.0, 1.0) if sighting else 0.0


func update(delta: float) -> void:
	for machine: Node3D in machines.keys():
		var sighting := machines[machine]
		sighting.age += delta
		if not is_instance_valid(machine) or not machine.is_inside_tree() or sighting.age > FORGET:
			machines.erase(machine)
	_wait -= delta
	if _wait > 0.0:
		return
	# One line of sight test at a time, a few times a second.
	_wait = 0.12
	var all := Game.machines.get_machines()
	if all.is_empty():
		return
	_next = (_next + 1) % all.size()
	_look(all[_next])


func _look(machine: Node3D) -> void:
	var eye := Game.get_focus_position()
	var at := machine.global_position
	if at.distance_to(eye) > SIGHT:
		return
	for height: float in [31.0, 14.0]:
		if Game.world.has_line_of_sight(eye, at + Vector3.UP * height):
			_note(machine, at, true)
			return


func _hear(machine: Node3D, position: Vector3, reach: float) -> void:
	if position.distance_to(Game.get_focus_position()) < reach:
		_note(machine, position, false)


func _note(machine: Node3D, position: Vector3, seen: bool) -> void:
	if not is_instance_valid(machine):
		return
	if not machines.has(machine):
		machines[machine] = Sighting.new()
	var sighting := machines[machine]
	sighting.position = position
	sighting.age = 0.0
	sighting.seen = sighting.seen or seen
