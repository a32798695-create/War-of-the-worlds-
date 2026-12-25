class_name CarModel
extends Node3D
## What one sees of a car that moves. One drawing for paint, inside and glass; wheels, doors,
## steering wheel, pedals and needles are turned by the graphics chip (car_state.gdshaderinc).
##
## Whoever drives it sets the fields below; between two steps of the physics it moves softly.

## A door is open this far.
const DOOR := 1.12
## Farther than this from the camera, in metres, nobody misses what the coarser model leaves out
## (LOW, MEDIUM, HIGH, ULTRA).
const FINE: Array[float] = [7.0, 12.0, 16.0, 24.0]
## From this speed on nobody can count the spokes, turns of the wheel in radians a second.
const BLURRED := 42.0

## 0 shut .. 1 open: the driver's door and the one opposite.
var doors := Vector2.ZERO
## -1 left .. 1 right.
var steer := 0.0
## m/s and 0 .. 1.
var speed := 0.0
var revs := 0.0
var pedal := 0.0
var brake := 0.0
var gear := 0
## Head lamps 0, 0.35 or 1; tail lamps 0 .. 1; lamps for going back; indicators 1 left, 2 right.
var lamps := Vector4.ZERO
var dirt := 0.0
var rain := 0.0
## 0: dark glass as parked cars have it, 1: clear.
var clear := 1.0
## Where it was dented, and how deep. At most three.
var dents := PackedVector4Array()
## The car the player drives shows everything at any distance.
var is_own := false

var look: CarLook
var _all: MeshInstance3D
var _shade: MeshInstance3D
var _wheels: Array[CarWheel] = []
var _was := PackedFloat32Array()
var _is := PackedFloat32Array()
var _sent: Dictionary[StringName, Vector4] = {}
var _dial := Vector2.ZERO
var _lever := 0.0
var _wiping := 0.0
## Row in the world's table of looks, and whether it has burnt out.
var _row := Vector2(65535.0, 0.0)


## wheels: those of the CarBody it follows; none for a car that stands in a shop window.
func setup(of: CarLook, wheels: Array[CarWheel] = []) -> void:
	look = of
	_wheels = wheels
	_all = MeshInstance3D.new()
	_all.mesh = of.body
	for i in 3:
		_all.set_surface_override_material(i, of.materials[i])
	_all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_all)
	_shade = MeshInstance3D.new()
	_shade.mesh = of.shadow
	_shade.material_override = of.shade
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_shade)
	# Open doors and turned wheels reach a little beyond the mesh as it was made.
	_all.extra_cull_margin = 0.9
	_was.resize(12)
	_is.resize(12)
	settle()


## The same paint, plate and dirt as an object of the world has.
func dress(id: int, wrecked := false) -> void:
	var from := Game.world.get_object(id)
	if from:
		var turn := from.place.basis.get_euler().y
		_all.set_instance_shader_parameter(&"home_", Vector4(from.place.origin.x, from.place.origin.y, from.place.origin.z, turn))
	_row = Vector2(65535.0 if id < 0 else float(id), 1.0 if wrecked else 0.0)


## No easing from where the wheels were before.
func settle() -> void:
	_read()
	_was = _is.duplicate()


func _physics_process(_delta: float) -> void:
	_was = _is.duplicate()
	_read()


func _read() -> void:
	for i in _wheels.size():
		var w := _wheels[i]
		_is[i] = w.turned
		_is[i + 4] = w.lift
		_is[i + 8] = w.angle


## The finer model near the camera, the coarser one farther away.
func _choose() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var far := camera.global_position.distance_to(global_position)
	var fine := is_own or far < FINE[Settings.level()] + (1.5 if _all.mesh == look.body else 0.0)
	var mesh := look.body if fine else look.middle
	if _all.mesh != mesh:
		_all.mesh = mesh


func _process(delta: float) -> void:
	_choose()
	var share := Engine.get_physics_interpolation_fraction()
	var now := PackedFloat32Array()
	now.resize(12)
	for i in 12:
		now[i] = lerpf(_was[i], _is[i], share)
	_tell(&"spin_", Vector4(fposmod(now[0], TAU), fposmod(now[1], TAU), fposmod(now[2], TAU), fposmod(now[3], TAU)), true)
	_tell(&"lift_", Vector4(now[4], now[5], now[6], now[7]), true)
	_tell(&"turns_", Vector4(now[8], now[9], _ease(doors.x) * DOOR, _ease(doors.y) * DOOR), true)
	var top := 200.0 / 3.6 if look.kind.shape.revs_dial.y > -1.0 else 160.0 / 3.6
	_dial = _dial.lerp(Vector2(clampf(absf(speed) / top, 0.0, 1.0), clampf(revs, 0.0, 1.0)), 1.0 - exp(-delta * 11.0))
	_tell(&"cabin_", Vector4(steer, _dial.x, _dial.y, pedal if pedal > brake else -brake))
	_tell(&"lamps_", lamps)
	_lever = lerpf(_lever, 0.0 if gear == 0 else (1.0 if gear % 2 == 1 else -1.0), 1.0 - exp(-delta * 9.0))
	_tell(&"self_", Vector4(_row.x, _row.y, _lever, clear))
	_wipe(delta)
	var fast := 0.0 if _wheels.is_empty() else absf(_wheels[2].spin)
	_tell(&"state_", Vector4(dirt, 1.0 if fast > BLURRED else 0.0, 0.5 - 0.5 * cos(_wiping), rain), true)
	for i in dents.size():
		_tell([&"dent_a", &"dent_b", &"dent_c"][i], dents[i])


## The wipers go to and fro as long as it rains, and lie down again afterwards.
func _wipe(delta: float) -> void:
	if rain > 0.03 or _wiping > 0.0:
		_wiping += delta * lerpf(3.6, 6.4, rain)
		if _wiping >= TAU:
			_wiping = 0.0 if rain <= 0.03 else _wiping - TAU


static func _ease(share: float) -> float:
	return smoothstep(0.0, 1.0, share)


## Only what has changed goes to the graphics chip.
func _tell(key: StringName, value: Vector4, shadow := false) -> void:
	if _sent.get(key, Vector4.INF) == value:
		return
	_sent[key] = value
	_all.set_instance_shader_parameter(key, value)
	if shadow:
		_shade.set_instance_shader_parameter(key, value)
