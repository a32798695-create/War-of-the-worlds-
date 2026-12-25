class_name CarShape
extends Resource
## Where things are on one model of car. Written by tools/vehicles/build.py together with its
## meshes, so that numbers and model always fit. The car's own space: wheels on y = 0, front
## to -Z, +X the passenger's side.

## Name of the model, here and in the world's kit.
@export var model: StringName = &""
## Width, height and length.
@export var size := Vector3(1.72, 1.42, 4.32)
@export_group("Wheels")
@export var front_axle := -1.36
@export var rear_axle := 1.28
## From the middle of the car to the middle of a tyre.
@export var front_half := 0.713
@export var rear_half := 0.718
@export var wheel_radius := 0.31
@export var wheel_width := 0.19
@export_group("Body")
## What is solid: the body up to the windows, and the cabin on top of it.
@export var hull_low := PackedVector3Array()
@export var hull_high := PackedVector3Array()
@export_group("Places")
## The DriverSeat.
@export var seat := Vector3(-0.36, 0.52, -0.05)
## The line round which the driver's door turns, and how long the door is.
@export var hinge_low := Vector3(-0.83, 0.36, -0.91)
@export var hinge_top := Vector3(-0.80, 0.78, -0.91)
@export var door_length := 1.05
## Middle of the lamps on the passenger's side; the others lie opposite.
@export var head_lamp := Vector3(0.52, 0.62, -2.17)
@export var tail_lamp := Vector3(0.58, 0.70, 2.17)
@export var exhaust := Vector3(0.45, 0.24, 2.2)
## Where a broken engine smokes.
@export var bonnet := Vector3(0.0, 0.85, -1.5)
## Middle of the inside mirror.
@export var mirror := Vector3(0.0, 1.22, -0.42)
@export_group("What moves inside")
## Steering wheel: its middle and the way it looks.
@export var rim := Vector3(-0.36, 0.86, -0.40)
@export var rim_axis := Vector3(0.0, 0.4067, 0.9135)
## Where the needles of the two dials turn, and the way the dials look.
@export var speed_dial := Vector3.ZERO
@export var revs_dial := Vector3.ZERO
@export var dial_axis := Vector3(0.0, 0.2955, 0.9553)
@export var pedals := Vector3.ZERO
@export var lever := Vector3.ZERO
@export var wipers := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
@export var screen_axis := Vector3(0.0, 0.8, -0.6)


## Where the hub of a wheel is when the car stands: 0 front left, 1 front right, 2 rear left,
## 3 rear right.
func hub(wheel: int) -> Vector3:
	var half := front_half if wheel < 2 else rear_half
	return Vector3(-half if wheel % 2 == 0 else half, wheel_radius, front_axle if wheel < 2 else rear_axle)


func wheelbase() -> float:
	return rear_axle - front_axle


## The model as a box round its own middle.
func box() -> AABB:
	return AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
