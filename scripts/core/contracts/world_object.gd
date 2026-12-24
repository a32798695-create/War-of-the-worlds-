class_name WorldObject
extends RefCounted
## One thing that stands in the world: a house, a parked car, a bench. What
## WorldProvider.find_objects() returns. A snapshot: ask again to see what has changed.

## The same number for the same thing in every session. -1: nothing.
var id := -1
## What it is: &"cottage_a", &"car", &"pickup" ...
var kind: StringName = &""
## Which of the models of that kind: &"car_b".
var model: StringName = &""
## The middle of its foot on the ground; its front looks to -Z. Not scaled while it is whole.
var place := Transform3D.IDENTITY
## Width, height and depth.
var size := Vector3.ONE
## Finish: wall, roof, trim, door, and a random number that picks paint, model and curtains.
var look := PackedByteArray([0, 0, 0, 0, 0])
## 0 .. 1.
var burnt := 0.0
## Knocked over, crushed or thrown; of a house: fallen in.
var wrecked := false
## Stands where somebody has put it (WorldProvider.place_object), not where it has always been.
var moved := false


## In one piece: a car that drives, a house one can enter.
func is_sound() -> bool:
	return id >= 0 and not wrecked and burnt < 0.3
