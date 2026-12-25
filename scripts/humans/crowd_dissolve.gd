class_name CrowdDissolve
extends Node3D
## The end of somebody the weapon has reached: the figure breaks up into specks of blue-white light that rise
## and fade. A handful of slots that are used in turn; nothing is drawn while nobody is taken.

const FIGURES := 16
const LASTS := 4.2
const FIGURE_SHADER := preload("res://shaders/humans/crowd_taken.gdshader")
const MOTES_SHADER := preload("res://shaders/humans/motes.gdshader")

var _crowd: CrowdFear
var _figures := MultiMeshInstance3D.new()
var _motes := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _rows := PackedFloat32Array()
var _next := 0
var _last := -100.0


func setup(cast: CivCast, crowd: CrowdFear, like: ShaderMaterial) -> void:
	_crowd = crowd
	var figure := ShaderMaterial.new()
	figure.shader = FIGURE_SHADER
	for key: StringName in [&"people_shapes", &"people_motion", &"people_traits", &"people_palette", &"clip_table"]:
		figure.set_shader_parameter(key, like.get_shader_parameter(key))
	_rows.resize(FIGURES * CrowdState.REC)
	_add(_figures, cast.figures[0], figure, true)
	var glitter := ShaderMaterial.new()
	glitter.shader = MOTES_SHADER
	_add(_motes, _specks(int(18.0 + 30.0 * float(Settings.gfx(&"particles")))), glitter, false)
	_light.light_color = Color(0.62, 0.82, 1.0)
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.visible = false
	_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_light)


func _add(node: MultiMeshInstance3D, mesh: Mesh, material: ShaderMaterial, colors: bool) -> void:
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = colors
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = FIGURES
	node.multimesh.custom_aabb = CrowdRenderer.EVERYWHERE
	node.custom_aabb = CrowdRenderer.EVERYWHERE
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.layers = 2
	node.visible = false
	add_child(node)


## Little squares that know their number.
static func _specks(number: int) -> ArrayMesh:
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var numbers := PackedVector2Array()
	var tris := PackedInt32Array()
	for n in number:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			places.append(Vector3(corner.x, corner.y, 0.0))
			corners.append(corner)
			numbers.append(Vector2(n, 0.0))
		for k: int in [0, 1, 2, 0, 2, 3]:
			tris.append(n * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = numbers
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Call before the person is taken out of the crowd.
func take(i: int, height: float) -> void:
	var at := _crowd.where(i)
	var start := _crowd.now + randf() * 0.22
	_crowd.stay(i, _crowd.yaw_of(i), _crowd.clip_flinch)
	var row := _crowd.record.slice(i * CrowdState.REC, (i + 1) * CrowdState.REC)
	row[CrowdState.REC - 1] = start
	for k in CrowdState.REC:
		_rows[_next * CrowdState.REC + k] = row[k]
	_figures.multimesh.buffer = _rows
	_figures.visible = true
	glitter(at, height, start)


## Only the specks and their light, for somebody whose figure is not the crowd's.
func glitter(at: Vector3, height: float, start := _crowd.now) -> void:
	_motes.multimesh.set_instance_transform(_next, Transform3D(Basis.IDENTITY, at))
	_motes.multimesh.set_instance_custom_data(_next, Color(start, randf(), 1.72 * height, 0.0))
	_next = (_next + 1) % FIGURES
	_last = _crowd.now
	_motes.visible = true
	_light.global_position = at + Vector3(0.0, 1.3, 0.0)


## Call every picture.
func update() -> void:
	if not _motes.visible:
		return
	var since := _crowd.now - _last
	if since > LASTS:
		_motes.visible = false
		_figures.visible = false
		_light.visible = false
		_rows.fill(0.0)
		return
	(_figures.material_override as ShaderMaterial).set_shader_parameter(&"crowd_time", _crowd.now)
	(_motes.material_override as ShaderMaterial).set_shader_parameter(&"crowd_time", _crowd.now)
	_light.light_energy = 2.4 * smoothstep(0.0, 0.15, since) * (1.0 - smoothstep(0.35, 1.1, since))
	_light.visible = _light.light_energy > 0.01 and float(Settings.gfx(&"particles")) > 0.5
