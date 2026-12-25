extends SceneTree
## Makes the Godot resources of the people from tools/humans/_cache/people.bin (see build_people.py):
##   tools/common/heavy.sh "$GODOT" --headless --path . -s tools/humans/build_resources.gd

const SOURCE := "res://tools/humans/_cache/people.bin"
const TARGET := "res://models/humans/people.res"
const LIBRARY := "res://animations/humans/people.res"
const FITS := {"w": 1, "m": 2, "mw": 3}

var _head: Dictionary
var _info: Dictionary
var _file: FileAccess
var _base := 0


func _initialize() -> void:
	if not _open(SOURCE):
		push_error("run build_people.py export first")
		quit(1)
		return
	var out := CivCast.new()
	_fill_people(out)
	_fill_crowd(out)
	out.library = _make_library()
	var code := ResourceSaver.save(out.library, LIBRARY, ResourceSaver.FLAG_COMPRESS)
	out.library.take_over_path(LIBRARY)
	code = maxi(code, ResourceSaver.save(out, TARGET, ResourceSaver.FLAG_COMPRESS))
	print("people.res %d KB, animations %d KB" % [FileAccess.get_file_as_bytes(TARGET).size() / 1024, FileAccess.get_file_as_bytes(LIBRARY).size() / 1024])
	quit(code)


func _open(path: String) -> bool:
	_file = FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return false
	var size := _file.get_64()
	var top: Dictionary = JSON.parse_string(_file.get_buffer(size).get_string_from_utf8())
	_head = top.arrays
	_info = top.info
	_base = 8 + size
	return true


func _bytes(key: String) -> PackedByteArray:
	var at: Array = _head[key]
	_file.seek(_base + int(at[0]))
	return _file.get_buffer(int(at[1]))


func _floats(key: String) -> PackedFloat32Array:
	return _bytes(key).to_float32_array()


func _vectors(key: String) -> PackedVector3Array:
	return _bytes(key).to_vector3_array()


func _fill_people(out: CivCast) -> void:
	out.bone_names = PackedStringArray(_info.bones)
	for parent: float in _info.parents:
		out.bone_parents.append(int(parent))
	out.bone_offsets = _vectors("offsets")
	out.eye = Vector3(_info.eye[0], _info.eye[1], _info.eye[2])
	for i in (_info.bodies as Array).size():
		var spec: Dictionary = _info.bodies[i]
		out.body_names.append(spec.name)
		out.body_fits.append(FITS[spec.sit])
		out.body_work.append(spec.work)
		out.body_share.append(spec.share)
		out.body_colors.append(_colors(spec.colors))
		for level in CivCast.LEVELS:
			out.body_meshes.append(_mesh("body_%d_%d" % [i, level]))
		out.body_shades.append(_shade("shade_body_%d" % i))
	for i in (_info.heads as Array).size():
		var spec: Dictionary = _info.heads[i]
		out.head_names.append(spec.name)
		out.head_fits.append(FITS[spec.sit])
		out.head_work.append(spec.work)
		out.head_ages.append(spec.age)
		out.head_races.append(spec.race)
		out.head_colors.append(_colors(spec.colors))
		for level in CivCast.LEVELS:
			out.head_meshes.append(_mesh("head_%d_%d" % [i, level]))
			out.hair_meshes.append(_mesh("hair_%d_%d" % [i, level]) if int(_info.hair[i]) else null)
		out.head_shades.append(_shade("shade_head_%d" % i))


func _colors(table: Dictionary) -> Dictionary:
	var out := {}
	for zone: String in table:
		var list := PackedColorArray()
		for code: String in table[zone]:
			list.append(Color.html(code))
		out[zone] = list
	return out


