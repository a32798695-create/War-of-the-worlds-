extends WorldCase
## What machines do to the valley, and whether it survives saving and streaming.


func test_state_survives_saving() -> void:
	check(await go(-150, 480), "the street is ready")
	# A walk down a street with gardens and through a wood, with the beam on.
	for i in 40:
		var p := Vector2(-54.0 - i * 6.0, 556.0 - i * 4.6)
		world.apply_impact(Vector3(p.x, world.get_height(p.x, p.y), p.y), 1.8, 1.0, &"foot")
		if i % 3 == 0:
			world.apply_impact(Vector3(p.x + 14.0, world.get_height(p.x + 14.0, p.y) + 1.0, p.y), 1.2, 1.0, &"beam")
	for i in 20:
		world.apply_impact(Vector3(-1518.0 + i * 3.0, world.get_height(-1518.0 + i * 3.0, -694.0), -694.0), 2.2, 1.0, &"foot")
	await wait_physics(3)
	var state: Dictionary
	var started := TestCase.work_clock()
	for i in 10:
		state = world.save_state()
	var each := (TestCase.work_clock() - started) / 10.0
	check(each < 1000.0, "saving takes %.0f microseconds" % each)
	var bytes := var_to_bytes(state)
	check(bytes.size() < 14000, "the state has %d bytes" % bytes.size())
	for list: String in ["trees", "fences", "burnt", "moved", "marks"]:
		check((state[list] as Variant).size() > 0, "%s were hit" % list)
	var other := await load_world()
	other.load_state(bytes_to_var(bytes) as Dictionary)
	var again := other.save_state()
	for key: String in state:
		if key == "fires":
			check_eq((again[key] as PackedFloat32Array).size(), (state[key] as PackedFloat32Array).size(), "number of fires")
		else:
			check(again[key] == state[key], "%s comes back as it was" % key)
	var tree: int = (state["trees"] as PackedInt32Array)[0]
	var key := world.trees.damage_key(tree)
	check(other.damage.cell(key).trees.has(tree), "a felled tree stays down")
	check_near(other.scars.press_at(-54.0, 556.0), world.scars.press_at(-54.0, 556.0), 0.02, "footprints are back")
	other.load_state({})
	other.load_state({"map": 1})
	check(other.damage.cell(key).trees.has(tree), "an empty or foreign state changes nothing")
	other.queue_free()
	await get_tree().process_frame


## A house under the ray: it burns through, stands a while, comes down, and from then on it is
## a ruin for everybody: drawn, felt, seen over, saved.
func test_a_house_that_burns_through_comes_down() -> void:
	var row := 7350  # a terraced house in the town
	var t := world.data.tables
	check(world.kit.can_fall((t["object_kind"] as PackedInt32Array)[row]), "there is a ruin for this kind")
	var place := WorldImpacts.transform_at(t["object_xform"], row * 12)
	var key := WorldImpacts.key_at(place.origin.x, place.origin.z)
	check(await go(place.origin.x + 14.0, place.origin.z + 14.0), "the street is ready")
	var box := StructureBuilder.cell_of(place.origin.x, place.origin.z)
	var over := place.origin + Vector3.UP * 4.6
	var through := place.basis.z.normalized() * 10.0
	check(not world.has_line_of_sight(over - through, over + through), "it hides what is behind it")
	var roof := felt(place.origin.x, place.origin.z)
	var said: Array[Vector3] = []
	var listen := func(_place: Transform3D, size: Vector3, _burnt: float) -> void: said.append(size)
	Events.building_fell.connect(listen)
	for i in 9:
		world.apply_impact(place.origin + place.basis.x * (i % 3 - 1.0) + Vector3.UP * 3.0, 2.6, 0.8, &"beam")
	check_near(world.damage.cell(key).burnt.get(row, 0.0), 1.0, 0.001, "it has burnt through")
	check(said.is_empty() and not world.damage.cell(key).fallen.has(row), "and still stands")
	world.impacts.follow(place.origin, WorldImpacts.STANDS.y + 1.0)
	check_eq(said.size(), 1, "then it comes down once")
	check(world.damage.cell(key).fallen.has(row), "and is known to have fallen")
	await wait_physics(2)
	check(felt(place.origin.x, place.origin.z) < roof - 2.0, "nothing solid is left where its roof was")
	check(world.has_line_of_sight(over - through, over + through), "one sees over it")
	world.impacts.bring_down(row)
	Events.building_fell.disconnect(listen)
	check_eq(said.size(), 1, "it does not fall twice")
	var ruin: StructureBuilder.Payload = world.structures.build(box)
	var at := ruin.rows.find(row)
	check(at >= 0 and ruin.spots[at].w < -1000.0, "the ruin is part of its cell and never drawn alone")
	check(ruin.strips != null, "and throws a shadow")
	for i in 400:
		await get_tree().process_frame
		if not world.structures._singles.has(row) and world.structures._stale.is_empty():
			break
	check(not world.structures._singles.has(row), "the sinking house is gone in the end")
	var state := world.save_state()
	check((state["fallen"] as PackedInt32Array).has(row), "a saved game knows")
	var other := await load_world()
	other.load_state(bytes_to_var(var_to_bytes(state)) as Dictionary)
	check(other.damage.cell(key).fallen.has(row), "and brings the ruin back")
	check(other.has_line_of_sight(over - through, over + through), "as low as it was")
	# A game saved before houses could fall: one that had burnt through falls soon.
	state.erase("fallen")
	var older := await load_world()
	older.load_state(state)
	check(not older.damage.cell(key).fallen.has(row), "an older game has it standing")
	older.impacts.follow(place.origin, WorldImpacts.STANDS.y + 1.0)
	check(older.damage.cell(key).fallen.has(row), "but not for long")
	other.queue_free()
	older.queue_free()
	await get_tree().process_frame


