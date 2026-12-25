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


## Somebody who was indoors comes into sight here, for example out of a car that has stopped.
## fright 0..1: above 0.4 they run at once. False when nobody was left to come.
func step_out(_position: Vector3, _yaw: float, _fright := 0.0) -> bool:
	return false


## The session begins in the middle of it: something has come out of the ground there, share 0..1,
## 1 when it stands. Everybody is where they would be by now, had they run from it.
func catch_up(_from: Vector3, _share := 1.0) -> void:
	pass


## A car comes along from one point to the other and will need so many seconds: whoever stands
## within `width` metres of its way jumps aside in time. Call it a few times a second for the
## next two or three seconds of the way. Returns how many are in the way at this moment.
func make_way(_from: Vector3, _to: Vector3, _width: float, _seconds: float) -> int:
	return 0


## A dressed person for others to place and pose, or null when there are no people. `who` picks
## clothes and face, always the same for the same number; below 0 it is the player's own figure.
func make_figure(_who := -1) -> PersonFigure:
	return null


## Specks of light that rise where somebody was taken by the beam.
func scatter_light(_at: Vector3, _height: float) -> void:
	pass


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
