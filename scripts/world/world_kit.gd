class_name WorldKit
extends RefCounted
## Model libraries: which mesh stands for which object of the tables, and how far away
## each one is still worth drawing.

const DIR := "res://models/world/kit/"
const LIBRARIES: Array[String] = ["homes", "shops", "farm", "industry", "ruins", "vehicles", "props"]
const VARIANTS: Dictionary[String, Array] = {"car": ["car_a", "car_b", "car_c"]}
## Metres; everything not listed is drawn to DEFAULT_REACH.
const REACH: Dictionary[String, float] = {
	"bin_wheeled": 130.0, "gate_small": 140.0, "litter_bin": 120.0, "bollard": 110.0, "post_box": 170.0, "gravestone": 170.0, "sign_street": 140.0,
	"junction_box": 150.0, "washing_line": 180.0, "bench": 150.0, "crates": 180.0, "barrels": 180.0, "pallet_stack": 180.0, "gate_field": 220.0,
	"water_trough": 170.0, "sign_bus": 190.0, "sign_road": 220.0, "sign_arm": 220.0, "plough_tool": 190.0, "log_pile": 200.0, "hay_feeder": 200.0, "cable_drums": 240.0,
	"lamp_street": 330.0, "lamp_old": 260.0, "bale_round": 420.0, "bale_square": 420.0, "car": 420.0, "van": 440.0, "pickup": 440.0,
	"container": 480.0, "truck": 480.0, "bus": 480.0, "wagon_open": 480.0, "wagon_tank": 480.0, "wagon_flat": 480.0, "coal_heap": 480.0, "gravel_heap": 480.0,
	"scrap_heap": 480.0, "platform": 480.0, "lychgate": 300.0,
}
const DEFAULT_REACH := 260.0
## Too small for their shadow to be missed.
const NO_SHADOW: Array[String] = ["gate_small", "sign_street", "sign_arm", "washing_line", "sign_bus", "litter_bin"]
const RESIDENT: Array[String] = ["pylon", "pole_wood"]

var meshes: Dictionary[StringName, ArrayMesh] = {}
var names: Array[String] = []
var building_kinds := 0
## Per object kind.
var variants: Array[Array] = []
var reach := PackedFloat32Array()
var casts: Array[bool] = []
var resident: Array[bool] = []
var run_names: Array[String] = []
var run_meshes: Array[ArrayMesh] = []
## True for hedges, which wear the foliage material.
var run_leafy: Array[bool] = []


## Worker thread.
func load_all(data: WorldData) -> void:
	for library in LIBRARIES:
		var source := load(DIR + library + ".res") as WorldMeshLibrary
		for key: Variant in source.meshes:
			meshes[StringName(str(key))] = source.meshes[key]
	building_kinds = int(data.tables["building_kinds"])
	for entry: Variant in data.tables["object_names"]:
		var name := str(entry)
		names.append(name)
		var list: Array[ArrayMesh] = []
		# Numbered models: the look of the object says which one.
		while meshes.has(StringName("%s_%d" % [name, list.size()])):
			list.append(meshes[StringName("%s_%d" % [name, list.size()])])
		for variant: String in VARIANTS.get(name, [name] if list.is_empty() else []):
			if meshes.has(StringName(variant)):
				list.append(meshes[StringName(variant)])
			else:
				push_warning("World kit has no model for '%s'" % variant)
		variants.append(list)
		var building := names.size() <= building_kinds
		reach.append(0.0 if building else float(REACH.get(name, DEFAULT_REACH)))
		casts.append(building or not NO_SHADOW.has(name))
		resident.append(RESIDENT.has(name))
	var runs := load(DIR + "runs.res") as WorldMeshLibrary
	var plants := load(VegForest.PLANTS) as WorldMeshLibrary
	for entry: Variant in data.tables["run_names"]:
		run_names.append(str(entry))
		var leafy := str(entry).begins_with("hedge")
		run_leafy.append(leafy)
		run_meshes.append(plants.mesh(StringName(str(entry) + "_0")) if leafy else runs.mesh(StringName(str(entry))))


func mesh_for(kind: int, seed_: int) -> ArrayMesh:
	var list := variants[kind]
	return null if list.is_empty() else list[seed_ % list.size()] as ArrayMesh
