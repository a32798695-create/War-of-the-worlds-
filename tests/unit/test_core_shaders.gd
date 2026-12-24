extends TestCase
## What phone chips can take, checked in the text of every shader of the game.

## Slots a shader may hand from the vertex to the pixel stage. The engine uses 15
## itself and phone chips have 28 to 32. A varying takes a whole slot however small
## it is, a matrix one per column.
const MAX_SLOTS := 12
## Reading the finished picture or its depth makes a phone copy all of it. Only the
## two higher presets may do that, with shaders named *_high.gdshader.
const COPIES: Array[String] = ["hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]
## Words no shader may use, and why not.
const BANNED: Dictionary[String, String] = {
	"diffuse_burley": "is drawn without sunlight until its own program is compiled, use diffuse_lambert",
	"ALPHA_ANTIALIASING_EDGE": "makes the engine break the rules of Vulkan, use COVER() of coverage.gdshaderinc",
	"alpha_to_coverage_and_one": "needs something many phones lack, use CUT() or COVER()",
}
## What a phone must not work out in 16 bits (mediump, lowp): places, sizes in texels, times and random numbers.
const EXACT: Array[String] = ["VERTEX", "MODEL_MATRIX", "INV_VIEW_MATRIX", "FRAGCOORD", "textureSize", "TIME", "dFdx", "dFdy", "fwidth",
	"floor(", "fract(", "sin(", "hash", "noise("]
## The only shaders that may hand their edges to the samples of a pixel. Whatever stands behind
## these is solid and already drawn; between leaves the same thing leaves a rim of sky.
const SOFT: Array[String] = ["civ_hair.gdshader", "spray.gdshader"]

var _include := RegEx.create_from_string("#include\\s+\"([^\"]+)\"")
var _comment := RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
var _short := RegEx.create_from_string("[^;{}]*\\b(?:mediump|lowp)\\b[^;{}]*;")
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
		check(not copies or path.ends_with("_high.gdshader"), "%s reads the picture or its depth on every phone" % path)


func test_no_shader_uses_what_phones_may_get_wrong() -> void:
	for path in _game_shaders():
		var code := _text(path)
		for word in BANNED:
			check(not code.contains(word), "%s: %s %s" % [path, word, BANNED[word]])


func test_only_hair_has_soft_edges() -> void:
	for path in _game_shaders():
		var soft := _text(path).contains("alpha_to_coverage;") or _text(path).contains("alpha_to_coverage,")
		check(not soft or path.get_file() in SOFT, "%s mixes its edges with what is behind them, use CUT()" % path)


## A computer ignores the words mediump and lowp and calculates exactly, so this fault never shows here: on a
## phone the people caught by the beam stood there as grey cut-outs instead of breaking up.
func test_short_numbers_are_for_colours_and_directions() -> void:
	for path in _game_shaders():
		for match_ in _short.search_all(_text(path)):
			var line := match_.get_string(0).strip_edges()
			for word in EXACT:
				check(not line.contains(word), "%s: too few figures on a phone: %s" % [path, line])
			check(not (line.contains("varying") and line.contains("mediump")),
				"%s: hand it over as a lowp colour or in full: %s" % [path, line])
