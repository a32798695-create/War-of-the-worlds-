class_name InteriorProvider
extends Node3D
## Contract for the insides of buildings: rooms, furniture, doors.
##
## A house stands closed as part of the world until the player comes near. Then its shell with
## open doorways takes its place (WorldProvider.open_building) and its rooms are set up inside.

## The rooms of a house (WorldObject.id) are set up, or about to go.
signal opened(building: int)
signal closed(building: int)

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


func set_focus(_node: Node3D) -> void:
	pass


## Whether a point lies within the rooms of a house that is set up.
func is_inside(_position: Vector3) -> bool:
	return false


## Number of the house whose rooms a point lies in (WorldObject.id), or -1.
func get_building_at(_position: Vector3) -> int:
	return -1


## What the room at a point is: &"living", &"kitchen", &"bedroom", &"bathroom", &"hall",
## &"stairs", &"shop" ... or &"" outside.
func get_room(_position: Vector3) -> StringName:
	return &""


## What one walks on indoors (WorldProvider.Surface), or -1 outside.
func get_surface(_position: Vector3) -> int:
	return -1


## Height of the floor under a point indoors, or -INF outside.
func get_floor_height(_position: Vector3) -> float:
	return -INF


## How open to the sky a point is: 1 outside, about 0.3 at a window, 0 in a dark corner. Rain,
## wind and the sound of what goes on outside follow it.
func get_openness(_position: Vector3) -> float:
	return 1.0


## Share of the sky's light that is missing for whoever stands at a point: 0 in the open.
## People and other things that are not part of the house are shaded by this much.
func get_dimness(position_: Vector3) -> float:
	return 1.0 - clampf(0.18 + 0.82 * get_openness(position_), 0.0, 1.0)


## The rooms of a house that is set up, one Dictionary for each: kind (see get_room), place
## (Vector3: the middle of its floor), size (Vector2: along the house's x and z). Empty when it is
## not set up.
func get_rooms(_building: int) -> Array[Dictionary]:
	return []


## Where people can be in a house that is set up, one Dictionary for each place:
##   kind: StringName    &"sit" (a chair, a sofa), &"stand", &"window", &"hide" (behind a bed)
##   place: Transform3D  between the feet on the floor, looking to -Z; for &"sit" the feet of
##                       whoever sits there
func get_spots(_building: int) -> Array[Dictionary]:
	return []


## Where somebody ends up who leaves the house a point is in by the shortest way: just outside
## a door, on the ground. The point itself when it is outside.
func get_exit(position_: Vector3) -> Vector3:
	return position_


## Somebody walks through a door here and now, so it opens for them and falls shut again.
func pass_door(_position: Vector3) -> void:
	pass


## Optional: what has to survive when the phone closes the game (plain values only), and
## putting it back. When load_state() returns, the house the player was in is set up and the
## player stands on its floor. It gets {} when nothing was saved.
func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
