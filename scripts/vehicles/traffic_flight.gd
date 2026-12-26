class_name TrafficFlight
extends RefCounted
## What people in cars do when a machine comes. Whoever drives towards it brakes, each in his own time and
## manner, gets out and runs. In the machine's own game its player sees that from high up and has to find
## it on his way, so there people notice it later; those who drive away from it hurry on; and others
## get into the cars that are parked at the kerb and leave the town before it.

## A machine this near, or this near and in sight, and everybody leaves his car: on foot, and from
## the crown of the machine.
const TERROR := Vector2(130.0, 80.0)
const SIGHT := Vector2(240.0, 140.0)
## Nobody trusts in his car any more when a leg is this near.
const UNDER_IT := 42.0
## From the first sight of it until his foot is on the brake, seconds at the most.
const SLOWEST := 2.3
## How much faster than usual one drives away from it.
const HURRY := 1.4
## Cars pull out from the kerb at this distance from the machine; so many of a hundred that would have
## to pass it try that all the same.
const LEAVES := Vector2(95.0, 300.0)
const BLIND := 0.25

var _traffic: VehicleTraffic


func _init(of: VehicleTraffic) -> void:
	_traffic = of


static func is_machine() -> bool:
	return Game.mode == Game.Mode.TRIPOD


static func terror() -> float:
	return TERROR.y if is_machine() else TERROR.x


static func sight() -> float:
	return SIGHT.y if is_machine() else SIGHT.x


## Which way people want to go: away from the machine once it walks in its own game, else anywhere.
func warn(here: Vector3, roads: TrafficRoads) -> void:
	roads.dread = here if is_machine() and Game.phase == Game.Phase.INVASION else Vector3.INF


## The driver of this car looks up.
func look(car: TrafficCar) -> void:
	var machine := Game.machines.get_nearest(car.global_position) if Game.machines else null
	if machine == null:
		return
	var from := car.global_position - machine.global_position
	from.y = 0.0
	var far := from.length()
	if far > sight() or (far > terror() and not Game.world.has_line_of_sight(car.global_position + Vector3.UP * 1.3, machine.global_position + Vector3.UP * 22.0)):
		return
	if is_machine() and far > UNDER_IT and from.dot(-car.global_basis.z) > far * 0.25:
		car.hurry = HURRY
		return
	scare(car)


## He brakes, sooner or later, at the side of the road, across it, or after going back a little.
func scare(car: TrafficCar) -> void:
	if car.is_scared():
		return
	var luck := fposmod(car.id * 0.6180339, 1.0)
	var manner := TrafficCar.Manner.ASIDE
	if luck > 0.72 and _traffic.room_behind(car, 20.0) >= 20.0:
		manner = TrafficCar.Manner.BACK
	elif luck > 0.36:
		manner = TrafficCar.Manner.ACROSS
	car.flee(_traffic.half_at(car.global_position) * 0.5, manner, 0.1 + SLOWEST * pow(fposmod(car.id * 0.7548776, 1.0), 2.0))


## Somebody gets into a car at the kerb and drives off, the way it stands there. Any time, in full view.
func pull_out(here: Vector3, roads: TrafficRoads) -> bool:
	var graph := roads.graph
	var i := roads.somewhere(here, LEAVES.x, LEAVES.y)
	if i < 0:
		return false
	var blind := roads.rng.randf() < BLIND
	for object in Game.world.find_objects(VehicleTraffic.KINDS, graph.points[i], 70.0):
		var at := object.place.origin
		var far := Vector2(at.x - here.x, at.z - here.z).length()
		if object.moved or not object.is_sound() or _traffic.fleet.get_look(object.model) == null or far < LEAVES.x or far > LEAVES.y:
			continue
		if not blind and (here - at).dot(-object.place.basis.z) > 0.0:
			continue
		var road := _lane_beside(object.place, graph)
		if road.x < 0 or not _is_free_ahead(object):
			continue
		if _traffic.begin_at_kerb(object, road):
			return true
	return false


## The last two points of the lane behind a parked car, when it stands along that lane, close to it.
func _lane_beside(place: Transform3D, graph: RoadGraph) -> Vector2i:
	var none := Vector2i(-1, -1)
	var ahead := -place.basis.z
	var i := graph.nearest_point(place.origin, 1)
	if i < 0 or absf(ahead.y) > 0.2:
		return none
	for next in graph.neighbors(i):
		var way := (graph.points[next] - graph.points[i]).normalized()
		if not graph.may_drive(i, next) or way.dot(ahead) < 0.985:
			continue
		var beside := (place.origin - graph.lane_at(i, way)).dot(way.cross(Vector3.UP))
		if beside < -0.4 or beside > 3.4:
			continue
		for before in graph.neighbors(i):
			if before != next and graph.may_drive(before, i) and (graph.points[i] - graph.points[before]).normalized().dot(way) > 0.9:
				for first in graph.neighbors(before):
					if first != i and graph.may_drive(first, before) and (graph.points[before] - graph.points[first]).normalized().dot(way) > 0.85:
						return Vector2i(first, before)
	return none


func _is_free_ahead(object: WorldObject) -> bool:
	var spot := object.place * Vector3(-0.8, 0.0, -10.5)
	for other in Game.world.find_objects(VehicleTraffic.KINDS, spot, 7.0):
		if other.id != object.id:
			return false
	for car in _traffic.cars:
		if car.global_position.distance_to(object.place.origin) < 16.0:
			return false
	return true
