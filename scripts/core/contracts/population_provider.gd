class_name PopulationProvider
extends Node3D
## Contract for the crowd system.

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


func get_active_count() -> int:
	return 0


func get_initial_count() -> int:
	return 0


func get_evacuated_count() -> int:
	return 0


func get_captured_count() -> int:
	return 0


## Position of the closest active civilian, or Vector3.INF when none in range.
func find_nearest(_position: Vector3, _radius: float) -> Vector3:
	return Vector3.INF


func count_in_radius(_position: Vector3, _radius: float) -> int:
	return 0


## Biggest groups right now: [{ "position": Vector3, "count": int }], largest
## first. Machines use this to decide where to go.
func get_hotspots(_max_results := 6) -> Array[Dictionary]:
	return []


## Capture everyone within radius of the segment. Plays a non-graphic
## light-dissolve and removes them from the active crowd. Returns how many.
func capture_along(_from: Vector3, _to: Vector3, _radius: float) -> int:
	return 0


## Spread fear. level 0..1; people react by distance, sight and temperament.
func raise_alarm(_position: Vector3, _radius: float, _level: float) -> void:
	pass


## The player shouts: people nearby who hear it head for the evacuation site.
func rally(_position: Vector3, _radius: float) -> int:
	return 0


func set_focus(_node: Node3D) -> void:
	pass


## 0..1 average fear of people near a point, for audio and UI.
func get_panic_at(_position: Vector3, _radius := 120.0) -> float:
	return 0.0


## Optional: what has to survive when the phone closes the game (plain values
## only), and putting it back. load_state() gets {} when nothing was saved. It runs
## after the session is ready and the events are back at their saved moment.
func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
