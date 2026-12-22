extends TestCase
## The people: counting, questions of the other teams, places they may stand in, clips that do not skate.

var session: GameSession
var people: CrowdPopulation


func _start(on_test_ground := true) -> void:
	Game.chapter = &"free_roam"
	Game.on_test_ground = on_test_ground
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	people = Game.population as CrowdPopulation


func after_each() -> void:
	if is_instance_valid(session):
		session.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	session = null
	people = null
	Game.on_test_ground = false
	Game.set_phase(Game.Phase.MENU)
	Game.chapter = &"prologue"


## Let the crowd live without waiting for pictures.
func _live(seconds: float) -> void:
	for step in int(seconds * 30.0):
		people._process(1.0 / 30.0)
		if step % 300 == 0:
			await get_tree().process_frame


func _check_sum(when: String) -> void:
	check_eq(people.get_active_count() + people.get_evacuated_count() + people.get_captured_count(), people.get_initial_count(), "nobody is lost " + when)
	var here := 0
	for i in people.crowd.count:
		if people.crowd.mode[i] != CrowdState.Mode.GONE:
			here += 1
	check_eq(here, people.get_active_count(), "as many people as are counted " + when)


func test_everybody_is_counted() -> void:
	await _start()
	check(people.get_initial_count() > 100, "somebody lives here")
	check_eq(people.get_active_count(), people.get_initial_count(), "everybody is there")
	_check_sum("at first")
	await _live(20.0)
	_check_sum("on a calm day")
	var spots := people.get_hotspots(3)
	check(spots.size() == 3 and int(spots[0].count) >= int(spots[1].count), "largest group first")
	var at: Vector3 = spots[0].position
	check(people.count_in_radius(at, 90.0) > 5, "people around the largest group")
	check(people.find_nearest(at, 90.0) != Vector3.INF, "somebody is near")
	check_eq(people.find_nearest(Vector3(560.0, 0.0, -560.0), 20.0), Vector3.INF, "nobody in the corner of the map")
	var taken := people.capture_along(at + Vector3(-15.0, 1.0, 0.0), at + Vector3(15.0, 1.0, 0.0), 12.0)
	check(taken > 0, "the beam takes somebody")
	check_eq(people.get_captured_count(), taken, "as many as it said")
	_check_sum("after the beam")
	people.rally(at, 120.0)
	await _live(8.0)
	_check_sum("after a shout")


func test_nobody_in_walls_or_water() -> void:
	await _start()
	var bad := 0
	for round in 12:
		await _live(5.0)
		for i in people.crowd.count:
			if people.crowd.mode[i] > CrowdState.Mode.INSIDE and people.crowd.goal[i] < 0 and not CrowdFear.is_free(people.crowd.where(i)):
				bad += 1
	check(float(bad) / (12.0 * people.crowd.count) < 0.004, "%d of %d looks found somebody in a wall or in water" % [bad, 12 * people.crowd.count])


func test_saved_and_back() -> void:
	await _start()
	await _live(6.0)
	var at: Vector3 = people.get_hotspots(1)[0].position
	var taken := people.capture_along(at - Vector3(20.0, 0.0, 0.0), at + Vector3(20.0, 0.0, 0.0), 14.0)
	var before := Time.get_ticks_usec()
	var state := people.save_state()
	var cost := Time.get_ticks_usec() - before
	check(cost < 6000, "saving took %d us" % cost)
	check(var_to_bytes(state).size() < 6000, "%d bytes to save" % var_to_bytes(state).size())
	await after_each()
	await _start()
	check_eq(people.get_captured_count(), 0, "a new game starts with everybody")
	people.load_state(bytes_to_var(var_to_bytes(state)))
	check_eq(people.get_captured_count(), taken, "those taken stay taken")
	_check_sum("after loading")
	await _live(3.0)
	_check_sum("a little later")
	people.load_state({})
	_check_sum("after an empty save")


## A standing foot must move back as fast as the body moves on.
func test_steps_do_not_skate() -> void:
	var cast: CivCast = load(CrowdPopulation.CAST)
	var skeleton := cast.make_skeleton()
	add_child(skeleton)
	for c in cast.clip_names.size():
		var info := cast.clip_table[c]
		if info.w <= 0.0:
			continue
		var frames := int(info.y)
		var slip := 0.0
		var count := 0
		for side: String in ["l", "r"]:
			var ball := skeleton.find_bone("ball_" + side)
			var last := Vector3.INF
			var low := INF
			for f in frames:
				low = minf(low, _joint(cast, int(info.x) + f, ball).y)
			for f in frames + 1:
				var at := _joint(cast, int(info.x) + f % frames, ball)
				at.z -= info.w * f / frames
				if last != Vector3.INF and at.y < low + 0.007 and last.y < low + 0.007:
					slip += Vector2(at.x - last.x, at.z - last.z).length() / (info.z / frames)
					count += 1
				last = at
		check(count > 3, "%s puts its feet down" % cast.clip_names[c])
		# One frame of a run is a tenth of the step; a little of what this measures is the foot rolling over the ball.
		var pace := info.w / info.z
		check(slip / maxf(count, 1.0) < 0.06 + 0.07 * pace, "%s slides %.2f m/s at %.1f m/s" % [cast.clip_names[c], slip / maxf(count, 1.0), pace])


## Place of a joint in a frame of the motion picture.
func _joint(cast: CivCast, row: int, bone: int) -> Vector3:
	var rest := Vector3.ZERO
	var b := bone
	while b >= 0:
		rest += cast.bone_offsets[b]
		b = cast.bone_parents[b]
	var out := Vector3.ZERO
	for axis in 3:
		var texel := cast.motion.get_pixel(bone * 3 + axis, row)
		out[axis] = texel.r * rest.x + texel.g * rest.y + texel.b * rest.z + texel.a
	return out
