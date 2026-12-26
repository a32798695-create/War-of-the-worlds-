class_name CarGlows
extends MultiMeshInstance3D
## The lamps of cars after dark: a shine round each lamp that one also sees from far down the road, and
## the light they throw on the road in front of cars that have no real light of their own. One drawing
## for all of them, laid out anew for every picture (car_glow.gdshader).

## Glows in one picture at most, and how far away a car's lamps are still seen, metres.
const MOST := 80
const FAR := 650.0
## From here on both lamps of a pair are one.
const PAIR := 110.0
## Darkness from which on they show (WeatherProvider.get_darkness).
const DUSK := 0.2
const HEAD := Color(1.0, 0.87, 0.66)
const TAIL := Color(1.0, 0.06, 0.03)
## The light on the road: half its width at the far end, half its length, and how bright.
const FAN := Vector3(4.6, 9.0, 0.34)

@export var fleet: VehicleFleet

var _count := 0
var _eye := Vector3.ZERO
var _look := Vector3.FORWARD
var _strength := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 900
	top_level = true
	visible = false
	multimesh.instance_count = MOST


func _process(_delta: float) -> void:
	_count = 0
	_strength = smoothstep(DUSK, DUSK + 0.35, Game.weather.get_darkness())
	var camera := get_viewport().get_camera_3d()
	if _strength > 0.0 and camera:
		_eye = camera.global_position
		_look = -camera.global_basis.z
		for car in fleet.cars:
			if car.lamps.on or car.is_braking:
				_show(car, car.kind.shape, car.lamps.on and car.lamps.broken != 3, 1.0 if car.is_braking else 0.4, car != fleet.ride.car)
		if fleet.traffic:
			for car in fleet.traffic.cars:
				if car.lights:
					_show(car, car.kind.shape, true, 1.0 if car.is_stopping() else 0.4, true)
	multimesh.visible_instance_count = _count
	visible = _count > 0


## ahead: whether its head lamps are lit; behind: how bright the red ones are; beam: whether the light
## on the road has to be painted.
func _show(car: Node3D, shape: CarShape, ahead: bool, behind: float, beam: bool) -> void:
	var place := car.get_global_transform_interpolated()
	var to_eye := _eye - place.origin
	var far := to_eye.length()
	if far > FAR or (far > 25.0 and to_eye.dot(_look) > 0.0):
		return
	var facing := -place.basis.z.dot(to_eye / maxf(far, 0.1))
	var size := 0.28 + far * 0.0072
	if ahead and facing > 0.05:
		_pair(place, shape.head_lamp, far, size * (0.8 + 0.7 * pow(facing, 6.0)), HEAD * (0.25 + 1.15 * pow(facing, 5.0)))
	elif facing < -0.05:
		_pair(place, shape.tail_lamp, far, size * 0.72, TAIL * (behind * (0.35 + 0.65 * -facing)))
	if ahead and beam and far < 240.0 and place.basis.y.y > 0.8:
		var on := Transform3D(Basis(place.basis.x * FAN.x, -place.basis.z * FAN.y, place.basis.y), place * Vector3(0.0, 0.07, shape.head_lamp.z - FAN.y))
		_put(on, HEAD * FAN.z, 1.0)


func _pair(place: Transform3D, lamp: Vector3, far: float, size: float, light: Color) -> void:
	if far > PAIR:
		_put(Transform3D(Basis.from_scale(Vector3.ONE * size * 1.25), place * Vector3(0.0, lamp.y, lamp.z)), light, 0.0)
		return
	for side: float in [-1.0, 1.0]:
		_put(Transform3D(Basis.from_scale(Vector3.ONE * size), place * Vector3(absf(lamp.x) * side, lamp.y, lamp.z)), light, 0.0)


func _put(at: Transform3D, light: Color, flat: float) -> void:
	if _count >= MOST:
		return
	multimesh.set_instance_transform(_count, at)
	multimesh.set_instance_color(_count, Color(light.r, light.g, light.b, _strength))
	multimesh.set_instance_custom_data(_count, Color(flat, 0.0, 0.0, 0.0))
	_count += 1
