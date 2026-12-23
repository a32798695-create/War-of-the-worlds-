class_name MachinePlume
extends MeshInstance3D
## The long trail of red smoke behind one crown, readable from across the valley.
##
## One ribbon, one draw call and no gaps, however fast the machine walks or how slow
## the pictures come. Every second the crown leaves a knot behind; the shader works
## out where the wind has carried it since.

const KNOTS := 18
const EVERY := 1.0
## Seconds after which the last wisp has gone.
const LIFE := (KNOTS - 2) * EVERY
## The wind turns the whole trail at once, so it is followed slowly.
const CALM := 22.0

## Share of the wind the smoke drifts with, and the speed it goes on rising.
@export var drift := 0.8
@export var lift := 1.1

var _knots := PackedVector4Array()
var _carry := PackedFloat32Array()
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
	visible = false


## Follow the crown. smoke 0..1 is how much it gives off now, clock the seconds
## smoke is born on.
func advance(crown: Vector3, smoke: float, eager: float, clock: float, wind: Vector3, dt: float) -> void:
	if _wind == Vector3.INF or crown.distance_squared_to(_crown) > 900.0:
		fill(crown, smoke, clock, wind)  # new, or moved by a loaded game
	_crown = crown
	_wind = _wind.lerp(wind, 1.0 - exp(-dt / CALM))
	if clock - _knots[1].w >= EVERY:
		for i in range(KNOTS - 1, 1, -1):
			_knots[i] = _knots[i - 1]
			_carry[i] = _carry[i - 1]
		_knots[1] = Vector4(crown.x, crown.y, crown.z, clock)
		_carry[1] = smoke
		_enclose(crown, clock)
	_knots[0] = Vector4(crown.x, crown.y, crown.z, clock)
	_carry[0] = smoke
	if smoke > 0.0:
		visible = true
	if not visible:
		return
	_material.set_shader_parameter(&"knots", _knots)
	_material.set_shader_parameter(&"carry", _carry)
	_material.set_shader_parameter(&"clock", clock)
	_material.set_shader_parameter(&"wind", _wind * drift + Vector3.UP * lift)
	_material.set_shader_parameter(&"push", lerpf(3.6, 7.0, eager))


## Forget the past: the next step finds a trail that has been there all the time.
func restart() -> void:
	_wind = Vector3.INF


## The trail as it hangs there when the crown has smoked like this for a while.
func fill(crown: Vector3, smoke: float, clock: float, wind: Vector3) -> void:
	_wind = wind
	for i in KNOTS:
		_knots[i] = Vector4(crown.x, crown.y, crown.z, clock - i * EVERY)
		_carry[i] = smoke
	_enclose(crown, clock)


func _enclose(crown: Vector3, clock: float) -> void:
	var some := 0.0
	var box := AABB(crown, Vector3.ZERO)
	for i in KNOTS:
		some = maxf(some, _carry[i])
		var knot := _knots[i]
		box = box.expand(Vector3(knot.x, knot.y, knot.z) + (_wind * drift + Vector3.UP * lift) * (clock - knot.w))
	custom_aabb = box.grow(28.0)
	visible = some > 0.0
