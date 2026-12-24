class_name CameraBoom
extends RefCounted
## Holds a camera behind what it follows, as on a pole. The pole gets shorter at once when
## something comes in between, and slowly longer again when there is room.

const WORLD := 1 << 0
const PROPS := 1 << 1
const TRUNKS := 1 << 6

## How long the pole would like to be, metres.
var length := 3.0
## Room the camera needs on every side.
var room := 0.2
## Never lower than this above the ground.
var clearance := 0.3
## How fast it gets longer again: share of the missing length per second.
var quickness := 2.6
## Physics layers it does not go through.
var mask := WORLD | PROPS | TRUNKS
## Bodies it ignores: what it follows.
var exclude: Array[RID] = []

var _now := 3.0
var _ball := SphereShape3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	_sweep.shape = _ball


## Jump to this length without easing.
func reset(to: float) -> void:
	length = to
	_now = to


## How long the pole is at the moment.
func get_length() -> float:
	return _now


## Where the camera goes. pivot: what it looks at, inside free space; back: from there towards
## the camera, a unit vector.
func place(space: PhysicsDirectSpaceState3D, pivot: Vector3, back: Vector3, delta: float) -> Vector3:
	var free := _free(space, pivot, back)
	_now = free if free < _now else lerpf(_now, free, 1.0 - exp(-delta * quickness))
	var at := pivot + back * _now
	var world := Game.world
	var low := world.get_height(at.x, at.z) + clearance
	# Not under a bridge or in a cellar: there the ground is meant to be overhead.
	if at.y < low and pivot.y > world.get_height(pivot.x, pivot.z) - 0.5:
		at.y = low
	return at


## How far one gets from a point along a way before something is there, metres.
func room_towards(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3) -> float:
	_ball.radius = room
	_sweep.collision_mask = mask
	_sweep.exclude = exclude
	_sweep.transform = Transform3D(Basis.IDENTITY, from)
	_sweep.motion = way
	var part := space.cast_motion(_sweep)
	return way.length() * (part[0] if part.size() == 2 else 1.0)


func _free(space: PhysicsDirectSpaceState3D, pivot: Vector3, back: Vector3) -> float:
	_ball.radius = room
	_sweep.collision_mask = mask
	_sweep.exclude = exclude
	_sweep.transform = Transform3D(Basis.IDENTITY, pivot)
	_sweep.motion = back * length
	var part := space.cast_motion(_sweep)
	if part.size() == 2 and part[0] > 0.0:
		return length * part[0]
	# Something touches the ball where it starts. A thin ray still finds the way out.
	var ray := PhysicsRayQueryParameters3D.create(pivot, pivot + back * (length + room), mask, exclude)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return length
	return maxf(pivot.distance_to(hit["position"] as Vector3) - room, 0.05)
