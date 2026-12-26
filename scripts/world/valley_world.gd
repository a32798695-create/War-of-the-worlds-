class_name ValleyWorld
extends WorldProvider
## The Corrow Valley: owns the data, the streamed scenery and every world query.
##
## WorldData holds the arrays, WorldGround answers questions about them, WorldStreamer
## brings the scenery in and out layer by layer, WorldImpacts applies what the machines do.

## Lower than this it is no tree to get_trees().
const SHRUB := 2.5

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
var rotors: WorldRotors
var streamer: WorldStreamer
var structures: StructureLayer
var bodies: BodyLayer
## Parked cars, benches, houses one by one.
var objects: WorldObjects
var navigation: NavLayer
var trees: TreeLayer
var far_trees: FarWoods
var hedges: HedgeLayer
var undergrowth: ScatterLayer
var rocks: ScatterLayer
var crops: CropLayer
var rules: VegRules
var grass: GrassField
## Keeps everything that is drawn in sets in step with the camera.
var viewer := WorldViewer.new()
var far_town: WorldFarTown
var impacts: WorldImpacts
var tremor: WorldTremor
var birds: WorldBirds
var memory: WorldMemory
## Where the picture is taken from. The focus is what the scenery is loaded around.
var eye := Vector3.ZERO

var _focus: Node3D
var _ready_to_stream := false
## The loading that runs beside the main loop right now, if any.
var _loading: Thread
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
	await _assemble()
	Events.world_ready.emit()


func _assemble() -> void:
	terrain = TerrainRenderer.new(self)
	viewer.add_layer(terrain)
	add_child(ground_meshes)
	ground_meshes.build(self)
	add_child(spans)
	spans.build(self)
	add_child(far_town)
	far_town.build(self)
	lamps = WorldLamps.new()
	lamps.name = "Lamps"
	add_child(lamps)
	lamps.setup(WorldLamps.heads(kit.names, data.tables["object_kind"], data.tables["object_xform"]))
	rotors = WorldRotors.new()
	rotors.name = "Rotors"
	add_child(rotors)
	rotors.build(self)
	streamer = WorldStreamer.new()
	streamer.name = "Streamer"
	add_child(streamer)
	bodies = BodyLayer.new(self)
	bodies.on_change = _on_cell_changed
	navigation = NavLayer.new(self)
	objects = WorldObjects.new(self)
	streamer.add_layer(bodies)
	streamer.add_layer(structures)
	streamer.add_layer(navigation)
	await _assemble_plants()
	memory = WorldMemory.new(self)
	impacts = WorldImpacts.new()
	impacts.name = "Impacts"
	add_child(impacts)
	impacts.setup(self)
	tremor = WorldTremor.new()
	birds = WorldBirds.new()
	birds.name = "Birds"
	add_child(birds)
	birds.build(self)
	Events.settings_changed.connect(_on_settings_changed)
	_apply_settings()
	_ready_to_stream = true


func _assemble_plants() -> void:
	trees = TreeLayer.new(self)
	hedges = HedgeLayer.new(self)
	crops = CropLayer.new(self)
	rules = VegRules.new(self)
	undergrowth = ScatterLayer.new()
	undergrowth.cell = 16.0
	undergrowth.slack = 10.0
	undergrowth.priority = 1.8
	undergrowth.fade = WorldMaterials.PLANT_FADE
	undergrowth.rule = rules.plant
	undergrowth.sizes = VegRules.SIZES
	undergrowth.setup(self, [VegForest.PLANTS, VegForest.TREES], VegRules.PLANTS, materials.plant, materials.plant_mid)
	rocks = ScatterLayer.new()
	rocks.cell = 64.0
	rocks.priority = 2.2
	rocks.spacing = 6.0
	rocks.sink = 0.10
	rocks.fade = WorldMaterials.ROCK_FADE
	rocks.rule = rules.rock
	rocks.sizes = VegRules.ROCK_SIZES
	rocks.setup(self, [VegForest.ROCKS], VegRules.ROCKS, materials.boulder, materials.boulder_mid)
	for layer: ViewLayer in [trees, hedges, crops, undergrowth, rocks]:
		streamer.add_layer(layer)
		viewer.add_layer(layer)
	far_trees = FarWoods.new(self)
	grass = GrassField.new(self)
	viewer.add_layer(far_trees)
	viewer.add_layer(grass)
	await _in_worker(func() -> void:
		far_trees.load_all()
		crops.load_all())


## Runs heavy loading beside the main loop so the loading screen keeps moving. In a thread of
## its own, not in the pool: there every load() starts a second task, and the loader never lets
## go of some of what those return (40 MB of pictures and tables).
func _in_worker(work: Callable) -> void:
	_loading = Thread.new()
	_loading.start(work)
	while _loading.is_alive():
		await get_tree().process_frame
	_end_loading()


## Whoever closes the game while it loads must wait for the worker: a file that is loaded after
## the engine has emptied its loader crashes the engine at the end. The renderer is served
## meanwhile, because the worker may be waiting for it.
func _end_loading() -> void:
	if _loading == null:
		return
	while _loading.is_alive():
		RenderingServer.force_sync()
		OS.delay_msec(1)
	_loading.wait_to_finish()
	_loading = null


func _publish_heights() -> void:
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(WorldData.HALF, WorldData.LOW, WorldData.SPAN, WorldData.CELL))
	RenderingServer.global_shader_parameter_set(&"terrain_heightmap", ImageTexture.create_from_image(data.height_image))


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


