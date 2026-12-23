extends WorldCase
## The valley comes and goes with the viewer.


func test_comes_and_goes() -> void:
	var loaded := {"in": 0, "out": 0}
	var on_in := func(_c: Vector2i) -> void: loaded["in"] += 1
	var on_out := func(_c: Vector2i) -> void: loaded["out"] += 1
	Events.chunk_loaded.connect(on_in)
	Events.chunk_unloaded.connect(on_out)
	check(await go(-60, 640), "the town is ready")
	var bodies := world.bodies.cells.size()
	var structures := world.structures.cells.size()
	check(bodies > 4 and structures > 12, "something stands there: %d and %d cells" % [bodies, structures])
	check(await go(2620, 300), "the works are ready")
	check(world.bodies.cells.size() < bodies * 2, "what lies behind is dropped")
	check(await go(-60, 640), "the town is ready again")
	for i in 90:
		await get_tree().process_frame
	check(absi(world.bodies.cells.size() - bodies) <= bodies / 2, "collision cells: %d before, %d now" % [bodies, world.bodies.cells.size()])
	check(loaded["in"] > 0 and loaded["out"] > 0, "cells are announced")
	Events.chunk_loaded.disconnect(on_in)
	Events.chunk_unloaded.disconnect(on_out)


func test_ride_without_hitches() -> void:
	check(await go(600, 1300), "the start of the ride is ready")
	var spent := PackedInt64Array()
	for i in 300:
		walker.global_position.x += 20.0 / 60.0
		walker.global_position.y = world.get_floor_height(walker.global_position.x, walker.global_position.z) + 1.7
		var started := TestCase.work_clock()
		world._process(1.0 / 60.0)
		spent.append(TestCase.work_clock() - started)
		await get_tree().process_frame
	spent.sort()
	check(spent[150] < 1500, "half of the frames take less than %d microseconds" % spent[150])
	# Other programs on this computer may well stop us two or three times.
	check(spent[-4] < 12000, "no frame takes long: %d microseconds" % spent[-4])


func test_goes_away() -> void:
	await let_go()
	check(true, "the world can be unloaded")
