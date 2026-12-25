class_name PersonFigure
extends Node3D
## Contract for a dressed person that other systems place and pose: the player seen from
## outside, somebody at the wheel of a passing car. PopulationProvider.make_figure() makes them.
##
## The node stands between the feet and looks to -Z.

## Change to another movement. See docs/UPDATE_2.md for the names; an unknown one is ignored.
## rate 1 is its own pace; begin 0 .. 1 where in the clip it starts, below 0 anywhere.
func play(_clip: StringName, _blend := 0.25, _rate := 1.0, _begin := -1.0) -> void:
	pass


## Hold one moment of a clip: share 0 .. 1 of its length. &"drive" is made for this: 0 the wheel
## turned all the way to the left, 0.5 straight, 1 to the right. Somebody at the wheel stands
## PlayerBody.SEAT_HEIGHT below the DriverSeat.
func hold(_clip: StringName, _share: float, _blend := 0.25) -> void:
	pass


## Walk or run on the spot at this speed over the ground (m/s, below 0 backwards): picks the
## gait and keeps the feet from sliding.
func walk(_speed: float) -> void:
	pass


## A movement of chest and arms only, once, over whatever the legs do.
func gesture(_clip: StringName, _blend := 0.15) -> void:
	pass


## Look somewhere: turn to the left and up from straight ahead, in radians.
func look(_turn: float, _lift: float) -> void:
	pass


## The chest turns to the left by this angle against the hips, in radians.
func turn_chest(_turn: float) -> void:
	pass


## True: every picture its own pose, as for the player. False: it holds still and costs next to
## nothing, as for somebody in a passing car.
func set_lively(_on: bool) -> void:
	pass


## Seen, or only its shadow. Without a head it is what somebody at the wheel sees of themselves.
func set_shown(_on: bool, _headless := false) -> void:
	pass


## Share of the sky's light that is missing where the figure is: 0 in the open, towards 1 in a room.
func set_dim(_share: float) -> void:
	pass


## The feet follow uneven ground: floor.call(place in the world) -> float is its height there.
## An invalid Callable: flat ground at this node.
func stand_on(_floor: Callable) -> void:
	pass


## Where a hand is now, in the world: side -1 left, 1 right. The middle of the palm, -Z along
## the fingers, +Y towards the thumb.
func get_hand(_side: int) -> Transform3D:
	return global_transform


## Bring a hand to a place in the world, as get_hand() gives it, by share 0 .. 1. Lasts until
## it is called again.
func lead_hand(_side: int, _to: Transform3D, _share: float) -> void:
	pass


## The node was just put somewhere else, from `was`, and began another movement there: let it go over
## from where the body was seen last.
func carry(_was: Transform3D) -> void:
	pass


## Where the eyes are, in the world.
func get_eyes() -> Vector3:
	return global_position + Vector3.UP * 1.6