# --- Every frame -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _ready_to_stream or not is_instance_valid(_focus):
		return
	var at := _focus.global_position
	var camera := get_viewport().get_camera_3d()
	eye = camera.global_position if camera != null else at
	# Every level of detail goes by the camera.
	RenderingServer.global_shader_parameter_set(&"focus_position", eye)
	scars.follow(eye)
	streamer.follow(at, delta)
	lamps.follow(at, delta)
	rotors.follow(eye, delta)
	impacts.follow(at, delta)
	tremor.follow(eye, delta)
	birds.follow(camera, eye, delta)
	ground_meshes.follow(eye)
	far_town.follow(eye)
	objects.follow(eye)
	viewer.follow(camera, eye, delta)
	state_map.flush()


func set_focus(node: Node3D) -> void:
	_focus = node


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
	levels = WorldLevels.current()
	materials.apply_levels(levels)
	far_town.renew()
	spans.apply_settings()
	birds.apply_settings(levels)
	ground_meshes.reset()
	if not is_equal_approx(undergrowth.amount, levels.plant_share):
		undergrowth.amount = levels.plant_share
		streamer.reload(undergrowth)
	undergrowth.near = levels.plant_near
	undergrowth.far = levels.plant
	undergrowth.reach = levels.plant + 8.0
	rocks.near = levels.rock_near
	rocks.far = levels.rock
	rocks.reach = levels.rock + 8.0
	for layer in streamer.layers + viewer.layers:
		layer.apply_settings()
	for layer in viewer.layers:
		layer.dirty = true
	viewer.reset()
	objects.apply_settings()


func _exit_tree() -> void:
	_end_loading()
	_ready_to_stream = false
	viewer.stop()
	if objects != null:
		objects.release()
	for layer: ViewLayer in [terrain, far_trees, grass]:
		if layer != null:
			layer.release()
	# The menu has no valley: its mist and the shade under its machine must not follow these
	# heights, nor should they keep their 32 MB.
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(WorldData.HALF, 0.0, 1.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"terrain_heightmap", null)
	if tremor != null:
		tremor.quiet()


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


func get_fires(center: Vector3, radius: float) -> Array[Vector4]:
	return impacts.fires.burning(center, radius)


func get_trees(center: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not _knows:
		return out
	var key := -1
	var hurt: Dictionary[int, Vector3] = {}
	for i in forest.near(center.x, center.z, radius):
		var model := forest.model_of(i)
		var size := forest.size_of(i)
		if model < 0 or forest.tall[model] * size < SHRUB:
			continue
		if trees.damage_key(i) != key:
			key = trees.damage_key(i)
			hurt = damage.cell(key).trees
		var state: Vector3 = hurt.get(i, Vector3.ZERO)
		if state.x != 0.0 or state.z != 0.0 or state.y > 0.7:
			continue
		var at := forest.spot(i)
		var foot := data.ground(at.x, at.y)
		out.append_array([at.x, at.y, forest.broad[model] * size, foot, foot + forest.tall[model] * size])
	return out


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


func get_walk_layers(from: Vector3, to: Vector3) -> int:
	return NavLayer.layers_between(from, to)


func get_social_spots(settlement_index: int) -> Array[SocialSpot]:
	return places.spots(settlement_index)


func get_doors(settlement_index: int) -> PackedVector3Array:
	return places.doors(settlement_index)


func find_road_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return roads.path(from, to)


func get_road_graph() -> RoadGraph:
	return roads.graph if _knows else null


# --- Contract: things ------------------------------------------------------------------------------------------

func find_objects(kinds: Array[StringName], center: Vector3, radius: float) -> Array[WorldObject]:
	return objects.find(kinds, center, radius) if _ready_to_stream else ([] as Array[WorldObject])


func get_object(id: int) -> WorldObject:
	return objects.describe(id) if _ready_to_stream else null


func take_object(id: int) -> bool:
	return _ready_to_stream and objects.take(id)


func place_object(id: int, at: Transform3D, wrecked := false) -> bool:
	return _ready_to_stream and objects.put(id, at, wrecked)


func dress_object(instance: GeometryInstance3D, id: int, wrecked := false) -> void:
	if _ready_to_stream:
		objects.dress(instance, id, wrecked)


func open_building(id: int, shell: Mesh) -> bool:
	return _ready_to_stream and objects.open(id, shell)


func close_building(id: int) -> void:
	if _ready_to_stream:
		objects.shut(id)


# --- Contract: damage ------------------------------------------------------------------------------------------

func open_ground(center: Vector3, radius: float) -> int:
	return scars.open_hole(center, radius)


func set_crater(id: int, depth: float, rim: float) -> void:
	scars.shape_hole(id, depth, rim)


func close_ground(id: int) -> void:
	scars.close_hole(id)


func can_be_trodden(at: Vector3, margin := 0.0) -> bool:
	return _ready_to_stream and impacts.house_to_fall(at, margin) >= 0


func apply_impact(position_: Vector3, radius: float, strength: float, kind: StringName) -> void:
	if _ready_to_stream:
		Events.blow_coming.emit(position_, radius, kind)
		impacts.apply(position_, radius, strength, kind)


## Drawn by tools/world/s11_map.py; in memory only once somebody has looked at it.
func get_map_texture() -> Texture2D:
	return load("res://textures/world/valley_map.webp")


## Everything that was knocked over, crushed or burnt, the marks on the ground and the fires
## that still burn; a few kilobytes at most. Craters come back with the events.
func save_state() -> Dictionary:
	return memory.save() if _ready_to_stream else {}


func load_state(state: Dictionary) -> void:
	if _ready_to_stream and not state.is_empty():
		memory.restore(state)
