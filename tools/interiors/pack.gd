extends SceneTree
## Turns what pack.py wrote into resources, several in one go. Arrays stay squeezed as they are, see InteriorStore:
##   godot --headless --path . -s res://tools/interiors/pack.gd -- <name> <name> ...


func _initialize() -> void:
	var ok := true
	for name in OS.get_cmdline_user_args():
		ok = _pack(ProjectSettings.globalize_path("res://tools/world/_cache/in_%s.pack" % name)) and ok
	quit(0 if ok else 1)


func _pack(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_buffer(4).get_string_from_ascii() != "HGWP":
		printerr("PACK cannot read ", path)
		return false
	var size := file.get_32()
	var header: Dictionary = JSON.parse_string(file.get_buffer(size).get_string_from_utf8())
	var base := file.get_position()
	var out := WorldTables.new()
	var meta: Dictionary = header["meta"]
	for key: String in meta:
		if key != "target" and key != "steps":
			out.data[key] = meta[key]
	var zipped := {}
	for key: String in header["arrays"]:
		var info: Dictionary = header["arrays"][key]
		file.seek(base + int(info["offset"]))
		zipped[key] = [int(info["raw"]), file.get_buffer(int(info["size"]))]
	out.data["zipped"] = zipped
	var target := str(meta["target"])
	var error := ResourceSaver.save(out, target, ResourceSaver.FLAG_COMPRESS)
	print("PACK %s %s %.2f MB" % [target, error_string(error), FileAccess.get_file_as_bytes(target).size() / 1e6])
	return error == OK
