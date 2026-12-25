class_name CrowdRenderer
extends Node3D
## Draws everybody who is not an avatar: three figures of falling detail, each one draw call, and one more for
## the shadows. Ten times a second it sorts who is where; in between the shader moves them on its own.

const INTERVAL := 0.1
const FLOATS := CrowdState.REC
const EVERYWHERE := AABB(Vector3(-5000.0, -600.0, -5000.0), Vector3(10000.0, 2000.0, 10000.0))
const SHADER := preload("res://shaders/humans/crowd.gdshader")

var crowd: CrowdFear
var tuning: CrowdTuning
## People drawn as avatars this time are left out here.
var avatars: CrowdAvatars
## Steps to the side, so that people do not walk through each other.
var aside: CrowdAside
var drawn := 0
var materials: Array[ShaderMaterial] = []

var _layers: Array[MultiMeshInstance3D] = []
var _shadows: MultiMeshInstance3D
var _wait := 0.0
var _scale := 1.0
var _with_shadows := true


func setup(cast: CivCast, sim: CrowdFear, looks: CrowdLooks, numbers: CrowdTuning) -> void:
	crowd = sim
	tuning = numbers
	aside = CrowdAside.new(sim)
	avatars.aside = aside
	var shapes := ImageTexture.create_from_image(cast.shapes)
	var motion := ImageTexture.create_from_image(cast.motion)
	var table := PackedVector4Array(cast.clip_table)
	table.resize(CrowdState.CLIP_STRIDE)
	for level in 4:
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"people_shapes", shapes)
		material.set_shader_parameter(&"people_motion", motion)
		material.set_shader_parameter(&"people_traits", looks.traits)
		material.set_shader_parameter(&"people_palette", looks.palette)
		material.set_shader_parameter(&"clip_table", table)
		material.set_shader_parameter(&"smooth_frames", level < 2)
		materials.append(material)
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.use_colors = true
		node.multimesh.use_custom_data = true
		node.multimesh.mesh = cast.figures[mini(level, 2)]
		node.material_override = material
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		# The records are no transforms, so the engine cannot know where the people are.
		node.multimesh.custom_aabb = EVERYWHERE
		node.custom_aabb = EVERYWHERE
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		if level < 3:
			_layers.append(node)
			if level == 2:
				# So few triangles cut across the roundings; a little more body makes up for it.
				material.set_shader_parameter(&"thinner", -0.010)
		else:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			material.set_shader_parameter(&"thinner", 0.022)
			_shadows = node
	apply_settings()


func apply_settings() -> void:
	_scale = float(Settings.gfx(&"crowd")) / 0.7
	var limits := [_limit(tuning.near_limit), _limit(tuning.middle_limit), _limit(tuning.far_limit)]
	for level in 3:
		_layers[level].multimesh.instance_count = 0
		_layers[level].multimesh.instance_count = limits[level]
		_layers[level].multimesh.visible_instance_count = 0
	_shadows.multimesh.instance_count = 0
	_shadows.multimesh.instance_count = limits[0] + limits[1]
	_shadows.multimesh.visible_instance_count = 0
	_with_shadows = int(Settings.gfx(&"shadows")) > 0
	_wait = 0.0


func _limit(number: int) -> int:
	return maxi(int(number * _scale), 8)


## Call every picture.
func update(delta: float, camera: Camera3D) -> void:
	for material in materials:
		material.set_shader_parameter(&"crowd_time", crowd.now)
	_wait -= delta
	if _wait > 0.0 or camera == null:
		return
	_wait = INTERVAL
	_sort(camera)


