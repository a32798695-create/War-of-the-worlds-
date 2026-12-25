class_name MachinePlume
extends MeshInstance3D
## The long trail of red smoke behind one crown, readable from across the valley.
##
## One ribbon, one draw call and no gaps, however fast the machine walks or how slow
## the pictures come. Every second the crown leaves a knot behind; the shader works
## out where the wind has carried it since. The crown nods and sways with each step:
## the knots follow its even course instead, or the broad end of the ribbon folds.

const KNOTS := 18
const EVERY := 1.0
## Seconds after which the last wisp has gone.
const LIFE := (KNOTS - 2) * EVERY
## The wind turns the whole trail at once, so it is followed slowly.
const CALM := 22.0
## The even course of the crown: seconds over which its nodding is averaged, and how
## quickly the course follows a change of pace, 1/s.
const NOD := 0.8
const STEADY := 0.4
## The pattern of the smoke repeats after so many metres.
const REPEAT := 5000.0
## Half width at the crown and most of it at the far end, in metres.
const NARROW := 3.2
const BROAD := 17.0

## Share of the wind the smoke drifts with, and the speed it goes on rising.
@export var drift := 0.8
@export var lift := 1.1
## Times as broad as the trail of a crown.
@export var bulk := 1.0

var _knots := PackedVector4Array()
var _carry := PackedFloat32Array()
## Metres of smoke laid out up to each knot.
var _laid := PackedFloat32Array()
## The crown without its nodding, the even course and its pace.
var _even := Vector3.ZERO
var _course := Vector3.ZERO
var _pace := Vector3.ZERO
var _wind := Vector3.INF
var _crown := Vector3.ZERO
var _material: ShaderMaterial


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	_material = (material_override as ShaderMaterial).duplicate()
	material_override = _material
	_material.set_shader_parameter(&"life", LIFE)
	_knots.resize(KNOTS)
	_carry.resize(KNOTS)
	_laid.resize(KNOTS)
	visible = false


## Follow the crown. smoke 0..1 is how much it gives off now, clock the seconds
## smoke is born on.
func advance(crown: Vector3, smoke: float, eager: float, clock: float, wind: Vector3, dt: float) -> void:
	if _wind == Vector3.INF or crown.distance_squared_to(_crown) > 900.0:
		fill(crown, smoke, clock, wind)  # new, or moved by a loaded game
	_crown = crown
	_wind = _wind.lerp(wind, 1.0 - exp(-dt / CALM))
	var step := minf(dt, 0.4)
	_even = _even.lerp(crown, 1.0 - exp(-step / NOD))
	_pace += (_even - _course) * STEADY * STEADY * step
	_course += (_pace + (_even - _course) * 2.0 * STEADY) * step
	var away := _away()
	var speed := maxf((away - _pace).length(), 1.0)
	_laid[0] += speed * dt
	if _laid[0] > REPEAT * 2.0:
		for i in KNOTS:
			_laid[i] -= REPEAT
	if clock - _knots[1].w >= EVERY:
		for i in range(KNOTS - 1, 1, -1):
			_knots[i] = _knots[i - 1]
			_carry[i] = _carry[i - 1]
			_laid[i] = _laid[i - 1]
		var from := _course + _pace * NOD
		_knots[1] = Vector4(from.x, from.y, from.z, clock)
		_carry[1] = smoke
		_laid[1] = _laid[0]
		_enclose(crown, clock)
	_knots[0] = Vector4(crown.x, crown.y, crown.z, clock)
	_carry[0] = smoke
	if smoke > 0.0:
		visible = true
	if not visible:
		return
	_material.set_shader_parameter(&"knots", _knots)
	_material.set_shader_parameter(&"carry", _carry)
	_material.set_shader_parameter(&"laid", _laid)
	_material.set_shader_parameter(&"clock", clock)
	_material.set_shader_parameter(&"wind", away)
	_material.set_shader_parameter(&"stray", clampf(0.05 * speed, 0.08, 0.38))
	# In still air the trail is short: a broad end would make a wall of it.
	_material.set_shader_parameter(&"half_width", Vector2(NARROW, clampf(0.3 * speed * LIFE, 6.0, BROAD)) * bulk)
	_material.set_shader_parameter(&"push", lerpf(3.6, 7.0, eager))


## Forget the past: the next step finds a trail that has been there all the time.
func restart() -> void:
	_wind = Vector3.INF


## Where the smoke of each knot is now, youngest first: the line the ribbon follows,
## without the push of the stacks.
func get_line(clock: float) -> PackedVector3Array:
	var line := PackedVector3Array()
	for knot in _knots:
		line.append(Vector3(knot.x, knot.y, knot.z) + _away() * (clock - knot.w))
	return line


## The trail as it hangs there when the crown has smoked like this for a while.
func fill(crown: Vector3, smoke: float, clock: float, wind: Vector3) -> void:
	_wind = wind
	_even = crown
	_course = crown
	_pace = Vector3.ZERO
	var speed := maxf(_away().length(), 1.0)
	for i in KNOTS:
		_laid[i] = REPEAT - i * EVERY * speed
		_knots[i] = Vector4(crown.x, crown.y, crown.z, clock - i * EVERY)
		_carry[i] = smoke
	_enclose(crown, clock)


## Where smoke goes that has lost the push of the stacks, m/s.
func _away() -> Vector3:
	return _wind * drift + Vector3.UP * lift


func _enclose(crown: Vector3, clock: float) -> void:
	var some := 0.0
	var box := AABB(crown, Vector3.ZERO)
	for i in KNOTS:
		some = maxf(some, _carry[i])
		var knot := _knots[i]
		box = box.expand(Vector3(knot.x, knot.y, knot.z) + _away() * (clock - knot.w))
	custom_aabb = box.grow(28.0)
	visible = some > 0.0
