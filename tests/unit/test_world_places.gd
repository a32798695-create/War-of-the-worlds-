extends WorldCase
## Settlements, sites, roads and paths of the valley.


func test_sites() -> void:
	for wanted: Array in [[&"emergence", 8], [&"evacuation", 3], [&"player_start", 1], [&"viewpoint", 6], [&"menu_view", 1], [&"supply", 6], [&"shelter", 6], [&"landmark", 6]]:
		check(world.get_sites(wanted[0]).size() >= int(wanted[1]), "%s sites: %d" % [wanted[0], world.get_sites(wanted[0]).size()])
	for site in world.get_sites(&"emergence"):
		var at := site.position
		var clear := 48.0 if site == world.get_sites(&"emergence")[0] else 40.0
		var closest := INF
		var list := world.get_blockers(at, clear)
		for o in range(0, list.size(), 6):
			closest = minf(closest, Vector2(list[o] - at.x, list[o + 1] - at.z).length() - maxf(list[o + 2], list[o + 3]))
		check(closest > clear, "%s is clear of buildings: one at %.0f m" % [site.name, closest])
		var low := INF
		var high := -INF
		for i in 32:
			var p := Vector2(at.x, at.z) + Vector2.from_angle(i * TAU / 16.0) * (clear * (0.5 if i < 16 else 1.0))
			check_eq(world.get_water_depth(p.x, p.y), 0.0, "%s is dry" % site.name)
			low = minf(low, world.get_height(p.x, p.y))
			high = maxf(high, world.get_height(p.x, p.y))
		check(high - low < 14.0, "%s is fairly level: %.1f m" % [site.name, high - low])
	var start := world.get_sites(&"player_start")[0].position
	var green := world.get_sites(&"emergence")[0].position
	check(Vector2(start.x - green.x, start.z - green.z).length() > 200.0 and Vector2(start.x - green.x, start.z - green.z).length() < 350.0, "the first view lies 200 to 350 m from the green")


## Whoever was caught wakes up at one of these places (PlayerExposure).
func test_nobody_wakes_up_in_a_wall() -> void:
	for kind: StringName in [&"shelter", &"viewpoint", &"evacuation", &"player_start"]:
		for site in world.get_sites(kind):
			var at := site.position
			var list := world.get_blockers(at, 1.0)
			for o in range(0, list.size(), 6):
				var d := Vector2(at.x - list[o], at.z - list[o + 1]).rotated(list[o + 4])
				check(absf(d.x) > list[o + 2] + 0.35 or absf(d.y) > list[o + 3] + 0.35, "%s (%s) at (%.0f, %.0f) stands in something solid" % [site.name, kind, at.x, at.z])
			var floor_ := world.get_floor_height(at.x, at.z)
			check(world.get_water_depth(at.x, at.z) < 0.4 or floor_ > world.get_height(at.x, at.z) + 0.5, "%s (%s) lies under water" % [site.name, kind])


func test_everyone_can_leave_by_road() -> void:
	var goals := world.get_sites(&"evacuation")
	for info in world.get_settlements():
		for goal in goals:
			var path := world.find_road_path(info.center, goal.position)
			if path.size() < 2:
				check(false, "no road from %s to %s" % [info.name, goal.name])
				continue
			var longest := 0.0
			var wet := 0
			for i in range(1, path.size()):
				longest = maxf(longest, path[i].distance_to(path[i - 1]))
				var p := path[i]
				if world.get_water_height(p.x, p.z) > world.get_floor_height(p.x, p.z) + 0.3:
					wet += 1
			check(longest < 420.0, "%s to %s without a gap: %.0f m" % [info.name, goal.name, longest])
			check(wet <= 1, "%s to %s stays dry: %d points under water" % [info.name, goal.name, wet])
			check(path[-1].distance_to(goal.position) < 60.0, "the road reaches %s" % goal.name)


func test_walk_graphs_are_connected() -> void:
	for info in world.get_settlements():
		var graph := world.get_walk_graph(info.index)
		check(graph != null and graph.points.size() > 2, "%s has paths" % info.name)
		if graph == null or graph.points.is_empty():
			continue
		var seen: Dictionary[int, bool] = {0: true}
		var open: Array[int] = [0]
		while not open.is_empty():
			for next in graph.neighbors(open.pop_back()):
				if not seen.has(next):
					seen[next] = true
					open.append(next)
		check(seen.size() >= graph.points.size() * 0.97, "%s: %d of %d points hang together" % [info.name, seen.size(), graph.points.size()])
		var drowned := 0
		for p in graph.points:
			if world.get_water_height(p.x, p.z) > p.y + 0.4:
				drowned += 1
		check(drowned == 0, "%s: %d points under water" % [info.name, drowned])


