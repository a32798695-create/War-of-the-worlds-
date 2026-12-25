class_name InteriorLibrary
extends RefCounted
## What all houses share: pieces of furniture, finishes, pictures, shells with open doorways. Fetched in the
## background when the first house comes near and let go when none has been near for a while.

const FOLDER := "res://resources/interiors/"
const SHARED: Dictionary[String, String] = {
	"pieces": FOLDER + "pieces.res",
	"finishes": FOLDER + "finishes.res",
	"shells": "res://models/interiors/shells.res",
	"things": "res://shaders/interiors/interior_things.gdshader",
	"walls": "res://shaders/interiors/interior_walls.gdshader",
	"glass": "res://shaders/interiors/interior_glass.gdshader",
	"reliefs": "res://textures/interiors/interior_relief%s.webp",
	"pictures": "res://textures/interiors/interior_albedo%s.webp",
}

var _asked: Dictionary[String, bool] = {}
var _here: Dictionary[String, Resource] = {}
var _layouts: Dictionary[String, int] = {}


## How many layouts of a house model there are.
func layouts_of(model: String) -> int:
	if not _layouts.has(model):
		var count := 0
		while ResourceLoader.exists(FOLDER + "%s_%d.res" % [model, count]):
			count += 1
		_layouts[model] = count
	return _layouts[model]


## True once everything shared is in memory; asks for it otherwise.
func is_ready() -> bool:
	var all := true
	for key in SHARED:
		all = fetch(_path(key)) != null and all
	return all


func shared(key: String) -> Resource:
	return _here.get(_path(key))


func plan_path(model: String, layout: int) -> String:
	return FOLDER + "%s_%d.res" % [model, layout]


## The resource, or null while it is still on its way.
func fetch(path: String) -> Resource:
	if _here.has(path):
		return _here[path]
	if not _asked.has(path):
		_asked[path] = ResourceLoader.load_threaded_request(path) == OK
	elif _asked[path] and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		_here[path] = ResourceLoader.load_threaded_get(path)
		_asked.erase(path)
		return _here[path]
	return null


func forget(path: String) -> void:
	_here.erase(path)


## Nobody lives near: give the memory back.
func let_go() -> void:
	if _asked.is_empty():
		_here.clear()


func is_empty() -> bool:
	return _here.is_empty() and _asked.is_empty()


## Colours, pictures and roughness of all finishes for one house: its style and its own choices in it.
func dress(style: String, seed_: int) -> PackedVector4Array:
	var data := (shared("finishes") as WorldTables).data
	var rows: PackedFloat32Array = (data["fixed"] as PackedFloat32Array).duplicate()
	var choices: PackedFloat32Array = data["style_" + style]
	var index: Array = data["styles"][style]
	var slots: Array = data["slots"]
	var random := RandomNumberGenerator.new()
	random.seed = seed_ * 7919 + 13
	for i in slots.size():
		var pick := int(index[i][0]) + random.randi() % int(index[i][1])
		for k in 16:
			rows[int(slots[i]) * 16 + k] = choices[pick * 16 + k]
	var out := PackedVector4Array()
	out.resize(512)
	for i in 512:
		out[i] = Vector4(rows[i * 4], rows[i * 4 + 1], rows[i * 4 + 2], rows[i * 4 + 3])
	return out


func styles() -> Array:
	return ((shared("finishes") as WorldTables).data["styles"] as Dictionary).keys()


func _path(key: String) -> String:
	var path := SHARED[key]
	if not path.contains("%s"):
		return path
	# Relief needs less than colour does: half the size is enough for every screen.
	return path % ("" if key == "pictures" and int(Settings.get_value(&"graphics", &"render_lines")) > 600 else "_half")
