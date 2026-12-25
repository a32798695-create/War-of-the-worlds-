class_name UiKnowledge
extends RefCounted
## What the player can know: machines seen or heard, and where. Compass and map
## show this and never the truth, so losing sight of a machine matters. And where the player's own
## cars were left.

## Memory of a machine fades after this many seconds.
const FORGET := 150.0
const SIGHT := 1700.0
const EARSHOT := 520.0
## So many cars are remembered, and nearer than this it is the same one.
const CARS := 3
const SAME_CAR := 7.0


class Sighting:
	extends RefCounted
	var position := Vector3.ZERO
	## Seconds since the position was certain.
	var age := 0.0
	var seen := false


var machines: Dictionary[Node3D, Sighting] = {}
## Where the player got out, the latest last.
var cars := PackedVector3Array()

var _next := 0
var _wait := 0.0


func _init() -> void:
	# Methods, not lambdas: a lambda would keep this object alive after its session.
	Events.machine_horn.connect(_on_horn)
	Events.machine_footfall.connect(_on_footfall)
	Events.vehicle_entered.connect(_on_vehicle_entered)
	Events.vehicle_left.connect(_on_vehicle_left)


func _on_vehicle_entered(vehicle: Node3D) -> void:
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].distance_to(vehicle.global_position) < SAME_CAR:
			cars.remove_at(i)


func _on_vehicle_left(vehicle: Node3D) -> void:
	_on_vehicle_entered(vehicle)
	cars.append(vehicle.global_position)
	if cars.size() > CARS:
		cars.remove_at(0)


## Known machines by their number, as the machine team counts and stores them.
func save_state() -> Array:
	var state := []
	var all := Game.machines.get_machines()
	for machine: Node3D in machines:
		var number := all.find(machine)
		if number >= 0:
			var known := machines[machine]
			state.append([number, known.position, known.age, known.seen])
	# A car stands in the same list, as machine -1.
	for car in cars:
		state.append([-1, car])
	return state


func load_state(state: Array) -> void:
	var all := Game.machines.get_machines()
	cars.clear()
	for entry: Array in state:
		if entry[0] < 0:
			cars.append(entry[1])
		elif entry[0] < all.size():
			_note(all[entry[0]], entry[1], entry[3])
			machines[all[entry[0]]].age = entry[2]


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


func _on_horn(machine: Node3D, position: Vector3) -> void:
	_hear(machine, position, 3600.0)


func _on_footfall(machine: Node3D, position: Vector3, _strength: float) -> void:
	_hear(machine, position, EARSHOT)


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
