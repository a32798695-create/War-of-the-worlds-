class_name VehiclesCase
extends TestCase
## Base for tests of cars without the valley: a flat piece of road, dry or wet, of any surface, on
## which one car obeys the test.

const HALF := 1500.0

## Ground of one kind, flat or sloping.
class Ground:
	extends WorldProvider
	var under := Surface.ASPHALT
	## Rise for each metre towards -Z.
	var slope := 0.0
	var water := NO_WATER
	var broken: Array[Vector3] = []

	func get_height(_x: float, z: float) -> float:
		return -z * slope

	func get_surface(_x: float, _z: float) -> Surface:
		return under

	func get_water_height(_x: float, _z: float) -> float:
		return water

	func get_half_extent() -> float:
		return 4096.0

	func is_ready_at(_at: Vector3, _radius := 100.0) -> bool:
		return true

	func apply_impact(at: Vector3, _radius: float, _strength: float, kind := &"") -> void:
		if kind == &"bump":
			broken.append(at)


class Air:
	extends WeatherProvider
	var rain := 0.0

	func get_rain() -> float:
		return rain


var ground: Ground
var air: Air
var car: CarBody

var _world: WorldProvider
var _weather: WeatherProvider


func before_each() -> void:
	_world = Game.world
	_weather = Game.weather
	ground = Ground.new()
	air = Air.new()
	add_child(ground)
	add_child(air)
	Game.world = ground
	Game.weather = air


func after_each() -> void:
	Game.world = _world
	Game.weather = _weather


## Builds the ground as it is set now.
func lay() -> void:
	var tilt := Basis(Vector3.RIGHT, atan(ground.slope))
	block(Transform3D(tilt, tilt * Vector3(0, -1, 0)), Vector3(HALF * 2.0, 2.0, HALF * 2.0))
	await wait_physics(1)


func block(at: Transform3D, size: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.transform = at
	add_child(body)
	return body


## A car of this kind that stands at a place and points in a direction, engine running.
func bring(kind: CarKind, at := Vector3.ZERO, yaw := 0.0) -> CarBody:
	car = CarBody.new()
	add_child(car)
	car.setup(kind)
	car.engine.running = true
	var tilt := Basis(Vector3.RIGHT, atan(ground.slope))
	at.y = ground.get_height(at.x, at.z)
	car.put(Transform3D(tilt * Basis(Vector3.UP, yaw), at))
	await wait_physics(30)
	return car


func kmh() -> float:
	return car.speed * 3.6


## Metres over the ground between two places.
static func apart(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
