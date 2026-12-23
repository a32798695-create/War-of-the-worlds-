extends SceneTree
## Turns the packs written by the Python pipeline into Godot resources:
##   godot --headless --path . -s res://tools/world/pack.gd -- tables tables
##   godot --headless --path . -s res://tools/world/pack.gd -- meshes <name>
##   godot --headless --path . -s res://tools/world/pack.gd -- parts <name>

var _file: FileAccess
var _header: Dictionary
var _base := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ok := _open(ProjectSettings.globalize_path("res://tools/world/_cache/%s.pack" % args[1]))
	if ok:
		if args[0] == "tables":
			_tables()
		elif args[0] == "parts":
			_parts()
		else:
			_meshes()
	quit(0 if ok else 1)


func _open(path: String) -> bool:
	_file = FileAccess.open(path, FileAccess.READ)
	if _file == null or _file.get_buffer(4).get_string_from_ascii() != "HGWP":
		printerr("PACK cannot read ", path)
		return false
	var size := _file.get_32()
	_header = JSON.parse_string(_file.get_buffer(size).get_string_from_utf8())
	_base = _file.get_position()
	return true


func _read(entry: String) -> Variant:
	var info: Dictionary = _header["arrays"][entry]
	if int(info["raw"]) == 0:
		return PackedByteArray()
	_file.seek(_base + int(info["offset"]))
	var raw := _file.get_buffer(int(info["size"])).decompress(int(info["raw"]), FileAccess.COMPRESSION_ZSTD)
	match str(info["dtype"]):
		"float32":
			return raw.to_float32_array()
		"int32":
			return raw.to_int32_array()
	return raw


func _tables() -> void:
	var out := WorldTables.new()
	var meta: Dictionary = _header["meta"]
	for key: String in meta:
		out.data[key] = meta[key]
	for key: String in _header["arrays"]:
		out.data[key] = _read(key)
	var path := str(meta.get("target", "res://resources/world/valley_tables.res"))
	var error := ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	print("PACK %s %s %.2f MB" % [path, error_string(error), FileAccess.get_file_as_bytes(path).size() / 1e6])


## Loose arrays per model and level: "name/level/array".
func _parts() -> void:
	var out := WorldTables.new()
	for key: String in _header["arrays"]:
		var path := key.split("/")
		var raw: Variant = _read(key)
		match path[2]:
			"pos", "nrm":
				raw = (raw as PackedFloat32Array).to_byte_array().to_vector3_array()
			"uv", "uv2":
				raw = (raw as PackedFloat32Array).to_byte_array().to_vector2_array()
			"tint":
				raw = (raw as PackedByteArray).to_int32_array()
		var model: Dictionary = out.data.get_or_add(path[0], {})
		(model.get_or_add(path[1], {}) as Dictionary)[path[2]] = raw
	# Each model apart, so the game only opens those it is building with.
	var packed := {}
	var sizes := {}
	for name: String in out.data:
		var bytes := var_to_bytes(out.data[name])
		packed[name] = bytes.compress(FileAccess.COMPRESSION_ZSTD)
		sizes[name] = bytes.size()
	out.data = {"packed": packed, "sizes": sizes}
	var target := str(_header["meta"]["target"])
	var error := ResourceSaver.save(out, target, ResourceSaver.FLAG_COMPRESS)
	print("PACK %s %s %d models %.2f MB" % [target, error_string(error), packed.size(), FileAccess.get_file_as_bytes(target).size() / 1e6])


func _meshes() -> void:
	var meta: Dictionary = _header["meta"]
	var pool := {}
	for key: String in _header["arrays"]:
		pool[key] = _read(key)
	var library := WorldMeshLibrary.new()
	var store := WorldMeshStore.new()
	var packed := bool(meta.get("store", false))
	var vertices := 0
	var triangles := 0
	for item: Array in meta["meshes"]:
		var mesh := ArrayMesh.new()
		for s: Dictionary in item[1]:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = _vec3(pool["pos"], s["pos"])
			if s.has("nrm"):
				arrays[Mesh.ARRAY_NORMAL] = _vec3(pool["nrm"], s["nrm"])
			if s.has("uv"):
				arrays[Mesh.ARRAY_TEX_UV] = _vec2(pool["uv"], s["uv"])
			if s.has("uv2"):
				arrays[Mesh.ARRAY_TEX_UV2] = _vec2(pool["uv2"], s["uv2"])
			if s.has("col"):
				arrays[Mesh.ARRAY_COLOR] = _colors(pool["col"], s["col"])
			arrays[Mesh.ARRAY_INDEX] = (pool["idx"] as PackedInt32Array).slice(int(s["idx"][0]), int(s["idx"][0]) + int(s["idx"][1]))
			var lods := {}
			for l: Array in s["lods"]:
				lods[float(l[0])] = (pool["idx"] as PackedInt32Array).slice(int(l[1]), int(l[1]) + int(l[2]))
			var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if meta["compress"] else 0
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, flags)
			mesh.surface_set_name(mesh.get_surface_count() - 1, str(int(s["m"])))
			vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var key: Variant = int(item[0]) if item[0] is float else StringName(str(item[0]))
		if packed:
			store.put(key, mesh)
		else:
			library.meshes[key] = mesh
	var path := str(meta["target"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var error := ResourceSaver.save(store if packed else library, path, ResourceSaver.FLAG_COMPRESS)
	print("PACK %s %s  %d meshes %d vertices %d triangles %.2f MB" % [path, error_string(error), maxi(library.meshes.size(), store.blobs.size()), vertices, triangles, FileAccess.get_file_as_bytes(path).size() / 1e6])


func _vec3(pool: PackedFloat32Array, span: Array) -> PackedVector3Array:
	var part := pool.slice(int(span[0]), int(span[0]) + int(span[1]))
	return _as_type(part.to_byte_array(), 3)


func _vec2(pool: PackedFloat32Array, span: Array) -> PackedVector2Array:
	var part := pool.slice(int(span[0]), int(span[0]) + int(span[1]))
	return _as_type(part.to_byte_array(), 2)


func _as_type(bytes: PackedByteArray, width: int) -> Variant:
	return bytes.to_vector3_array() if width == 3 else bytes.to_vector2_array()


func _colors(pool: PackedByteArray, span: Array) -> PackedColorArray:
	var out := PackedColorArray()
	var count := int(span[1]) / 4
	out.resize(count)
	var at := int(span[0])
	for i in count:
		out[i] = Color8(pool[at], pool[at + 1], pool[at + 2], pool[at + 3])
		at += 4
	return out
