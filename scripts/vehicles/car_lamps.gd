class_name CarLamps
extends Node3D
## Head lamps that light the road, tail lamps, brake lamps, reversing lamps and indicators.

## Seconds an indicator is lit and dark.
const BLINK := 0.36
## Light of both head lamps together.
const POWER := 7.0

@export var warm := Color(1.0, 0.89, 0.72)

## The switch: head lamps on.
var on := false
## 1 left, 2 right, 3 both.
var indicator := 0
## Head lamps that are broken, likewise.
var broken := 0

var _car: CarBody
var _beam: SpotLight3D
var _clock := 0.0
var _lit := false


func setup(car: CarBody) -> void:
	_car = car
	var s := car.kind.shape
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0.0, s.head_lamp.y + 0.06, s.head_lamp.z + 0.05)
	_beam.rotation.x = deg_to_rad(-3.6)
	_beam.light_color = warm
	_beam.light_energy = POWER
	_beam.light_specular = 0.25
	_beam.spot_range = 46.0
	_beam.spot_angle = 36.0
	_beam.spot_angle_attenuation = 1.3
	_beam.spot_attenuation = 1.15
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)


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
	if indicator == 0:
		_lit = false
		_clock = 0.0
		return
	var was := _lit
	_lit = fmod(_clock, BLINK * 2.0) < BLINK
	_clock += delta
	if _lit != was:
		Sfx.play_3d(&"indicator", global_position, -10.0, 1.06 if _lit else 0.94)
