class_name DriverSeat
extends Marker3D
## The driver's place in a vehicle, for PlayerBody.sit_down() and for a PersonFigure at the wheel.
##
## This node marks the middle between the hip joints of whoever sits here and looks ahead (-Z).
## Every vehicle keeps the measures below, so that one pose fits them all. In this valley one
## drives on the right: the seat is on the left.

## Middle of the steering wheel, seen from the seat.
const WHEEL := Vector3(0.0, 0.36, -0.42)
## Radius of its rim, and how far its top leans away from the driver.
const RIM := 0.185
const WHEEL_LEAN := deg_to_rad(24.0)
## Where the heels rest on the floor. The cushion is about 0.09 m below the seat's point.
const HEELS := Vector3(0.0, -0.24, -0.80)
## Eyes of a driver of middle size.
const EYES := Vector3(0.0, 0.66, 0.06)
## Free room over the seat's point that a head needs.
const HEAD := 0.86
## Seconds it takes to climb in and out. The door has to be open for that long.
const GET_IN := 1.3
const GET_OUT := 1.1

## Where one stands to get in: on the ground beside the open door, in this node's space.
@export var beside := Vector3(-0.95, -0.62, 0.05)

## Turn of the wheel: -1 all the way to the left .. 1 to the right. The hands follow it.
var steer := 0.0


## That place in the world, on the ground.
func get_beside() -> Vector3:
	var at := global_transform * beside
	at.y = Game.world.get_floor_height(at.x, at.z)
	return at
