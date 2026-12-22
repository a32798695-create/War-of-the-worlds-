class_name ValleyWorld
extends WorldProvider
## The Corrow Valley: owns the data, the streamed scenery and every world query.
##
## WorldData holds the arrays, WorldGround answers questions about them, WorldStreamer
## brings the scenery in and out layer by layer, WorldImpacts applies what the machines do.

var data := WorldData.new()
var materials := WorldMaterials.new()
var levels := WorldLevels.current()
var state_map := WorldStateMap.new()
var kit := WorldKit.new()
var scars := WorldScars.new()
var ground := WorldGround.new()
var places := WorldPlaces.new()
var roads := WorldRoadNet.new()
var damage := WorldDamage.new()
var forest := VegForest.new()
var terrain: TerrainRenderer
var ground_meshes: WorldGroundMeshes
var spans: WorldSpans
var lamps: WorldLamps
var streamer: WorldStreamer
var structures: StructureLayer
var bodies: BodyLayer
var navigation: NavLayer
var trees: TreeLayer
var far_trees: FarTreeLayer
var undergrowth: ScatterLayer
var rocks: ScatterLayer
var crops: CropLayer
var rules: VegRules
var grass: GrassField
var far_town: WorldFarTown
var impacts: WorldImpacts
## Where the picture is taken from. The focus is what the scenery is loaded around.
var eye := Vector3.ZERO

var _focus: Node3D
var _ready_to_stream := false
## Until the data is there, every query gives a harmless answer.
var _knows := false
var _run_lengths := PackedFloat32Array()
var _span_cache := PackedFloat32Array()


# --- Loading --------------------------------------------------------------------------------------

func prepare() -> void:
	Events.loading_progress.emit(0.05, "Surveying the valley")
	await _in_worker(data.load_all)
	_publish_heights()
	_span_cache = data.tables["bounds_0"]
	ground_meshes = WorldGroundMeshes.new()
	ground_meshes.name = "GroundMeshes"
	spans = WorldSpans.new()
	spans.name = "Spans"
	far_town = WorldFarTown.new()
	far_town.name = "FarTown"
	Events.loading_progress.emit(0.25, "Laying roads and water")
	await _in_worker(func() -> void:
		materials.load_all(data)
		ground_meshes.load_all())
	data.release_images()
	Events.loading_progress.emit(0.45, "Raising the towns")
	await _in_worker(func() -> void:
		kit.load_all(data)
		_measure_runs()
		state_map.load_all(data)
		forest.load_all(data)
		spans.load_all(data)
		far_town.load_all())
	scars.setup(materials)
	Events.loading_progress.emit(0.65, "Naming the streets")
	await _in_worker(func() -> void:
		ground.setup(data, scars)
		places.setup(data, ground)
		roads.setup(data))
	_knows = true
	structures = StructureLayer.new(self)
	await _in_worker(structures.builder.load_all.bind(self))
	Events.loading_progress.emit(0.85, "Lighting the lamps")
	state_map.publish(materials)
	_assemble()
	Events.world_ready.emit()


func _assemble() -> void:
	terrain = TerrainRenderer.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.setup(materials.terrain, _bounds(), Settings.gfx(&"view_distance"))
	add_child(ground_meshes)
	ground_meshes.build(materials, data)
	add_child(spans)
	spans.build(self)
	add_child(far_town)
	far_town.build(self)
	lamps = WorldLamps.new()
	lamps.name = "Lamps"
	add_child(lamps)
	lamps.setup(_lamp_heads())
	streamer = WorldStreamer.new()
	streamer.name = "Streamer"
	add_child(streamer)
	bodies = BodyLayer.new(self)
	bodies.on_change = _on_cell_changed
	navigation = NavLayer.new(self)
	streamer.add_layer(bodies)
	streamer.add_layer(structures)
	streamer.add_layer(navigation)
	_assemble_plants()
	impacts = WorldImpacts.new()
	impacts.name = "Impacts"
	add_child(impacts)
	impacts.setup(self)
	Events.settings_changed.connect(_on_settings_changed)
	_apply_settings()
	_ready_to_stream = true
	terrain.follow(Vector3(0, 0, 600), true)


