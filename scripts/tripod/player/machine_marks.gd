class_name MachineMarks
extends RefCounted
## What the scan has felt besides people: a cold light lies on every car and round every other
## machine as soon as the ring has reached it, for as long as it is known. People get their mark and
## their number from the instruments (UiScanMarks).

## Cars that can carry a light at a time, the nearest ones.
const MOST := 40
const LIGHT := Color(0.16, 0.52, 1.0)
## Metres of a light on a car and round a machine.
const CAR := 3.4
const MACHINE := 15.0
## Brightness when the ring touches it, and while it is known; seconds of the last fading.
const TOUCHED := 1.5
const KNOWN := 0.55
const FADES := 3.0

## Cars and machines that were found, more than carry a light.
var many := 0

var _middle := Vector3.ZERO
var _cars := PackedVector3Array()
var _others: Array[Node3D] = []


## Whole cars that stand in the valley or drive, within a radius; the nearest first. In the middle of a
## town that takes 2 ms: once per scan.
static func cars_near(at: Vector3, radius: float) -> PackedVector3Array:
	var places: Array[Vector3] = []
	for car in Game.world.find_objects(VehicleTraffic.KINDS, at, radius):
		if car.is_sound():
			places.append(car.place.origin)
	for car in Game.vehicles.get_vehicles():
		if car.global_position.distance_to(at) < radius:
			places.append(car.global_position)
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	return PackedVector3Array(places)


static func machines_near(at: Vector3, radius: float, besides: Node3D) -> Array[Node3D]:
	return Game.machines.get_machines().filter(func(one: Node3D) -> bool: return one != besides and one.global_position.distance_to(at) < radius)


func find(at: Vector3, radius: float, own: Node3D) -> void:
	_middle = at
	_cars = cars_near(at, radius)
	_others = machines_near(at, radius, own)
	many = _cars.size() + _others.size()
	_cars.resize(mini(_cars.size(), MOST))


## For one picture. `since`: seconds since the scan began; `front`: metres the ring has run.
func show(fx: MachineFx, since: float, front: float, speed: float, lasts: float) -> void:
	var left := clampf((lasts - since) / FADES, 0.0, 1.0)
	if left <= 0.0:
		return
	for at in _cars:
		_light(fx, at + Vector3.UP * 0.9, CAR, front, speed, left)
	for other in _others:
		if is_instance_valid(other):
			_light(fx, (other as Harrow).shown.yoke.origin + Vector3.DOWN * 9.0 if other is Harrow else other.global_position, MACHINE, front, speed, left * 0.7)


func _light(fx: MachineFx, at: Vector3, radius: float, front: float, speed: float, left: float) -> void:
	var past := front - at.distance_to(_middle)
	if past < 0.0:
		return
	var glow := KNOWN + (TOUCHED - KNOWN) * exp(-4.0 * past / speed)
	fx.show_glow(at, radius * (1.0 + 0.5 * glow), LIGHT * glow * left, 0.6)