func _sort(camera: Camera3D) -> void:
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var flat := Vector2(ahead.x, ahead.z)
	var steep := flat.length()
	flat = flat / maxf(steep, 0.001)
	var size := camera.get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(camera.fov) * 0.5) * size.x / maxf(size.y, 1.0)) + 0.42
	var narrow := -1.0 if steep < 0.35 else cos(minf(half, PI))
	# Binoculars bring people nearer.
	var zoom := tan(deg_to_rad(37.5)) / tan(deg_to_rad(camera.fov) * 0.5)
	var reach := tuning.far_until * zoom * lerpf(0.75, 1.0, minf(_scale, 1.0))
	var near := tuning.near_until * zoom
	var middle := tuning.middle_until * zoom
	var record := crowd.record
	var head := crowd.cell_head
	var next := crowd.cell_next
	var mode := crowd.mode
	var room := crowd.room
	var close := PackedInt64Array()
	var far_buffer := PackedFloat32Array()
	var far_room := _layers[2].multimesh.instance_count
	var far_count := 0
	for cell in CrowdState.cells_in(eye.x, eye.z, minf(reach, 900.0)):
		var i := head[cell]
		if i < 0:
			continue
		@warning_ignore("integer_division")
		var cx := (cell / CrowdState.SIDE + 0.5) * CrowdState.CELL + CrowdState.ORIGIN - eye.x
		var cz := (cell % CrowdState.SIDE + 0.5) * CrowdState.CELL + CrowdState.ORIGIN - eye.z
		var away := sqrt(cx * cx + cz * cz)
		if away > 60.0 and (cx * flat.x + cz * flat.y + 30.0) / away < narrow:
			continue
		while i >= 0:
			if mode[i] > CrowdState.Mode.INSIDE or room[i] == 1:
				var k := i * FLOATS
				var dx := 0.5 * (record[k] + record[k + 4]) - eye.x
				var dz := 0.5 * (record[k + 2] + record[k + 6]) - eye.z
				var d := sqrt(dx * dx + dz * dz)
				if d < middle:
					close.append(int(d * 1000.0) << 13 | i)
				elif d < reach and far_count < far_room and (dx * flat.x + dz * flat.y + 6.0) / d > narrow:
					far_buffer.append_array(record.slice(k, k + FLOATS))
					far_count += 1
			i = next[i]
	close.sort()
	aside.update(close, middle * 0.5, INTERVAL)
	avatars.choose(close, near)
	var near_buffer := PackedFloat32Array()
	var middle_buffer := PackedFloat32Array()
	var shadow_buffer := PackedFloat32Array()
	var near_room := _layers[0].multimesh.instance_count
	var middle_room := _layers[1].multimesh.instance_count
	var shadow_room := _shadows.multimesh.instance_count
	var near_count := 0
	var middle_count := 0
	var shadow_count := 0
	for key in close:
		var i := key & 8191
		var d := (key >> 13) * 0.001
		if avatars.shows(i):
			continue
		var k := i * FLOATS
		var row := record.slice(k, k + FLOATS)
		var beside := aside.of(i)
		if beside != Vector2.ZERO:
			row[0] += beside.x
			row[2] += beside.y
			row[4] += beside.x
			row[6] += beside.y
		if _with_shadows and d < tuning.shadow_until and shadow_count < shadow_room:
			shadow_buffer.append_array(row)
			shadow_count += 1
		var dx := record[k] - eye.x
		var dz := record[k + 2] - eye.z
		if d > 8.0 and (dx * flat.x + dz * flat.y + 5.0) / d < narrow:
			continue
		if d < near and near_count < near_room:
			near_buffer.append_array(row)
			near_count += 1
		elif middle_count < middle_room:
			middle_buffer.append_array(row)
			middle_count += 1
		elif far_count < far_room:
			far_buffer.append_array(row)
			far_count += 1
	_send(_layers[0], near_buffer, near_count)
	_send(_layers[1], middle_buffer, middle_count)
	_send(_layers[2], far_buffer, far_count)
	_send(_shadows, shadow_buffer, shadow_count)
	drawn = near_count + middle_count + far_count


func _send(node: MultiMeshInstance3D, buffer: PackedFloat32Array, count: int) -> void:
	node.multimesh.visible_instance_count = count
	node.visible = count > 0
	if count == 0:
		return
	buffer.resize(node.multimesh.instance_count * FLOATS)
	node.multimesh.buffer = buffer
