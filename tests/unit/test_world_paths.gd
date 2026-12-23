extends WorldCase
## People close to the player find their way: round fences, out of every garden.


func test_paths_go_round_fences() -> void:
	check(await go(-190.0, 440.0), "Chapel Rise is there")
	await _settle()
	var map := world.get_world_3d().navigation_map
	var runs := _runs_near(walker.global_position, 60.0)
	check(runs.size() / 8 > 20, "there are fences to try: %d" % (runs.size() / 8))
	var tried := 0
	var through := 0
	for o in range(0, runs.size(), 8 * 3):
		var a := Vector2(runs[o], runs[o + 2])
		var b := Vector2(runs[o + 3], runs[o + 5])
		var across := (b - a).normalized().orthogonal() * 2.2
		var mid := (a + b) * 0.5
		var path := _path(map, mid - across, mid + across)
		if path.size() < 2 or path[-1].distance_to(Vector3(mid.x + across.x, path[-1].y, mid.y + across.y)) > 1.2:
			continue
		tried += 1
		for i in path.size() - 1:
			for q in range(0, runs.size(), 8):
				if Geometry2D.segment_intersects_segment(Vector2(path[i].x, path[i].z), Vector2(path[i + 1].x, path[i + 1].z), Vector2(runs[q], runs[q + 2]), Vector2(runs[q + 3], runs[q + 5])) != null:
					through += 1
	check(tried > 8, "ways from one side to the other: %d" % tried)
	check_eq(through, 0, "steps that lead through a fence")


## The cells of the map are baked one by one: where one ends, the next has to go on.
func test_cells_join_at_their_borders() -> void:
	var info := world.get_settlements()[0]
	check(await go(info.center.x, info.center.z), "%s is there" % info.name)
	await _settle()
	var map := world.get_world_3d().navigation_map
	var nav := world.navigation
	var tried := 0
	var lost := PackedStringArray()
	for key: int in nav.regions():
		for next: int in [key + 1, key + nav.side()]:
			if not nav.has_cell(next):
				continue
			var along := Vector2(0, 1) if next == key + 1 else Vector2(1, 0)
			for k in range(2, int(nav.cell), 3):
				var mid := nav.corner(next) + along * k
				var a := mid - along.orthogonal().abs() * 1.5
				var b := mid + along.orthogonal().abs() * 1.5
				# Farther out a garden may have its gate in a cell that is not there.
				if mid.distance_to(Vector2(info.center.x, info.center.z)) > 150.0 or not _is_open(nav, key, a) or not _is_open(nav, next, b):
					continue
				tried += 1
				var path := _path(map, a, b)
				if path.is_empty() or Vector2(path[-1].x - b.x, path[-1].z - b.y).length() > 0.7:
					lost.append("%s" % mid)
	check(tried > 80, "ways across a border: %d" % tried)
	check(lost.is_empty(), "%d of %d ways end at the border: %s" % [lost.size(), tried, " ".join(lost.slice(0, 8))])


func _is_open(nav: NavLayer, key: int, at: Vector2) -> bool:
	var p := Vector3(at.x, world.get_floor_height(at.x, at.y), at.y)
	return NavigationServer3D.region_get_closest_point(nav.regions()[key], p).distance_to(p) < 0.6


## A body walks along many paths of the town: whatever is solid has to be on the map.
func test_paths_touch_nothing_solid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var body := CapsuleShape3D.new()
	body.radius = 0.22
	body.height = 1.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1 | 2 | 64
	for spot: Vector2 in [Vector2(-6.3, 665.6), Vector2(163.3, 585.9)]:
		check(await go(spot.x, spot.y), "%s is there" % spot)
		await _settle()
		var map := world.get_world_3d().navigation_map
		var space := world.get_world_3d().direct_space_state
		var steps := 0
		var touched := PackedStringArray()
		for k in 40:
			var there := spot + Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
			var path := _path(map, spot, there)
			for i in path.size() - 1:
				var n := maxi(int(path[i].distance_to(path[i + 1]) / 0.3), 1)
				for j in n:
					var p := path[i].lerp(path[i + 1], float(j) / n)
					if absf(p.x - spot.x) > 80.0 or absf(p.z - spot.y) > 80.0:
						continue
					steps += 1
					query.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, world.get_floor_height(p.x, p.z) + 1.05, p.z))
					if not space.intersect_shape(query, 1).is_empty():
						touched.append("(%.0f, %.0f)" % [p.x, p.z])
		check(steps > 1500, "steps walked from %s: %d" % [spot, steps])
		check(touched.size() <= steps / 1000, "%d of %d steps bump into something: %s" % [touched.size(), steps, " ".join(touched.slice(0, 8))])


