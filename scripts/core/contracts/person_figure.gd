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


## Look somewhere: turn to the left and up from straight ahead, in radians.
func look(_turn: float, _lift: float) -> void:
	pass


## True: every picture its own pose, as for the player. False: it holds still and costs next to
## nothing, as for somebody in a passing car.
func set_lively(_on: bool) -> void:
	pass


## Where a hand is now, in the world: side -1 left, 1 right.
func get_hand(_side: int) -> Transform3D:
	return global_transform
