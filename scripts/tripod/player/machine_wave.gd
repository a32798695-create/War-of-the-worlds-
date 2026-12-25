class_name MachineWave
extends MeshInstance3D
## A ring that runs outwards over the ground: the light of a scan, or the shock of a stomp. One
## draw call; the mesh stays where it is and the shader lays it on the land.

const ROUND := 144
const ROWS := 5

static var _ring: ArrayMesh

## m/s of the front, metres it goes, and the length of its tail.
var speed := 160.0
var reach := 320.0
var tail := 46.0

var _front := 0.0
var _running := false


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _ring == null:
		_ring = _build()
	mesh = _ring
	visible = false


## Start at a point. The colour is light: above 1 it glows.
func run(at: Vector3, colour: Color, curtain := 9.0, ticks := 180.0) -> void:
	global_position = at
	custom_aabb = AABB(Vector3(-reach, -400.0, -reach), Vector3(reach * 2.0, 800.0, reach * 2.0))
	_front = 0.0
	_running = true
	visible = true
	var look := material_override as ShaderMaterial
	look.set_shader_parameter(&"shine", colour)
	look.set_shader_parameter(&"curtain", curtain)
	look.set_shader_parameter(&"ticks", ticks)
	look.set_shader_parameter(&"depth", tail)
	_show()


func is_running() -> bool:
	return _running


## Metres from the middle to the front.
func get_front() -> float:
	return _front


func _process(delta: float) -> void:
	if not _running:
		return
	_front += speed * delta
	if _front > reach + tail:
		_running = false
		visible = false
		return
	_show()


func _show() -> void:
	var look := material_override as ShaderMaterial
	look.set_shader_parameter(&"front", _front)
	look.set_shader_parameter(&"power", 1.0 - smoothstep(reach * 0.55, reach + tail, _front))


## The unit ring: rows from the tail to the front, and one more row that stands up at the front.
static func _build() -> ArrayMesh:
	var at := PackedVector3Array()
	var uv := PackedVector2Array()
	var up := PackedVector2Array()
	var index := PackedInt32Array()
	for row in ROWS + 1:
		var stands := row == ROWS
		for k in ROUND + 1:
			var a := TAU * k / ROUND
			at.append(Vector3(cos(a), 0.0, sin(a)))
			uv.append(Vector2(float(k) / ROUND, 1.0 if stands else float(row) / (ROWS - 1)))
			up.append(Vector2(0.0, 1.0 if stands else 0.0))
	for row in ROWS:
		for k in ROUND:
			var i := row * (ROUND + 1) + k
			index.append_array([i, i + 1, i + ROUND + 1, i + 1, i + ROUND + 2, i + ROUND + 1])
	var parts: Array = []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = at
	parts[Mesh.ARRAY_TEX_UV] = uv
	parts[Mesh.ARRAY_TEX_UV2] = up
	parts[Mesh.ARRAY_INDEX] = index
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return made
