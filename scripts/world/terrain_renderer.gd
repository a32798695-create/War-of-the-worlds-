class_name TerrainRenderer
extends Node3D
## Draws the ground as a quadtree of identical patches around the focus.
##
## Patches of every level share one mesh and one material, so the renderer merges them
## into a single draw call. The shader reads heights and morphs between levels; the
## selection here only decides which patches exist. It runs in a worker thread.

const SEGMENTS := 32
const LEAF := 64.0
const LEVELS := 7
const RESELECT := 10.0
## Patches with less relief than this throw no visible shadow.
const SHADOW_RELIEF := 7.0

@export var material: ShaderMaterial

var _mesh: ArrayMesh
var _bounds: Array[PackedFloat32Array] = []
var _patches: Dictionary[int, RID] = {}
var _last := Vector3(INF, 0, INF)
var _reach := 380.0
var _task := -1
var _wanted: Dictionary[int, bool] = {}
var _next_focus := Vector3.ZERO


func setup(p_material: ShaderMaterial, bounds: Array[PackedFloat32Array], view_distance: float) -> void:
	material = p_material
	_bounds = bounds
	_mesh = _build_patch()
	set_view_distance(view_distance)


func set_view_distance(multiplier: float) -> void:
	_reach = clampf(380.0 * multiplier, 368.0, 640.0)
	material.set_shader_parameter(&"lod_base", _reach)
	_last = Vector3(INF, 0, INF)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for rid: RID in _patches.values():
		RenderingServer.free_rid(rid)
	_patches.clear()


## Call every frame. Cheap unless the focus moved far enough to change the selection.
func follow(focus: Vector3, immediate := false) -> void:
	if immediate:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		_last = focus
		_next_focus = focus
		_select()
		_apply()
		return
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_apply()
		return
	if Vector2(focus.x - _last.x, focus.z - _last.z).length_squared() > RESELECT * RESELECT:
		_last = focus
		_next_focus = focus
		_task = WorkerThreadPool.add_task(_select, true, "terrain patches")


func _select() -> void:
	_wanted.clear()
	_visit(LEVELS - 1, 0, 0)
	_visit(LEVELS - 1, 1, 0)
	_visit(LEVELS - 1, 0, 1)
	_visit(LEVELS - 1, 1, 1)


func _visit(level: int, ix: int, iz: int) -> void:
	var size := LEAF * (1 << level)
	var x0 := ix * size - WorldData.HALF
	var z0 := iz * size - WorldData.HALF
	var dx := maxf(maxf(x0 - _next_focus.x, _next_focus.x - x0 - size), 0.0)
	var dz := maxf(maxf(z0 - _next_focus.z, _next_focus.z - z0 - size), 0.0)
	# A patch splits while any of it lies inside the reach of the next finer level.
	if level > 0 and dx * dx + dz * dz < pow(_reach * (1 << (level - 1)) + RESELECT * 1.5, 2.0):
		for k in 4:
			_visit(level - 1, ix * 2 + (k & 1), iz * 2 + (k >> 1))
		return
	_wanted[level << 24 | iz << 12 | ix] = true


func _apply() -> void:
	for key: int in _patches.keys():
		if not _wanted.has(key):
			RenderingServer.free_rid(_patches[key])
			_patches.erase(key)
	var scenario := get_world_3d().scenario
	for key: int in _wanted:
		if not _patches.has(key):
			_patches[key] = _create(key, scenario)


func _create(key: int, scenario: RID) -> RID:
	var level := key >> 24
	var iz := (key >> 12) & 0xFFF
	var ix := key & 0xFFF
	var size := LEAF * (1 << level)
	var side := 128 >> level
	var low := _bounds[level][(iz * side + ix) * 2]
	var high := _bounds[level][(iz * side + ix) * 2 + 1]
	var rid := RenderingServer.instance_create2(_mesh.get_rid(), scenario)
	var at := Transform3D(Basis.from_scale(Vector3(size, 1.0, size)), Vector3(ix * size - WorldData.HALF, 0.0, iz * size - WorldData.HALF))
	RenderingServer.instance_set_transform(rid, at)
	RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
	RenderingServer.instance_set_custom_aabb(rid, AABB(Vector3(0, low - 32.0, 0), Vector3(1, high - low + 66.0, 1)))
	var casts := level < 3 and high - low > SHADOW_RELIEF
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_ON if casts else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	return rid


func patch_count() -> int:
	return _patches.size()


## Unit patch with every cell split along the (x, z) to (x + 1, z + 1) diagonal.
func _build_patch() -> ArrayMesh:
	var n := SEGMENTS + 1
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for r in n:
		for c in n:
			vertices.append(Vector3(float(c) / SEGMENTS, 0.0, float(r) / SEGMENTS))
	for r in SEGMENTS:
		for c in SEGMENTS:
			var a := r * n + c
			indices.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
