class_name ValleyWorld
extends WorldProvider
## The Corrow Valley: owns the data, the streamed scenery and every world query.

const TERRAIN_SHADER := preload("res://shaders/world/terrain.gdshader")

var data := WorldData.new()
var terrain: TerrainRenderer

var _focus: Node3D
var _ready_to_stream := false


func prepare() -> void:
	Events.loading_progress.emit(0.05, "Surveying the valley")
	var task := WorkerThreadPool.add_task(data.load_all, true, "world data")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	_publish_heights()
	terrain = TerrainRenderer.new()
	terrain.name = "Terrain"
	add_child(terrain)
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter(&"control_map", ImageTexture.create_from_image(data.control_image))
	material.set_shader_parameter(&"aux_map", ImageTexture.create_from_image(data.aux_image))
	material.set_shader_parameter(&"far_map", load("res://textures/world/valley_far.webp"))
	material.set_shader_parameter(&"ground_albedo", load("res://textures/world/ground_albedo.webp"))
	material.set_shader_parameter(&"ground_normal", load("res://textures/world/ground_normal.webp"))
	material.set_shader_parameter(&"macro_noise", load("res://textures/world/macro_noise.png"))
	terrain.setup(material, _bounds(), Settings.gfx(&"view_distance"))
	_ready_to_stream = true
	terrain.follow(Vector3(0, 0, 600), true)
	Events.world_ready.emit()


func _publish_heights() -> void:
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(WorldData.HALF, WorldData.LOW, WorldData.SPAN, WorldData.CELL))
	RenderingServer.global_shader_parameter_set(&"terrain_heightmap", ImageTexture.create_from_image(data.height_image))


func _bounds() -> Array[PackedFloat32Array]:
	var levels: Array[PackedFloat32Array] = []
	if data.tables.has("bounds"):
		for level: PackedFloat32Array in data.tables["bounds"]:
			levels.append(level)
		return levels
	var side := 128
	var fine := PackedFloat32Array()
	fine.resize(side * side * 2)
	for r in side:
		for c in side:
			var low := 1.0
			var high := 0.0
			for k in 25:
				var i := mini(r * 32 + (k / 5) * 8, 4095) * 4096 + mini(c * 32 + (k % 5) * 8, 4095)
				low = minf(low, data.heights[i])
				high = maxf(high, data.heights[i])
			fine[(r * side + c) * 2] = WorldData.LOW + WorldData.SPAN * low - 4.0
			fine[(r * side + c) * 2 + 1] = WorldData.LOW + WorldData.SPAN * high + 4.0
	levels.append(fine)
	while side > 1:
		var parent := levels[-1]
		var half := side / 2
		var next := PackedFloat32Array()
		next.resize(half * half * 2)
		for r in half:
			for c in half:
				var a := (r * 2 * side + c * 2) * 2
				var b := a + side * 2
				next[(r * half + c) * 2] = minf(minf(parent[a], parent[a + 2]), minf(parent[b], parent[b + 2]))
				next[(r * half + c) * 2 + 1] = maxf(maxf(parent[a + 1], parent[a + 3]), maxf(parent[b + 1], parent[b + 3]))
		levels.append(next)
		side = half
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