## Cars are parked half on the pavement: the ways lead round them, and round every house corner.
func test_walk_graphs_go_round_things() -> void:
	for info in world.get_settlements():
		var graph := world.get_walk_graph(info.index)
		var through := PackedStringArray()
		for i in graph.points.size():
			for next in graph.neighbors(i):
				if next < i:
					continue
				var a := graph.points[i]
				var b := graph.points[next]
				var list := world.get_blockers((a + b) * 0.5, a.distance_to(b) * 0.5)
				if not list.is_empty() and _runs_through(Vector2(a.x, a.z), Vector2(b.x, b.z), list):
					through.append("(%.0f, %.0f)" % [(a.x + b.x) * 0.5, (a.z + b.z) * 0.5])
		check(through.is_empty(), "%s: %d ways lead through something solid: %s" % [info.name, through.size(), " ".join(through.slice(0, 6))])


func _runs_through(a: Vector2, b: Vector2, boxes: PackedFloat32Array) -> bool:
	var n := maxi(int(a.distance_to(b) / 0.2), 1)
	for o in range(0, boxes.size(), 6):
		var middle := Vector2(boxes[o], boxes[o + 1])
		var from := (a - middle).rotated(boxes[o + 4])
		var to := (b - middle).rotated(boxes[o + 4])
		for k in n + 1:
			var p := from.lerp(to, float(k) / n).abs()
			if p.x < boxes[o + 2] - 0.02 and p.y < boxes[o + 3] - 0.02:
				return true
	return false


func test_doors_and_spots() -> void:
	var town := world.get_settlements()[0]
	check(world.get_doors(0).size() > 200, "%s has doors: %d" % [town.name, world.get_doors(0).size()])
	check(world.get_social_spots(0).size() > 60, "%s has places to be: %d" % [town.name, world.get_social_spots(0).size()])
	var inside := 0
	for door in world.get_doors(0):
		var list := world.get_blockers(door, 0.5)
		for o in range(0, list.size(), 6):
			var d := Vector2(door.x - list[o], door.z - list[o + 1]).rotated(list[o + 4])
			if absf(d.x) < list[o + 2] - 0.15 and absf(d.y) < list[o + 3] - 0.15:
				inside += 1
	check(inside < 8, "doors lead outside: %d do not" % inside)


## A colour that was not a number is stored as black, and whole heaps stood there like holes.
func test_nothing_built_is_black() -> void:
	for key: StringName in world.kit.meshes:
		var mesh := world.kit.meshes[key]
		var black := 0
		for surface in mesh.get_surface_count():
			for tint: Color in mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
				black += int(tint.r + tint.g + tint.b < 0.02)
		check_eq(black, 0, "%s has points without colour" % key)


## A hedge of cards over a plain body is a painted box: its body must wear leaves too.
func test_hedges_are_made_of_leaves() -> void:
	var plants := load("res://models/world/veg/plants.res") as WorldMeshLibrary
	for name: String in ["hedge_low_0:0", "hedge_0:0", "hedge_field_0:0", "hedge_low_0:1", "hedge_0:1", "hedge_field_0:1"]:
		var mesh := plants.mesh(StringName(name))
		check(mesh != null, "there is a %s" % name)
		if mesh == null:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var codes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var plain := 0
		var walls := AABB()
		var leafy := 0
		for i in codes.size():
			plain += int(codes[i].x > 7.5 and codes[i].x < 99.5)
			if codes[i].x > 131.5:
				walls = AABB(places[i], Vector3.ZERO) if leafy == 0 else walls.expand(places[i])
				leafy += 1
		check_eq(plain, 0, "%s has corners in a plain colour" % name)
		check(walls.size.x > 1.9 and walls.size.y > 0.75 and walls.size.z > 0.35, "the leaves of %s are a closed body: %s" % [name, walls.size])


func test_weak_phones_get_lighter_plots() -> void:
	for name: String in ["allotment_a", "allotment_b", "allotment_c"]:
		var kind := world.kit.names.find(name)
		var before := world.kit.light
		world.kit.light = false
		var full := world.kit.mesh_for(kind, 0)
		world.kit.light = true
		var twin := world.kit.mesh_for(kind, 0)
		world.kit.light = before
		var share := float(twin.surface_get_array_index_len(0)) / full.surface_get_array_index_len(0)
		check(share < 0.45, "%s has a lighter twin: %.0f %% of its triangles" % [name, share * 100.0])
		check(twin.get_aabb().size.distance_to(full.get_aabb().size) < 0.6, "%s and its twin are equally large" % name)


func test_queries_are_quick() -> void:
	var started := TestCase.work_clock()
	var sum := 0.0
	for i in 2000:
		sum += world.get_height(-300.0 + i * 0.37, 400.0 + i * 0.21)
	var each := (TestCase.work_clock() - started) / 2000.0
	check(each < 12.0 and sum > 0.0, "a height takes %.1f microseconds" % each)
	started = TestCase.work_clock()
	for i in 200:
		world.get_blockers(Vector3(-300.0 + i * 3.0, 0, 500.0), 20.0)
	each = (TestCase.work_clock() - started) / 200.0
	check(each < 160.0, "buildings around a point take %.0f microseconds" % each)
	started = TestCase.work_clock()
	for i in 100:
		world.has_line_of_sight(Vector3(-40, 90, 650), Vector3(-300.0 + i * 6.0, 75, 300.0))
	each = (TestCase.work_clock() - started) / 100.0
	check(each < 700.0, "a line of sight takes %.0f microseconds" % each)