func _assemble_plants() -> void:
	trees = TreeLayer.new(self)
	far_trees = FarTreeLayer.new(self)
	crops = CropLayer.new(self)
	rules = VegRules.new(self)
	undergrowth = ScatterLayer.new(self)
	undergrowth.cell = 32.0
	undergrowth.reach = 78.0
	undergrowth.slack = 16.0
	undergrowth.priority = 1.8
	undergrowth.material = materials.plant
	undergrowth.rule = rules.plant
	undergrowth.sizes = VegRules.SIZES
	undergrowth.models = _models([VegForest.PLANTS, VegForest.TREES], VegRules.PLANTS)
	rocks = ScatterLayer.new(self)
	rocks.cell = 128.0
	rocks.reach = 420.0
	rocks.priority = 2.2
	rocks.spacing = 6.0
	rocks.sink = 0.10
	rocks.casts = true
	rocks.material = materials.boulder
	rocks.rule = rules.rock
	rocks.sizes = VegRules.ROCK_SIZES
	rocks.models = _models(["res://models/world/veg/rocks.res"], VegRules.ROCKS)
	for layer: WorldLayer in [trees, far_trees, crops, undergrowth, rocks]:
		streamer.add_layer(layer)
	grass = GrassField.new()
	grass.name = "Grass"
	add_child(grass)
	grass.setup(self)


func _models(libraries: Array[String], wanted: Array[String]) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	for name_ in wanted:
		var mesh: ArrayMesh = null
		for path in libraries:
			if mesh == null:
				mesh = (load(path) as WorldMeshLibrary).mesh(StringName(name_))
		assert(mesh != null, "no model for " + name_)
		out.append(mesh)
	return out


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


func _measure_runs() -> void:
	_run_lengths.resize(kit.run_names.size())
	const LENGTHS: Dictionary[String, float] = {
		"panel": 1.83, "hedge_low": 2.0, "picket": 2.0, "wall_stone": 3.0, "wall_low": 3.0, "wall_brick": 3.0, "railing": 2.0, "hedge": 3.0,
		"post_rail": 3.0, "chain": 3.0, "wire": 3.0, "hedge_field": 3.0, "wall_field": 3.0, "guardrail": 4.0, "track": 5.0, "mesh_fence": 3.0,
	}
	for i in kit.run_names.size():
		_run_lengths[i] = LENGTHS.get(kit.run_names[i], 3.0)


func run_length(kind: int) -> float:
	return _run_lengths[kind]


func _lamp_heads() -> PackedVector4Array:
	var out := PackedVector4Array()
	var kinds: PackedInt32Array = data.tables["object_kind"]
	var xform: PackedFloat32Array = data.tables["object_xform"]
	var street := kit.names.find("lamp_street")
	var old := kit.names.find("lamp_old")
	for i in kinds.size():
		if kinds[i] != street and kinds[i] != old:
			continue
		var o := i * 12
		var head := Vector3(0, 5.95, -1.15) if kinds[i] == street else Vector3(0, 3.3, 0)
		out.append(Vector4(xform[o] * head.x + xform[o + 1] * head.y + xform[o + 2] * head.z + xform[o + 3],
			xform[o + 4] * head.x + xform[o + 5] * head.y + xform[o + 6] * head.z + xform[o + 7],
			xform[o + 8] * head.x + xform[o + 9] * head.y + xform[o + 10] * head.z + xform[o + 11], float(kinds[i] == old)))
	return out


# --- Every frame -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _ready_to_stream or not is_instance_valid(_focus):
		return
	var at := _focus.global_position
	var camera := get_viewport().get_camera_3d()
	eye = camera.global_position if camera != null else at
	RenderingServer.global_shader_parameter_set(&"focus_position", at)
	terrain.follow(at)
	scars.follow(at)
	streamer.follow(at, delta)
	grass.follow(at)
	lamps.follow(at, delta)
	impacts.follow(at, delta)
	far_town.follow(eye)
	state_map.flush()


func set_focus(node: Node3D) -> void:
	_focus = node
	if _ready_to_stream and node != null:
		RenderingServer.global_shader_parameter_set(&"focus_position", node.global_position)
		terrain.follow(node.global_position, true)


func is_ready_at(at: Vector3, radius := 100.0) -> bool:
	if not _ready_to_stream or not streamer.is_ready_at(at, radius):
		return false
	# After the start or a jump the distance has to be there as well, or the first view is bare.
	return streamer.settled or Vector2(at.x - streamer.focus.x, at.z - streamer.focus.z).length() > streamer.jump


func _on_cell_changed(key: int, loaded: bool) -> void:
	var coord := Vector2i(key % 64, key / 64)
	if loaded:
		Events.chunk_loaded.emit(coord)
	else:
		Events.chunk_unloaded.emit(coord)


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_apply_settings()