func test_no_garden_is_sealed() -> void:
	for place: int in [0, 4]:
		var info := world.get_settlements()[place]
		check(await go(info.center.x, info.center.z), "%s is there" % info.name)
		await _settle()
		var sealed := PackedStringArray()
		var tried := 0
		# On a busy computer the map may still be taking cells in: ask twice.
		for attempt in 2:
			sealed.clear()
			tried = 0
			for door in world.get_doors(place):
				var at := Vector3(door.x, world.get_height(door.x, door.z), door.z)
				if at.distance_to(walker.global_position) > 130.0:
					continue
				tried += 1
				if not _reaches_street(at, world.get_walk_graph(place)):
					var near := NavigationServer3D.map_get_closest_point(world.get_world_3d().navigation_map, at)
					sealed.append("(%.1f, %.1f), map %.1f m away" % [at.x, at.z, near.distance_to(at)])
			if sealed.is_empty():
				break
			await _settle()
		check(tried > 15, "%s: %d doors tried" % [info.name, tried])
		check(sealed.is_empty(), "%s: no way to the street from %d of %d doors: %s" % [info.name, sealed.size(), tried, " ".join(sealed.slice(0, 12))])


func _reaches_street(at: Vector3, graph: WalkGraph) -> bool:
	var goal := graph.points[0]
	for p in graph.points:
		if p.distance_squared_to(at) < goal.distance_squared_to(at):
			goal = p
	var path := NavigationServer3D.map_get_path(world.get_world_3d().navigation_map, at, goal, true, 1)
	return not path.is_empty() and Vector2(path[-1].x - goal.x, path[-1].z - goal.z).length() < 2.0


## People ask for a way in the cells near them only: it has to be the way they would get from all.
func test_near_cells_are_enough() -> void:
	var info := world.get_settlements()[0]
	check(await go(info.center.x, info.center.z), "%s is there" % info.name)
	await _settle()
	var map := world.get_world_3d().navigation_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var longer := PackedStringArray()
	for i in 60:
		var a := Vector2(info.center.x, info.center.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10.0, 60.0)
		var b := a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(15.0, 50.0)
		var from := Vector3(a.x, world.get_height(a.x, a.y), a.y)
		var to := Vector3(b.x, world.get_height(b.x, b.y), b.y)
		var near := NavigationServer3D.map_get_path(map, from, to, true, NavLayer.layers_between(from, to))
		if absf(_length(near) - _length(_path(map, a, b))) > 1.0 or near.is_empty():
			longer.append("%s to %s" % [a, b])
	check(longer.size() <= 1, "%d of 60 ways differ: %s" % [longer.size(), " ".join(longer.slice(0, 5))])


func test_pieces_are_large_convex_and_whole() -> void:
	# A floor of 6 x 6 squares with a hole of 2 x 2, two triangles to a square.
	var mesh := NavigationMesh.new()
	var points := PackedVector3Array()
	for z in 7:
		for x in 7:
			points.append(Vector3(x, 0.02 * x, z))
	mesh.vertices = points
	for z in 6:
		for x in 6:
			if x in [2, 3] and z in [2, 3]:
				continue
			var a := z * 7 + x
			mesh.add_polygon(PackedInt32Array([a, a + 1, a + 8]))
			mesh.add_polygon(PackedInt32Array([a, a + 8, a + 7]))
	NavPieces.join(mesh)
	check(mesh.get_polygon_count() <= 10, "64 triangles become %d pieces" % mesh.get_polygon_count())
	var area := 0.0
	var dents := 0
	for i in mesh.get_polygon_count():
		var ring := PackedVector2Array()
		for corner in mesh.get_polygon(i):
			ring.append(Vector2(points[corner].x, points[corner].z))
		for k in ring.size():
			var double := ring[k - 1].cross(ring[k])
			area += double * 0.5
			if (ring[k] - ring[k - 1]).cross(ring[(k + 1) % ring.size()] - ring[k]) < -0.001:
				dents += 1
	check(absf(absf(area) - 32.0) < 0.01, "they cover the same ground: %.2f of 32 square metres" % absf(area))
	check(dents == 0, "corners that point inward: %d" % dents)


