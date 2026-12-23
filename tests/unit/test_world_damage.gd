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
	var started := Time.get_ticks_usec()
	for i in 10:
		state = world.save_state()
	var each := (Time.get_ticks_usec() - started) / 10.0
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
		var started := Time.get_ticks_usec()
		var p := Vector2(-160.0 - i * 1.1, 470.0 - i * 1.7)
		world.apply_impact(Vector3(p.x, world.get_height(p.x, p.y) + 1.0, p.y), 1.4, 1.0, &"beam")
		spent.append(Time.get_ticks_usec() - started)
		await get_tree().process_frame
	spent.sort()
	check(spent[-3] < 6000, "a touch of the beam takes up to %d microseconds" % spent[-3])
