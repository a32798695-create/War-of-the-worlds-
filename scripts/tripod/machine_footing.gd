class_name MachineFooting
extends MeshInstance3D
## The dark where a foot meets the ground. Under a covered sky nothing casts a
## shadow, and a leg without any darkness below it seems to hang in the air. Three
## soft patches in one draw call that gather when a foot comes down.

const MATERIAL: ShaderMaterial = preload("res://materials/tripod/machine_footing.tres")
const SEGMENTS := 18
const RINGS: PackedFloat32Array = [0.42, 0.72, 1.0]
## Beyond this distance a patch is smaller than a few pixels.
const FARTHEST := 420.0
const PARAMETERS: Array[StringName] = [&"foot_a", &"foot_b", &"foot_c"]

static var _mesh: ArrayMesh

var _shown := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])


func _ready() -> void:
	if _mesh == null:
		_build()
	mesh = _mesh
	material_override = MATERIAL
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	layers = 1 << 3
	custom_aabb = AABB(Vector3(-75.0, -50.0, -75.0), Vector3(150.0, 100.0, 150.0))
	visible = false


## feet: the ankles of the pose on show; ankle: their height over the sole.
func follow(feet: Array[Transform3D], ankle: float, distance: float) -> void:
	visible = distance < FARTHEST
	if not visible:
		return
	for i in 3:
		var foot := feet[i]
		var sole := foot.origin - foot.basis.y * ankle
		var now := Vector4(sole.x, sole.y, sole.z, atan2(foot.basis.x.z, foot.basis.x.x))
		# Two of three feet stand most of the time.
		if now.is_equal_approx(_shown[i]):
			continue
		_shown[i] = now
		set_instance_shader_parameter(PARAMETERS[i], now)


## Discs of radius 1 around the origin; COLOR.r tells the feet apart.
static func _build() -> void:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for f in 3:
		var tag := Color(f * 0.5, 0.0, 0.0)
		var middle := points.size()
		points.append(Vector3.ZERO)
		colors.append(tag)
		for r in RINGS.size():
			for s in SEGMENTS:
				var a := TAU * s / SEGMENTS
				points.append(Vector3(cos(a), 0.0, sin(a)) * RINGS[r])
				colors.append(tag)
				var here := middle + 1 + r * SEGMENTS + s
				var next := middle + 1 + r * SEGMENTS + (s + 1) % SEGMENTS
				if r == 0:
					indices.append_array([middle, here, next])
				else:
					indices.append_array([here - SEGMENTS, here, next, here - SEGMENTS, next, next - SEGMENTS])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
