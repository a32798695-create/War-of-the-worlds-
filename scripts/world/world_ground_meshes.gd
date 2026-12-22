class_name WorldGroundMeshes
extends Node3D
## Roads, pavements, paved plots and water. The meshes are small, so they all stay loaded;
## the renderer culls them by distance.

const ROADS := "res://models/world/ground/roads.res"
const WATER := "res://models/world/ground/water.res"

var _instances: Array[RID] = []
var _roads: WorldMeshLibrary
var _water: WorldMeshLibrary


## Loads the libraries; safe to call from a worker thread.
func load_all() -> void:
	_roads = load(ROADS) as WorldMeshLibrary
	_water = load(WATER) as WorldMeshLibrary


func build(materials: WorldMaterials, data: WorldData) -> void:
	var scenario := get_world_3d().scenario
	var fine: PackedFloat32Array = data.tables["bounds_0"]
	for key: int in _roads.meshes:
		var cx := key % 64
		var cz := key / 64
		var low := INF
		var high := -INF
		for k in 4:
			var i := ((cz * 2 + (k >> 1)) * 128 + cx * 2 + (k & 1)) * 2
			low = minf(low, fine[i])
			high = maxf(high, fine[i + 1])
		var rid := _add(_roads.mesh(key), materials.paving, scenario, Vector3(cx * 128.0 - WorldData.HALF, 0.0, cz * 128.0 - WorldData.HALF), 900.0)
		RenderingServer.instance_set_custom_aabb(rid, AABB(Vector3(-0.5, low - 32.0, -0.5), Vector3(129.0, high - low + 40.0, 129.0)))
	for key: int in _water.meshes:
		var at := Vector3(key % 32 * 256.0 - WorldData.HALF, 0.0, key / 32 * 256.0 - WorldData.HALF)
		_add(_water.mesh(key), materials.water, scenario, at, 6000.0)


func _add(mesh: ArrayMesh, material: ShaderMaterial, scenario: RID, at: Vector3, reach: float) -> RID:
	var rid := RenderingServer.instance_create2(mesh.get_rid(), scenario)
	RenderingServer.instance_set_transform(rid, Transform3D(Basis.IDENTITY, at))
	RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, reach, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	_instances.append(rid)
	return rid


func _exit_tree() -> void:
	for rid in _instances:
		RenderingServer.free_rid(rid)
	_instances.clear()
