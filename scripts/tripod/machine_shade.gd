class_name MachineShade
extends MeshInstance3D
## The shadow of a machine beyond the reach of the shadow maps: its simplest
## level, all parts in one mesh, pressed onto the land along the light. One draw
## call shows from a hill two kilometres away where the machine stands.

const MATERIAL: ShaderMaterial = preload("res://materials/tripod/machine_shade.tres")
## The shadow fades out here, and long evening shadows are cut off.
const FARTHEST := 3200.0
const LONGEST := 400.0
## Height of the crown, metres.
const TALLEST := 55.0

static var _mesh: ArrayMesh
static var _skin: Skin
static var _strength := 0.0
static var _reach := 0.0
static var _begins := 0.0


## Join the simplest level of every part. The parts come with lists of bones of
## their own, so the joined mesh gets all lists one after the other.
func setup(skeleton_node: Skeleton3D, parts: Array[MeshInstance3D]) -> void:
	if _mesh == null:
		_join(parts)
	mesh = _mesh
	skin = _skin
	material_override = MATERIAL
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 1 << 3
	visible = false
	skeleton_node.add_child(self)
	skeleton = get_path_to(skeleton_node)


static func _join(parts: Array[MeshInstance3D]) -> void:
	var points := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	_skin = Skin.new()
	for part in parts:
		var from := part.mesh.surface_get_arrays(0)
		var first_point := points.size()
		var first_bind := _skin.get_bind_count()
		for b in part.skin.get_bind_count():
			_skin.add_named_bind(part.skin.get_bind_name(b), part.skin.get_bind_pose(b))
		points.append_array(from[Mesh.ARRAY_VERTEX])
		weights.append_array(from[Mesh.ARRAY_WEIGHTS])
		for bone: int in from[Mesh.ARRAY_BONES]:
			bones.append(first_bind + bone)
		for index: int in from[Mesh.ARRAY_INDEX]:
			indices.append(first_point + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Once per frame for all machines: what the light is like. sun may be null.
static func follow(sun: DirectionalLight3D, darkness: float, haze: float) -> void:
	_strength = 0.0
	if sun == null or not sun.visible or not sun.shadow_enabled:
		return
	var towards := sun.global_basis.z
	var direct := sun.light_energy * sun.light_color.get_luminance() * maxf(towards.y, 0.0)
	# What the sky alone gives, by day and by night, in the unit of the sun's energy.
	var sky := lerpf(0.32, 0.02, darkness)
	_strength = direct / (direct + sky) * smoothstep(0.09, 0.18, towards.y)
	if _strength < 0.04:
		_strength = 0.0
		return
	_reach = minf(TALLEST / towards.y, LONGEST) * Vector2(towards.x, towards.z).length()
	var ends := sun.directional_shadow_max_distance
	_begins = ends * sun.directional_shadow_fade_start
	MATERIAL.set_shader_parameter(&"to_light", towards)
	MATERIAL.set_shader_parameter(&"strength", _strength)
	MATERIAL.set_shader_parameter(&"takes_over", Vector2(_begins, ends))
	MATERIAL.set_shader_parameter(&"haze", haze)


## distance: from the eye to the machine.
func update(distance: float) -> void:
	visible = _strength > 0.0 and distance < FARTHEST and distance + _reach + 40.0 > _begins
	if visible:
		var side := _reach + 40.0
		custom_aabb = AABB(Vector3(-side, -60.0, -side), Vector3(side * 2.0, 130.0, side * 2.0))
