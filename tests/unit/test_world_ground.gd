extends WorldCase
## Heights, water and craters of the valley.


func test_height_is_what_the_picture_shows() -> void:
	# The shader reads 16-bit samples every two metres and lays two triangles over each cell.
	var image := load("res://resources/world/height.webp") as Image
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	for i in 400:
		var c := rng.randi_range(0, 4094)
		var r := rng.randi_range(0, 4094)
		var f := Vector2(rng.randf(), rng.randf())
		var at := Vector2(c + f.x, r + f.y) * 2.0 - Vector2(4096, 4096)
		var corner_ := func(dc: int, dr: int) -> float:
			var p := image.get_pixel(c + dc, r + dr)
			return (roundf(p.r * 255.0) + roundf(p.g * 255.0) * 256.0) / 65535.0 * 500.0 + 20.0
		var a: float = corner_.call(0, 0)
		var d: float = corner_.call(1, 1)
		var shown := 0.0
		if f.x > f.y:
			var e: float = corner_.call(1, 0)
			shown = a + (e - a) * f.x + (d - e) * f.y
		else:
			var e: float = corner_.call(0, 1)
			shown = a + (e - a) * f.y + (d - e) * f.x
		if world.ground.paved(at.x, at.y) == WorldGround.Paved.NONE:
			worst = maxf(worst, absf(world.get_height(at.x, at.y) - shown))
	check_near(worst, 0.0, 0.02, "largest difference between queries and picture")


func test_collision_matches_height() -> void:
	for place: Vector2 in [Vector2(-60, 640), Vector2(-900, -2000), Vector2(1980, -700)]:
		check(await go(place.x, place.y), "%s gets ready" % place)
		var worst := 0.0
		for i in 24:
			var p := place + Vector2.from_angle(i * 0.7) * (4.0 + i * 1.7)
			var y := world.get_height(p.x, p.y)
			var hit := felt(p.x, p.y)
			# Roofs lie above the ground.
			if hit < y + 0.6:
				worst = maxf(worst, absf(hit - y))
		check(worst < 0.16, "ground feels like it looks at %s: off by %.3f m" % [place, worst])


func test_water_runs_downhill() -> void:
	var count := 0
	while world.data.tables.has("stream_%d" % count):
		var line: PackedFloat32Array = world.data.tables["stream_%d" % count]
		var before := INF
		var wrong := 0
		var dry := 0
		for i in range(0, line.size(), 2):
			var level := world.get_water_height(line[i], line[i + 1])
			if level == WorldProvider.NO_WATER:
				dry += 1
				continue
			if level > before + 0.12:
				wrong += 1
			before = minf(before, level)
		check_eq(wrong, 0, "places where stream %d climbs" % count)
		check(dry * 2 < line.size() * 0.06, "stream %d has water all along: %d of %d places dry" % [count, dry, line.size() / 2])
		count += 1
	check(count >= 5, "the river and at least four streams, got %d" % count)


func test_crater() -> void:
	var site := world.get_sites(&"emergence")[2]
	var at := site.position
	var flat := world.get_height(at.x, at.z)
	var outside := world.get_height(at.x + 60.0, at.z)
	var id := world.open_ground(at, 20.0)
	check(id >= 0, "a hole opens")
	world.set_crater(id, 7.0, 1.5)
	check_near(world.get_height(at.x, at.z), flat - 7.0, 0.05, "depth of the bowl")
	check(world.get_height(at.x + 20.0, at.z) > world.data.ground(at.x + 20.0, at.z) + 1.2, "a rim is thrown up")
	check_near(world.get_height(at.x + 60.0, at.z), outside, 0.001, "ground far from it stays")
	check_eq(world.scars.open_holes().size(), 1, "one open hole")
	world.close_ground(id)
	check_eq(world.scars.open_holes().size(), 0, "closed again")
	check_near(world.get_height(at.x, at.z), flat - 7.0, 0.05, "the crater stays")


func test_far_craters_in_one_frame() -> void:
	check(await go(-60, 640), "start is ready")
	var sites := world.get_sites(&"emergence")
	var before := PackedFloat32Array()
	var ids: Array[int] = []
	for i: int in [3, 4, 5]:
		var at := sites[i].position
		before.append(world.get_height(at.x, at.z))
		var id := world.open_ground(at, 18.0)
		world.set_crater(id, 8.0, 1.2)
		ids.append(id)
	check(ids.min() >= 0, "three holes at once")
	for k in 3:
		var at := sites[k + 3].position
		check(Vector2(at.x + 60.0, at.z - 640.0).length() > 400.0, "site %d lies far away" % (k + 3))
		check_near(world.get_height(at.x, at.z), before[k] - 8.0, 0.05, "depth at once")
	var goal := sites[4].position
	check(await go(goal.x + 25.0, goal.z), "the far place gets ready")
	check_near(felt(goal.x, goal.z), before[1] - 8.0, 0.2, "the bowl can be walked on")
	var holed := world.terrain.patch_count()
	check(holed > 40, "the ground is drawn")
	for id in ids:
		world.close_ground(id)
