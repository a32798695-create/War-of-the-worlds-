class_name WorldKit
extends RefCounted
## Model libraries: which model stands for which object of the tables, as a finished mesh
## for the few objects close by, and as loose arrays for merging into map cells.

const DIR := "res://models/world/kit/"
const LIBRARIES: Array[String] = ["homes", "shops", "farm", "industry", "ruins", "vehicles", "props", "country"]
const VARIANTS: Dictionary[String, Array] = {"car": ["car_a", "car_b", "car_c"]}
## Drawn by WorldSpans instead.
const RESIDENT: Array[String] = ["pylon"]

var meshes: Dictionary[StringName, ArrayMesh] = {}
var names: Array[String] = []
var building_kinds := 0
## Per object kind: names of its models; the seed of an object picks one.
var variants: Array[PackedStringArray] = []
var resident: Array[bool] = []
## Per object kind: radius of the circle around it.
var radius := PackedFloat32Array()
## Model -> level ("mid", "far", "mid_lace", "far_lace") -> arrays.
var parts: Dictionary = {}
var run_names: Array[String] = []
## True for hedges, which wear the foliage material and are not merged.
var run_leafy: Array[bool] = []
var run_height := PackedFloat32Array()


## Worker thread.
func load_all(data: WorldData) -> void:
	for library in LIBRARIES:
		var source := load(DIR + library + ".res") as WorldMeshLibrary
		for key: Variant in source.meshes:
			meshes[StringName(str(key))] = source.meshes[key]
	parts = (ResourceLoader.load(DIR + "parts.res", "", ResourceLoader.CACHE_MODE_IGNORE) as WorldTables).data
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
		for level: Dictionary in (parts.get(str(entry), {}) as Dictionary).values():
			for p: Vector3 in level["pos"]:
				top = maxf(top, p.y)
		run_height.append(top)


func model_name(kind: int, seed_: int) -> String:
	var list := variants[kind]
	return "" if list.is_empty() else list[seed_ % list.size()]


func mesh_for(kind: int, seed_: int) -> ArrayMesh:
	return meshes.get(StringName(model_name(kind, seed_))) as ArrayMesh
