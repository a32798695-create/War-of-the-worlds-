class_name CarLamps
extends Node3D
## Head lamps that light the road, tail lamps, brake lamps, reversing lamps and indicators.

## Seconds an indicator is lit and dark.
const BLINK := 0.36
## Light of both head lamps together, and metres it reaches.
const POWER := 17.0
const REACH := 64.0
## The light stands this much above the glass: from the height of the lamps it would only graze the road.
const RAISED := 0.75
## The same for the two small lamps for going back.
const BACK_POWER := 5.0
const BACK_REACH := 15.0

@export var warm := Color(1.0, 0.89, 0.72)
@export var white := Color(1.0, 0.96, 0.88)

## The switch: head lamps on.
var on := false
## 1 left, 2 right, 3 both.
var indicator := 0
## Head lamps that are broken, likewise.
var broken := 0

var _car: CarBody
var _beam: SpotLight3D
var _back: SpotLight3D
var _clock := 0.0
var _lit := false


func setup(car: CarBody) -> void:
	_car = car
	var s := car.kind.shape
	_beam = _spot(Vector3(0.0, s.head_lamp.y + RAISED, s.head_lamp.z - 0.1), warm, POWER, REACH)
	_beam.rotation.x = deg_to_rad(-3.5)
	_beam.spot_angle = 38.0
	# Most of it far ahead, little on the road right before the bumper and on the walls beside it.
	_beam.spot_angle_attenuation = 0.6
	_back = _spot(Vector3(0.0, s.tail_lamp.y + 0.5, s.tail_lamp.z + 0.1), white, BACK_POWER, BACK_REACH)
	_back.rotation = Vector3(deg_to_rad(-14.0), PI, 0.0)
	_back.spot_angle = 52.0


func _spot(at: Vector3, light: Color, power: float, reach: float) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.position = at
	spot.light_color = light
	spot.light_energy = power
	spot.light_specular = 0.25
	spot.spot_range = reach
	spot.spot_angle_attenuation = 1.3
	# Softer than in nature: near walls are not burnt out while the road farther on is still seen.
	spot.spot_attenuation = 0.55
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot)
	return spot


## Head, tail, reverse, indicators, as CarModel shows them.
func get_glow() -> Vector4:
	var tail := 1.0 if _car.is_braking else (0.45 if on else 0.0)
	return Vector4(1.0 if on else 0.0, tail, 1.0 if _car.is_backing else 0.0, float((indicator if _lit else 0) + broken * 4))


func toggle() -> void:
	on = not on
	_shine()


## A head lamp breaks.
func put_out(right: bool) -> void:
	var one := 2 if right else 1
	if broken & one:
		return
	broken |= one
	_shine()
	if is_inside_tree():
		Sfx.play_3d(&"glass_break", to_global(_beam.position), -6.0, 1.3)


## One beam stands for both lamps. With only one left it comes from its side, and is weaker.
func _shine() -> void:
	_beam.visible = on and broken != 3
	var aside := absf(_car.kind.shape.head_lamp.x)
	_beam.position.x = 0.0 if broken == 0 else (aside if broken == 1 else -aside)
	_beam.light_energy = POWER if broken == 0 else POWER * 0.6


func _process(delta: float) -> void:
	_back.visible = _car.is_backing and Game.weather.get_darkness() > 0.15
	if indicator == 0:
		_lit = false
		_clock = 0.0
		return
	var was := _lit
	_lit = fmod(_clock, BLINK * 2.0) < BLINK
	_clock += delta
	if _lit != was:
		Sfx.play_3d(&"indicator", global_position, -10.0, 1.06 if _lit else 0.94)
