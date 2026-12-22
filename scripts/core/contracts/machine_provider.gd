class_name MachineProvider
extends Node3D
## Contract for the tripod system.

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


## Machines that are fully emerged and operating.
func get_machines() -> Array[Node3D]:
	return []


func get_nearest(_position: Vector3) -> Node3D:
	return null


## Place an already operational machine.
func spawn_machine(_position: Vector3, _yaw := 0.0) -> Node3D:
	return null


## 0..1 danger at a point, from distance, attention and weapon state.
func get_threat_at(_position: Vector3) -> float:
	return 0.0


func set_focus(_node: Node3D) -> void:
	pass


## What has to survive when the phone closes the game. Override both to add what a
## machine was doing.
func save_state() -> Dictionary:
	var places: Array[Transform3D] = []
	for machine in get_machines():
		places.append(machine.global_transform)
	return {"places": places}


## Runs after the events are back at their saved moment. Finished events have
## already stood their machines at their sites; here every machine goes back to
## where it was.
func load_state(state: Dictionary) -> void:
	var places: Array = state.get("places", [])
	var standing := get_machines()
	for i in places.size():
		var place: Transform3D = places[i]
		if i < standing.size():
			standing[i].global_transform = place
		else:
			spawn_machine(place.origin, place.basis.get_euler().y)