func test_lists_do_not_grow_without_end() -> void:
	for i in 3000:
		world.memory.note_tree(i, Vector3(1, 0, 0))
		world.memory.note_fence(i, 1.0)
		world.memory.note_mark(Vector3(i * 9.0, 0, 0), 2.0, 0.5, 0.0)
	var state := world.save_state()
	check_eq((state["trees"] as PackedInt32Array).size(), WorldMemory.TREES, "trees kept")
	check_eq((state["trees"] as PackedInt32Array)[-1], 2999, "the newest entry is the last")
	check_eq((state["marks"] as PackedVector4Array).size(), WorldMemory.MARKS, "marks kept")
	check(var_to_bytes(state).size() < 14000, "the state stays small: %d bytes" % var_to_bytes(state).size())
	world.memory = WorldMemory.new(world)


func test_impacts_are_cheap() -> void:
	check(await go(-150, 480), "the street is ready")
	var spent := PackedInt64Array()
	for i in 60:
		var started := TestCase.work_clock()
		var p := Vector2(-160.0 - i * 1.1, 470.0 - i * 1.7)
		world.apply_impact(Vector3(p.x, world.get_height(p.x, p.y) + 1.0, p.y), 1.4, 1.0, &"beam")
		spent.append(TestCase.work_clock() - started)
		await get_tree().process_frame
	spent.sort()
	check(spent[-3] < 6000, "a touch of the beam takes up to %d microseconds" % spent[-3])


## What the Tripod's cinema camera asks, not to end up in a crown.
func test_trees_are_told_until_they_fall() -> void:
	check(await go(-150, 480), "the street is ready")
	var here := walker.global_position
	var before := world.get_trees(here, 60.0)
	check(before.size() > 10 and before.size() % 5 == 0, "%d trees stand near by" % (before.size() / 5))
	for k in range(0, before.size(), 5):
		check(Vector2(before[k] - here.x, before[k + 1] - here.z).length() < 60.0 and before[k + 2] > 0.4 and before[k + 2] < 14.0, "a crown of %.1f m" % before[k + 2])
		check(before[k + 4] - before[k + 3] >= ValleyWorld.SHRUB and before[k + 4] - before[k + 3] < 40.0, "a tree of %.1f m" % (before[k + 4] - before[k + 3]))
	var row := -1
	for k in range(0, before.size(), 5):
		var at := Vector3(before[k], before[k + 3], before[k + 1])
		if world.get_trees(at, 1.5).size() == 5:
			row = k
			world.apply_impact(at, 1.8, 1.0, &"foot")
			break
	check(row >= 0, "a tree stands by itself")
	check(world.get_trees(Vector3(before[row], 0.0, before[row + 1]), 1.5).is_empty(), "a felled tree is no longer told of")
	var started := TestCase.work_clock()
	for i in 20:
		world.get_trees(here, 40.0)
	var each := (TestCase.work_clock() - started) / 20.0
	check(each < 1500.0, "asking takes %.0f microseconds" % each)


## For the ears: what burns within a circle, the nearest first, and louder the more there is of it.
func test_fires_are_told_the_nearest_first() -> void:
	check(await go(-150, 480), "the street is ready")
	var here := Vector3(-150.0, 60.0, 480.0)
	var fires := world.impacts.fires
	fires.fires.clear()
	check(world.get_fires(here, 300.0).is_empty(), "nothing burns yet")
	for x: float in [40.0, 12.0, 90.0, 500.0]:
		fires.add(here + Vector3(x, 0.0, 0.0), Vector3(3.0, 1.0, 3.0), 60.0, 100.0)
	fires.add(here + Vector3(0.0, 0.0, 60.0), Vector3(0.9, 0.5, 0.9), 60.0, 100.0)
	for fire in fires.fires:
		fire.age = 10.0
	var heard := world.get_fires(here, 300.0)
	check_eq(heard.map(func(f: Vector4) -> int: return roundi(here.distance_to(Vector3(f.x, f.y, f.z)))), [12, 40, 60, 90], "in this order, and none beyond the circle")
	check(heard[0].w > heard[2].w and heard[0].w <= 1.0 and heard[2].w > 0.2, "a house is louder than a bush (%.2f and %.2f)" % [heard[0].w, heard[2].w])
	fires.fires[1].age = 57.0
	check(world.get_fires(here, 300.0)[0].w < 0.1, "one that dies down grows quiet")
	fires.fires[1].age = 61.0
	check_eq(world.get_fires(here, 300.0).size(), 3, "and is silent when only smoke is left")
	fires.fires.clear()