func _mesh(key: String) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(key + "_pos")
	arrays[Mesh.ARRAY_NORMAL] = _vectors(key + "_nrm")
	arrays[Mesh.ARRAY_TANGENT] = _floats(key + "_tan")
	arrays[Mesh.ARRAY_TEX_UV] = _bytes(key + "_uv").to_vector2_array()
	arrays[Mesh.ARRAY_CUSTOM0] = _bytes(key + "_look")
	arrays[Mesh.ARRAY_CUSTOM1] = _bytes(key + "_move")
	arrays[Mesh.ARRAY_BONES] = _bytes(key + "_bones").to_int32_array()
	arrays[Mesh.ARRAY_WEIGHTS] = _floats(key + "_weights")
	arrays[Mesh.ARRAY_INDEX] = _bytes(key + "_tris").to_int32_array()
	var format := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	mesh.custom_aabb = AABB(Vector3(-1.2, -0.4, -1.2), Vector3(2.4, 2.9, 2.4))
	return mesh


## Plain low mesh that only throws the shadow.
func _shade(key: String) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(key + "_pos")
	arrays[Mesh.ARRAY_BONES] = _bytes(key + "_bones").to_int32_array()
	arrays[Mesh.ARRAY_WEIGHTS] = _floats(key + "_weights")
	arrays[Mesh.ARRAY_INDEX] = _bytes(key + "_tris").to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-1.2, -0.4, -1.2), Vector3(2.4, 2.9, 2.4))
	return mesh


func _fill_crowd(out: CivCast) -> void:
	var rows := (_info.bodies as Array).size() + (_info.heads as Array).size()
	out.shapes = Image.create_from_data(int(_info.points) * int(_info.texels), rows, false, Image.FORMAT_RGBAH, _bytes("shapes"))
	out.motion = Image.create_from_data(out.bone_names.size() * 3, int(_info.frames), false, Image.FORMAT_RGBAH, _bytes("motion"))
	for level in (_info.levels as Array).size():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		# x: first texel of the point, y: 1 on the head.
		arrays[Mesh.ARRAY_VERTEX] = _vectors("template_%d_points" % level)
		arrays[Mesh.ARRAY_INDEX] = _bytes("template_%d_tris" % level).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.2, 2.0))
		out.figures.append(mesh)
	for clip: Dictionary in _info.clips:
		out.clip_names.append(clip.name)
		out.clip_table.append(Vector4(clip.first, clip.frames, clip.seconds, clip.way))
		out.clip_hands.append(int(clip.hands))
		out.clip_loops.append(0 if clip.kind == "once" else 1)


## Cycles are stretched to one second each, so that blended steps stay in step.
func _make_library() -> AnimationLibrary:
	var library := AnimationLibrary.new()
	for clip: Dictionary in _info.clips:
		var key: String = "clip_" + clip.name
		var frames := int(clip.frames)
		var length: float = 1.0 if clip.kind == "cycle" else float(clip.seconds)
		var loops: bool = clip.kind != "once"
		var quats := _floats(key + "_quat")
		var places := _vectors(key + "_pelvis")
		var animation := Animation.new()
		animation.length = length
		animation.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		animation.step = length / frames
		var bones := out_bones()
		for b in bones.size():
			var track := animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track, NodePath("Skeleton3D:" + bones[b]))
			animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
			for f in frames + (1 if loops else 0):
				var k := (f % frames) * bones.size() * 4 + b * 4
				# The animation tree blends by logarithm: both signs of a turn are the same turn, but only one is short.
				var turn := Quaternion(quats[k], quats[k + 1], quats[k + 2], quats[k + 3]).normalized()
				animation.rotation_track_insert_key(track, length * f / frames, turn if turn.w >= 0.0 else -turn)
		var move := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(move, NodePath("Skeleton3D:" + bones[0]))
		for f in frames + (1 if loops else 0):
			animation.position_track_insert_key(move, length * f / frames, places[f % frames])
		library.add_animation(clip.name, animation)
	return library


func out_bones() -> PackedStringArray:
	return PackedStringArray(_info.bones)
