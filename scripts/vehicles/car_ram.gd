class_name CarRam
extends RefCounted
## What stands in the way of a car and gives way: fences and hedges, signs, bins, benches. The world is
## asked a moment before the car is there, so that it does not stop dead against something it flattens.
## Other cars that stand or drive there are let loose at the same moment, and can be shoved.

## Seconds between two looks, and how far ahead they go.
const LOOK := 0.07
const AHEAD := 0.32
## Slower than this nothing breaks, m/s; and a car of this weight at this speed hits with strength 1.
const LEAST := 1.6
const WEIGHT := 1150.0
const FULL := 19.0
## Fences, and posts.
const LAYERS := 1 << 1 | 1 << 9
const CARS: Array[StringName] = [&"car", &"pickup", &"van", &"utility"]
## What one of these takes from the speed of the car, m/s, and how much more for the heavy ones.
const LOSS := 0.35
const HEAVY := 2.2

var _wait := 0.0
var _names: Array[StringName] = []
var _gone: Array[int] = []


func _init() -> void:
	for named: String in WorldImpacts.LIGHT:
		_names.append(StringName(named))
	_names.append_array(CARS)


func look(car: Car, fleet: VehicleFleet, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var pace := car.linear_velocity
	pace.y = 0.0
	var fast := pace.length()
	if fast < LEAST:
		return
	_wait = LOOK
	var way := pace / fast
	var s := car.kind.shape.size
	var end := signf(way.dot(-car.global_basis.z))
	var from := car.global_transform * Vector3(0.0, 0.75, -end * (s.z * 0.5 - 0.15))
	var reach := fast * AHEAD + 0.6
	var strength := fast / FULL * sqrt(car.mass / WEIGHT)
	_things(car, fleet, from, way, reach, strength)
	_fences(car, from, way, reach, strength)


func _fences(car: Car, from: Vector3, way: Vector3, reach: float, strength: float) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(car.kind.shape.size.x + 0.1, 0.8, 0.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(car.global_basis.orthonormalized(), from)
	query.motion = way * reach
	query.collision_mask = LAYERS
	query.exclude = [car.get_rid()]
	var space := car.get_world_3d().direct_space_state
	var before := space.cast_motion(query)
	if before[1] >= 1.0:
		return
	var spot := from + way * (reach * before[1] + 0.15)
	Game.world.apply_impact(Vector3(spot.x, car.global_position.y, spot.z), box.size.x * 0.5 + 0.15, strength, &"bump")
	var after := space.cast_motion(query)
	if after[1] > before[1] + 0.02:
		_brush(car, spot, way, LOSS)


## Light things that stand about, and cars.
func _things(car: Car, fleet: VehicleFleet, from: Vector3, way: Vector3, reach: float, strength: float) -> void:
	var half := car.kind.shape.size.x * 0.5
	for one in fleet.traffic.cars.duplicate() if fleet.traffic else []:
		if _hits((one as TrafficCar).global_transform, (one as TrafficCar).kind.shape.size, from, way, reach, half):
			fleet.let_loose(one as TrafficCar)
	for object in Game.world.find_objects(_names, from + way * reach * 0.5, reach * 0.5 + 4.0):
		if not _hits(object.place, object.size, from, way, reach, half):
			continue
		if CARS.has(object.kind):
			if object.is_sound():
				var other := fleet.fetch(object.id)
				if other:
					other.release()
			continue
		var needs: float = WorldImpacts.LIGHT.get(String(object.kind), INF)
		if object.wrecked or strength < needs:
			continue
		var at := object.place.origin
		Game.world.apply_impact(at, 0.3, strength, &"bump")
		_brush(car, Vector3(at.x, from.y, at.z), way, LOSS + needs * HEAVY)


## Whether a box on the ground lies in the way of the car.
func _hits(place: Transform3D, size: Vector3, from: Vector3, way: Vector3, reach: float, half: float) -> bool:
	if absf(place.origin.y - from.y) > 3.0:
		return false
	var inside := place.orthonormalized().affine_inverse()
	var along := 0.0
	while along <= reach:
		var at := inside * (from + way * along)
		if absf(at.x) < size.x * 0.5 + half and absf(at.z) < size.z * 0.5 + half:
			return true
		along += 0.8
	return false


## Something broke: it takes a little speed, and scratches.
func _brush(car: Car, at: Vector3, way: Vector3, loss: float) -> void:
	loss = minf(loss, car.linear_velocity.length() * 0.5)
	car.linear_velocity -= way * loss
	car.brushed(at, loss)
