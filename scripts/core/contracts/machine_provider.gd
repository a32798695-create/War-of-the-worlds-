class_name MachineProvider
extends Node3D
## Contract for the tripod system.

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it).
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
