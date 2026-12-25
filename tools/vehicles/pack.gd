extends SceneTree
## Turns the packs of tools/vehicles/build.py into mesh libraries:
##   godot --headless --path . -s res://tools/vehicles/pack.gd -- vehicle_car_a
## Like tools/world/pack.gd, with four more bytes for every corner: how the sun gets in.

const KEYS: Dictionary[String, int] = {"pos": Mesh.ARRAY_VERTEX, "nrm": Mesh.ARRAY_NORMAL, "uv": Mesh.ARRAY_TEX_UV, "uv2": Mesh.ARRAY_TEX_UV2, "col": Mesh.ARRAY_COLOR, "cust": Mesh.ARRAY_CUSTOM0, "idx": Mesh.ARRAY_INDEX}

var _file: FileAccess
var _header: Dictionary
var _base := 0


func _initialize() -> void:
	_file = FileAccess.open(ProjectSettings.globalize_path("res://tools/world/_cache/%s.pack" % OS.get_cmdline_user_args()[0]), FileAccess.READ)
	if _file == null or _file.get_buffer(4).get_string_from_ascii() != "HGWP":
		printerr("PACK cannot be read")
		quit(1)
		return
	var size := _file.get_32()
	_header = JSON.parse_string(_file.get_buffer(size).get_string_from_utf8())
	_base = _file.get_position()
	var pool := {}
	for key: String in _header["arrays"]:
		pool[key] = _read(key)
	var meta: Dictionary = _header["meta"]
	var library := WorldMeshLibrary.new()
	for item: Array in meta["meshes"]:
		library.meshes[StringName(str(item[0]))] = _mesh(item[1], pool)
	var path := str(meta["target"])
	var error := ResourceSaver.save(library, path, ResourceSaver.FLAG_COMPRESS)
	print("PACK %s %s, %d meshes, %.2f MB" % [path, error_string(error), library.meshes.size(), FileAccess.get_file_as_bytes(path).size() / 1e6])
	quit(0 if error == OK else 1)


func _read(entry: String) -> Variant:
	var info: Dictionary = _header["arrays"][entry]
	_file.seek(_base + int(info["offset"]))
	var raw := _file.get_buffer(int(info["size"])).decompress(int(info["raw"]), FileAccess.COMPRESSION_ZSTD)
	match str(info["dtype"]):
		"float32":
			return raw.to_float32_array()
		"int32":
			return raw.to_int32_array()
	return raw


func _mesh(surfaces: Array, pool: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s: Dictionary in surfaces:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES as int
		for key: String in KEYS:
			if not s.has(key):
				continue
			var from := int(s[key][0])
			var to := from + int(s[key][1])
			match key:
				"pos", "nrm":
					arrays[KEYS[key]] = (pool[key] as PackedFloat32Array).slice(from, to).to_byte_array().to_vector3_array()
				"uv", "uv2":
					arrays[KEYS[key]] = (pool[key] as PackedFloat32Array).slice(from, to).to_byte_array().to_vector2_array()
				"col":
					arrays[KEYS[key]] = _colours((pool[key] as PackedByteArray).slice(from, to))
				"cust":
					arrays[KEYS[key]] = (pool[key] as PackedByteArray).slice(from, to)
					flags |= Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
				"idx":
					arrays[KEYS[key]] = (pool[key] as PackedInt32Array).slice(from, to)
		var lods := {}
		for l: Array in s["lods"]:
			lods[float(l[0])] = (pool["idx"] as PackedInt32Array).slice(int(l[1]), int(l[1]) + int(l[2]))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, flags)
	return mesh


func _colours(raw: PackedByteArray) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(raw.size() / 4)
	for i in out.size():
		out[i] = Color8(raw[i * 4], raw[i * 4 + 1], raw[i * 4 + 2], raw[i * 4 + 3])
	return out
