class_name ValleyWorld
extends WorldProvider
## The Corrow Valley: owns the data, the streamed scenery and every world query.

var data := WorldData.new()
var materials := WorldMaterials.new()
var terrain: TerrainRenderer
var ground_meshes: WorldGroundMeshes

var _focus: Node3D
var _ready_to_stream := false


func prepare() -> void:
	Events.loading_progress.emit(0.05, "Surveying the valley")
	await _in_worker(data.load_all)
	_publish_heights()
	Events.loading_progress.emit(0.25, "Laying roads and water")
	ground_meshes = WorldGroundMeshes.new()
	ground_meshes.name = "GroundMeshes"
	add_child(ground_meshes)
	await _in_worker(func() -> void:
		materials.load_all(data)
		ground_meshes.load_all())
	terrain = TerrainRenderer.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.setup(materials.terrain, _bounds(), Settings.gfx(&"view_distance"))
	ground_meshes.build(materials, data)
	_ready_to_stream = true
	terrain.follow(Vector3(0, 0, 600), true)
	Events.world_ready.emit()


## Runs heavy loading beside the main loop so the loading screen keeps moving.
func _in_worker(work: Callable) -> void:
	var task := WorkerThreadPool.add_task(work, true, "world loading")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)


func _publish_heights() -> void:
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(WorldData.HALF, WorldData.LOW, WorldData.SPAN, WorldData.CELL))
	RenderingServer.global_shader_parameter_set(&"terrain_heightmap", ImageTexture.create_from_image(data.height_image))


## Lowest and highest ground of every terrain patch, finest level first.
func _bounds() -> Array[PackedFloat32Array]:
	var levels: Array[PackedFloat32Array] = []
	for i in int(data.tables["levels"]):
		levels.append(data.tables["bounds_%d" % i])
	return levels


func _process(_delta: float) -> void:
	if not _ready_to_stream or not is_instance_valid(_focus):
		return
	var at := _focus.global_position
	RenderingServer.global_shader_parameter_set(&"focus_position", at)
	terrain.follow(at)


func set_focus(node: Node3D) -> void:
	_focus = node
	if _ready_to_stream and node != null:
		RenderingServer.global_shader_parameter_set(&"focus_position", node.global_position)
		terrain.follow(node.global_position, true)


func get_half_extent() -> float:
	return WorldData.HALF


func get_height(x: float, z: float) -> float:
	return data.ground(x, z)