func _apply_settings() -> void:
	var view := float(Settings.gfx(&"view_distance"))
	terrain.set_view_distance(view)
	levels = WorldLevels.current()
	far_town.wide_from = levels.tile_split
	var lush := float(Settings.gfx(&"vegetation"))
	var swap := roundf(130.0 * clampf(0.45 + 0.55 * view, 0.62, 1.25))
	if not is_equal_approx(swap, trees.swap):
		trees.set_swap(swap)
		streamer.reload(trees)
	var horizon := 1280.0 * clampf(view, 0.6, 1.25)
	far_trees.reach = horizon + 30.0
	materials.broadcast(&"swap_distance", swap)
	materials.broadcast(&"far_start", horizon - 200.0)
	materials.broadcast(&"far_end", horizon)
	materials.terrain.set_shader_parameter(&"canopy_start", horizon - 330.0)
	materials.terrain.set_shader_parameter(&"canopy_end", horizon - 20.0)
	undergrowth.amount = clampf(0.35 + 0.65 * lush, 0.0, 1.0)
	undergrowth.reach = 78.0 * clampf(lush, 0.6, 1.15)
	materials.plant.set_shader_parameter(&"plant_reach", undergrowth.reach + 4.0)
	grass.apply_settings()
	for layer in streamer.layers:
		layer.apply_settings()


func _exit_tree() -> void:
	_ready_to_stream = false


## Lowest and highest ground in a square cell that starts at a corner.
func height_span(at: Vector2, size: float) -> Vector2:
	var low := INF
	var high := -INF
	for r in range(int((at.y + WorldData.HALF) / 64.0), int((at.y + size + WorldData.HALF - 0.1) / 64.0) + 1):
		for c in range(int((at.x + WorldData.HALF) / 64.0), int((at.x + size + WorldData.HALF - 0.1) / 64.0) + 1):
			var i := (clampi(r, 0, 127) * 128 + clampi(c, 0, 127)) * 2
			low = minf(low, _span_cache[i])
			high = maxf(high, _span_cache[i + 1])
	return Vector2(low, high)


# --- Contract: ground -----------------------------------------------------------------------------------

func get_half_extent() -> float:
	return WorldData.HALF


func get_height(x: float, z: float) -> float:
	return ground.height(x, z) if _knows else 0.0


func get_floor_height(x: float, z: float) -> float:
	return ground.floor_height(x, z) if _knows else 0.0


func get_normal(x: float, z: float) -> Vector3:
	return ground.normal(x, z) if _knows else Vector3.UP


func get_water_height(x: float, z: float) -> float:
	return data.water_level(x, z) if _knows else NO_WATER


func get_water_depth(x: float, z: float) -> float:
	return ground.water_depth(x, z) if _knows else 0.0


func get_surface(x: float, z: float) -> Surface:
	return ground.surface(x, z) if _knows else Surface.GRASS


func get_biome(x: float, z: float) -> Biome:
	return (data.biome_at(x, z) as Biome) if _knows else Biome.MEADOW


func get_blockers(center: Vector3, radius: float) -> PackedFloat32Array:
	return ground.blockers(center, radius) if _knows else PackedFloat32Array()


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	return ground.line_of_sight(from, to) if _knows else true


func is_sheltered(at: Vector3) -> bool:
	return ground.sheltered(at) if _knows else false


# --- Contract: places --------------------------------------------------------------------------------------

func get_settlements() -> Array[SettlementInfo]:
	return places.settlements


func get_sites(kind: StringName) -> Array[SiteInfo]:
	return places.sites(kind)


func get_walk_graph(settlement_index: int) -> WalkGraph:
	return places.graph(settlement_index)


func get_social_spots(settlement_index: int) -> Array[SocialSpot]:
	return places.spots(settlement_index)


func get_doors(settlement_index: int) -> PackedVector3Array:
	return places.doors(settlement_index)


func find_road_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return roads.path(from, to)


# --- Contract: damage ------------------------------------------------------------------------------------------

func open_ground(center: Vector3, radius: float) -> int:
	return scars.open_hole(center, radius)


func set_crater(id: int, depth: float, rim: float) -> void:
	scars.shape_hole(id, depth, rim)


func close_ground(id: int) -> void:
	scars.close_hole(id)


func apply_impact(position_: Vector3, radius: float, strength: float, kind: StringName) -> void:
	if _ready_to_stream:
		impacts.apply(position_, radius, strength, kind)
