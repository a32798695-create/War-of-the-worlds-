extends TestCase
## What phone chips can take, checked in the text of every shader of the game.

## Slots a shader may hand from the vertex to the pixel stage. The engine uses 15
## itself and phone chips have 28 to 32. A varying takes a whole slot however small
## it is, a matrix one per column.
const MAX_SLOTS := 12
## Reading the finished picture or its depth makes a phone copy all of it. Only the
## two higher presets may do that, with shaders named *_high.gdshader.
const COPIES: Array[String] = ["hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]
## Shaders that do not follow this yet. The list may only get shorter.
const NOT_YET: Array[String] = [
	"res://shaders/world/water.gdshader", "res://shaders/world/smoke.gdshader",
	"res://shaders/weather/dust_puff.gdshader", "res://shaders/weather/valley_mist.gdshader",
	"res://shaders/weather/rain_sheet.gdshader", "res://shaders/weather/glow.gdshader",
]

var _include := RegEx.create_from_string("#include\\s+\"([^\"]+)\"")
var _comment := RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
var _varying := RegEx.create_from_string("varying\\s+(?:(?:flat|smooth|lowp|mediump|highp)\\s+)*(\\w+)\\s+\\w+\\s*(?:\\[(\\d+)\\])?\\s*;")


func _all(folder: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gdshader"):
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		found.append_array(_all(folder.path_join(inner)))
	return found


func _text(path: String, seen: Dictionary[String, bool] = {}) -> String:
	if seen.has(path):
		return ""
	seen[path] = true
	var code := _comment.sub(FileAccess.get_file_as_string(path), "", true)
	for match_ in _include.search_all(code):
		code = code.replace(match_.get_string(0), _text(match_.get_string(1), seen))
	return code


func _slots(code: String) -> int:
	var slots := 0
	for match_ in _varying.search_all(code):
		var each: int = {"mat2": 2, "mat3": 3, "mat4": 4}.get(match_.get_string(1), 1)
		slots += each * maxi(1, match_.get_string(2).to_int())
	return slots


func _game_shaders() -> PackedStringArray:
	return _all("res://shaders") + _all("res://scenes") + _all("res://materials") + _all("res://effects")


func test_every_shader_fits_through_a_phone() -> void:
	var paths := _game_shaders()
	check(paths.size() > 10, "found the shaders (%d)" % paths.size())
	for path in paths:
		var slots := _slots(_text(path))
		check(slots <= MAX_SLOTS, "%s hands over %d slots, at most %d" % [path, slots, MAX_SLOTS])


func test_only_the_higher_presets_copy_the_picture() -> void:
	for path in _game_shaders():
		var code := _text(path)
		var copies := COPIES.any(func(hint: String) -> bool: return code.contains(hint))
		if path in NOT_YET:
			check(copies, "%s follows the rule now: take it off the list" % path)
		else:
			check(not copies or path.ends_with("_high.gdshader"), "%s reads the picture or its depth on every phone" % path)
	for path in NOT_YET:
		check(FileAccess.file_exists(path), "%s is gone: take it off the list" % path)
