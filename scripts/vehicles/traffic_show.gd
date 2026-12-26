class_name TrafficShow
extends RefCounted
## What one sees of a car that somebody else drives: near the camera the model with doors, wheels, an
## inside and lamps, farther away the parked one in one piece.

## The model with an inside is shown up to this distance from the camera (LOW, MEDIUM, HIGH, ULTRA).
const NEAR: Array[float] = [24.0, 42.0, 55.0, 70.0]
## The same for one that stands with its door open: that shows from farther away.
const NEAR_OPEN: Array[float] = [48.0, 75.0, 90.0, 110.0]
## From here on the coarsest one will do.
const SPECK: Array[float] = [75.0, 130.0, 190.0, 260.0]
const END := 480.0

var _car: TrafficCar
var _model: CarModel
var _still: MeshInstance3D


func _init(of: TrafficCar) -> void:
	_car = of
	_still = MeshInstance3D.new()
	_still.mesh = of.look.still
	_still.visibility_range_end = END
	of.add_child(_still)
	if of.id >= 0:
		Game.world.dress_object(_still, of.id)


## Whether the model with an inside is shown.
func is_near() -> bool:
	return _model != null and _model.visible


## Takes the one that fits the distance to the camera. Says whether it is the one with an inside.
func choose(far: float, wheels: Array[CarWheel]) -> bool:
	var level := Settings.level()
	var near := far < (NEAR if _car.door < 0.05 else NEAR_OPEN)[level] + (6.0 if is_near() else 0.0)
	if near and _model == null:
		_model = CarModel.new()
		_model.setup(_car.look, wheels)
		_model.dress(_car.id)
		_car.add_child(_model)
	if _model:
		_model.visible = near
	_still.visible = not near
	_still.mesh = _car.look.still if far < SPECK[level] else _car.look.speck
	return near


## Every picture: doors, steering wheel, needles, pedals and lamps as they are now. push: how it speeds up
## or brakes, m/s²; angle: how far the front wheels are turned.
func turn(push: float, angle: float, revs: float) -> void:
	var speed := _car.speed
	_model.doors = Vector2(_car.door, 0.0)
	_model.steer = -angle / _car.kind.lock
	_model.speed = absf(speed)
	_model.revs = revs
	_model.brake = 1.0 if push < -0.6 else 0.0
	_model.pedal = clampf(push / TrafficCar.GO, 0.0, 1.0)
	_model.gear = 1 + int(speed / 6.5) if speed > 0.2 else 0
	_model.rain = Game.weather.get_rain()
	var tail := (0.35 if _car.lights else 0.0) + (0.65 if _car.is_stopping() else 0.0)
	_model.lamps = Vector4(1.0 if _car.lights else 0.0, tail, 1.0 if speed < -0.05 else 0.0, 0.0)
