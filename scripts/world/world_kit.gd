class_name WorldKit
extends RefCounted
## Model libraries: which model stands for which object of the tables, as a finished mesh
## for the few objects close by, and as loose arrays for merging into map cells.

const DIR := "res://models/world/kit/"
const LIBRARIES: Array[String] = ["homes", "shops", "farm", "industry", "ruins", "vehicles", "props", "country"]
const VARIANTS: Dictionary[String, Array] = {"car": ["car_a", "car_b", "car_c"]}
## Added to the name of a house: its ruin (tools/world/kit/fallen.py), only as loose arrays.
const FALLEN := "_fallen"
## Drawn by WorldSpans instead.
const RESIDENT: Array[String] = ["pylon"]

## Added to the name of a model: the same without its finest level.
const LIGHT := "_light"

var meshes: Dictionary[StringName, ArrayMesh] = {}
## On the lowest preset the models that have one are drawn as their lighter twin.
var light := false
var names: Array[String] = []
var building_kinds := 0
## Per object kind: names of its models; the seed of an object picks one.
var variants: Array[PackedStringArray] = []
var resident: Array[bool] = []
## Per object kind: radius of the circle around it.
var radius := PackedFloat32Array()
## Loose arrays kept open for the next cells; the others wait packed, a fifth of the size.
const OPEN := 48
var run_names: Array[String] = []
## True for hedges, which wear the foliage material and are not merged.
var run_leafy: Array[bool] = []
var run_height := PackedFloat32Array()

## Model -> packed arrays, and their size unpacked. The last one used is the last in _open.
var _packed: Dictionary = {}
var _sizes: Dictionary = {}
var _open: Dictionary[String, Dictionary] = {}
var _lock := Mutex.new()


## Worker thread.
func load_all(data: WorldData) -> void:
	for library in LIBRARIES:
		var source := load(DIR + library + ".res") as WorldMeshLibrary
		for key: Variant in source.meshes:
			meshes[StringName(str(key))] = source.meshes[key]
	var store := (ResourceLoader.load(DIR + "parts.res", "", ResourceLoader.CACHE_MODE_IGNORE) as WorldTables).data
	_packed = store["packed"]
	_sizes = store["sizes"]
	building_kinds = int(data.tables["building_kinds"])
	for entry: Variant in data.tables["object_names"]:
		var name := str(entry)
		names.append(name)
		var list := PackedStringArray()
		while meshes.has(StringName("%s_%d" % [name, list.size()])):
			list.append("%s_%d" % [name, list.size()])
		for variant: String in VARIANTS.get(name, [name] if list.is_empty() else []):
			if meshes.has(StringName(variant)):
				list.append(variant)
			else:
				push_warning("World kit has no model for '%s'" % variant)
		variants.append(list)
		resident.append(RESIDENT.has(name))
		var size := meshes[StringName(list[0])].get_aabb() if not list.is_empty() else AABB()
		radius.append(Vector2(maxf(absf(size.position.x), absf(size.end.x)), maxf(absf(size.position.z), absf(size.end.z))).length())
	for entry: Variant in data.tables["run_names"]:
		run_names.append(str(entry))
		run_leafy.append(str(entry).begins_with("hedge"))
		var top := 0.0
		for level: Dictionary in part(str(entry)).values():
			for p: Vector3 in level["pos"]:
				top = maxf(top, p.y)
		run_height.append(top)


func model_name(kind: int, seed_: int) -> String:
	var list := variants[kind]
	return "" if list.is_empty() else list[seed_ % list.size()]


## Whether there is a ruin for this kind of building.
func can_fall(kind: int) -> bool:
	return not variants[kind].is_empty() and _packed.has(variants[kind][0] + FALLEN)


## Which of its four dresses a side wall without openings wears; the shader has the same.
static func dress_of(wall: int, seed_: int) -> int:
	return ((seed_ * 37 + wall * 59 + 11) >> 3) & 3


func mesh_for(kind: int, seed_: int) -> ArrayMesh:
	var name := model_name(kind, seed_)
	var twin := StringName(name + LIGHT)
	return meshes.get(twin if light and meshes.has(twin) else StringName(name)) as ArrayMesh


## Level ("mid", "far", "mid_lace", "far_lace") -> arrays of a model, for merging; "mid_12" is
## what its side wall 1 wears in dress 2. Any thread; the arrays are shared, only for reading.
func part(model: String) -> Dictionary:
	_lock.lock()
	var levels: Dictionary = _open.get(model, {})
	if not levels.is_empty():
		_open.erase(model)
		_open[model] = levels
	_lock.unlock()
	if not levels.is_empty() or not _packed.has(model):
		return levels
	levels = bytes_to_var((_packed[model] as PackedByteArray).decompress(_sizes[model], FileAccess.COMPRESSION_ZSTD))
	_lock.lock()
	_open[model] = levels
	if _open.size() > OPEN:
		_open.erase(_open.keys()[0])
	_lock.unlock()
	return levels
