extends TestCase
## The stand-in world fulfils the contract other systems are built against.


func test_stage_world_queries() -> void:
	var stage := StageWorld.new()
	add_child(stage)
	check(stage.get_settlements().size() == 1, "one settlement")
	check(stage.get_sites(&"emergence").size() >= 2, "several emergence sites")
	check(stage.get_sites(&"evacuation").size() >= 1, "an evacuation site")
	check(stage.get_water_depth(StageWorld.POND.x, StageWorld.POND.z) > 0.5, "pond holds water")
	check_eq(stage.get_water_depth(0, 0), 0.0, "square is dry")
	var path := stage.find_road_path(Vector3(-100, 0, -100), Vector3(60, 0, 520))
	check(path.size() > 5, "road path has waypoints")
	var before := stage.get_height(300, 300)
	var id := stage.open_ground(Vector3(300, before, 300), 30.0)
	stage.set_crater(id, 9.0, 0.0)
	check_near(before - stage.get_height(300, 300), 9.0, 0.01, "crater lowers the ground")
	check(not stage.has_line_of_sight(Vector3(-104, 13, -60), Vector3(-104, 13, -130)), "houses block sight")
	check(stage.has_line_of_sight(Vector3(-90, 13, -60), Vector3(-90, 13, -120)), "gaps between houses are clear")


func test_walk_graph() -> void:
	var graph := WalkGraph.new()
	for i in 10:
		graph.points.append(Vector3(i * 30.0, 0, 0))
		if i > 0:
			graph.edges.append_array([i - 1, i])
	graph.build()
	check_eq(graph.nearest_point(Vector3(91, 0, 5)), 3, "nearest point")
	check_eq(graph.nearest_point(Vector3(5000, 0, 0)), 9, "nearest point from far away")
	check_eq(graph.find_path(Vector3.ZERO, Vector3(270, 0, 0)).size(), 10, "path length")
	check_eq(graph.neighbors(4), PackedInt32Array([3, 5]), "neighbours")


func test_services_have_safe_defaults() -> void:
	Game.clear_services()
	check_eq(Game.world.get_height(5, 5), 0.0, "default world")
	check_eq(Game.population.get_active_count(), 0, "default population")
	check_eq(Game.machines.get_machines().size(), 0, "default machines")
	check(Game.weather.get_wind().length() > 0.0, "default weather")
	check(Sfx.play_3d(&"does_not_exist", Vector3.ZERO) == null, "unknown sounds are ignored")