func test_a_trodden_fence_opens_the_way() -> void:
	check(await go(-190.0, 440.0), "Chapel Rise is there")
	await _settle()
	var map := world.get_world_3d().navigation_map
	var runs := _runs_near(walker.global_position, 60.0)
	var best := PackedVector2Array()
	var gain := 0.0
	for o in range(0, runs.size(), 8):
		var a := Vector2(runs[o], runs[o + 2])
		var b := Vector2(runs[o + 3], runs[o + 5])
		var across := (b - a).normalized().orthogonal() * 2.2
		var mid := (a + b) * 0.5
		var long := _length(_path(map, mid - across, mid + across))
		if long > gain and long < 200.0:
			gain = long
			best = PackedVector2Array([mid - across, mid + across])
	check(gain > 12.0, "a fence that forces a detour: %.0f m" % gain)
	var spot := (best[0] + best[1]) * 0.5
	world.apply_impact(Vector3(spot.x, world.get_height(spot.x, spot.y), spot.y), 5.0, 1.0, &"foot")
	var until := Time.get_ticks_msec() + 20000
	var now := gain
	while Time.get_ticks_msec() < until and now > gain * 0.7:
		await wait_physics(10)
		now = _length(_path(map, best[0], best[1]))
	check(now < gain * 0.7, "the way got shorter: %.0f m instead of %.0f m" % [now, gain])


func _path(map: RID, from: Vector2, to: Vector2) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(map, Vector3(from.x, world.get_height(from.x, from.y), from.y), Vector3(to.x, world.get_height(to.x, to.y), to.y), true, 1)


func _length(path: PackedVector3Array) -> float:
	var sum := 0.0
	for i in path.size() - 1:
		sum += path[i].distance_to(path[i + 1])
	return sum


## Navigation is not among the things the game waits for: first the cells must be baked,
## then the map takes them in by a thread of its own.
func _settle() -> void:
	var nav := world.navigation
	var at := walker.global_position
	var until := Time.get_ticks_msec() + 30000
	var missing := true
	while missing and Time.get_ticks_msec() < until:
		await get_tree().process_frame
		missing = false
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var key := int((at.z + dz * 128.0 + WorldData.HALF) / 128.0) * 64 + int((at.x + dx * 128.0 + WorldData.HALF) / 128.0)
				if nav.wants(key) and ViewLayer.gap(at, nav.corner(key), nav.cell) < 135.0 and not nav.has_cell(key):
					missing = true
	var map := world.get_world_3d().navigation_map
	var calm := Time.get_ticks_msec()
	var last := -1
	while Time.get_ticks_msec() < until and Time.get_ticks_msec() - calm < 700:
		await get_tree().process_frame
		var now := NavigationServer3D.map_get_iteration_id(map)
		if now != last:
			last = now
			calm = Time.get_ticks_msec()


func _runs_near(at: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for dz: float in [-1.0, 0.0, 1.0]:
		for dx: float in [-1.0, 0.0, 1.0]:
			var key := int((at.z + dz * 128.0 + WorldData.HALF) / 128.0) * 64 + int((at.x + dx * 128.0 + WorldData.HALF) / 128.0)
			var runs := world.bodies.solid_runs(key)
			for o in range(0, runs.size(), 8):
				if Vector2(runs[o] - at.x, runs[o + 2] - at.z).length() < radius:
					out.append_array(runs.slice(o, o + 8))
	return out
