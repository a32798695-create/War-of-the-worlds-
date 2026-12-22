extends Node
## Loads every script, shader, scene and resource and reports what is broken.

const SKIP: PackedStringArray = ["res://.godot", "res://tools", "res://docs", "res://export", "res://build"]
const TYPES: PackedStringArray = ["gd", "gdshader", "tscn", "scn", "tres", "res"]

var _bad := 0
var _count := 0


func _ready() -> void:
	_walk("res://")
	print("CHECK %d files, %d broken" % [_count, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _walk(folder: String) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		var path := folder.path_join(sub)
		if not SKIP.has(path) and not FileAccess.file_exists(path.path_join(".gdignore")):
			_walk(path)
	for file: String in DirAccess.get_files_at(folder):
		if not TYPES.has(file.get_extension()):
			continue
		_count += 1
		var path := folder.path_join(file)
		var resource := load(path)
		var ok := resource != null
		if ok and resource is GDScript:
			ok = (resource as GDScript).can_instantiate() or (resource as GDScript).is_abstract()
		elif ok and resource is PackedScene:
			ok = (resource as PackedScene).can_instantiate()
		if not ok:
			_bad += 1
			print("BROKEN  ", path)
