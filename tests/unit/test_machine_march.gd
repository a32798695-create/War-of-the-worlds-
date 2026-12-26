extends TestCase
## The player's machine in a whole session on the stage: what stick and buttons do, the march with
## its goals, the others, the cameras, and coming back to a saved moment.

const STEP := 1.0 / 60.0

var session: GameSession
var will: MachineWill


func after_each() -> void:
	for axis: int in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		_axis(axis, 0.0)
	if is_instance_valid(session):
		session.queue_free()
		await wait_physics(2)
	Emergence.reset()
	Settings.set_value(&"gameplay", &"machine_view", 0)
	Game.resume_state = {}
	Game.on_test_ground = false
	Game.mode = Game.Mode.HUMAN
	Game.chapter = &"prologue"
	Game.set_phase(Game.Phase.MENU)


func _start(chapter: StringName, at_once := true) -> void:
	Game.on_test_ground = true
	Game.mode = Game.Mode.TRIPOD
	Game.chapter = chapter
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	await wait_physics(3)
	will = Game.player as MachineWill
	if at_once:
		will.skip_film()
		await wait_physics(2)


func _again() -> void:
	var state: Dictionary = bytes_to_var(var_to_bytes(session.save_state()))
	var chapter := Game.chapter
	session.queue_free()
	await wait_physics(2)
	Emergence.reset()
	Game.resume_state = state
	await _start(chapter)


func _axis(axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await wait_physics(1)


func _story() -> MachineStory:
	return get_tree().get_first_node_in_group(&"story") as MachineStory


func test_the_march_leads_from_goal_to_goal() -> void:
	await _start(&"march")
	var story := _story()
	check(will.is_in_control(), "the machine stands and is the player's")
	check_eq(story.goal, &"walk", "first it finds its legs")
	check(not story.title.is_empty() and not story.detail.is_empty(), "in words")
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait_physics(120)
	check(will.get_speed() > 1.5, "the stick sets it going: %.1f m/s" % will.get_speed())
	story.record.distance = MachineStory.LEGS + 1.0
	await wait_physics(40)
	check_eq(story.goal, &"call", "then it calls")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _tap(&"machine_horn")
	check(will.horn.is_sounding(), "the horn sounds")
	story._after_call()
	check_eq(story.goal, &"town", "then the town")
	story._time = MachineStory.TOWN_PATIENCE + 1.0
	await wait_physics(40)
	check_eq(story.goal, &"works", "then the works")
	check_eq(story.get_goals().size(), 1, "which lie somewhere")
	story.set_goal(&"light")
	story._lit = MachineStory.LIGHT_SECONDS
	await wait_physics(40)
	check_eq(story.goal, &"others", "a fire calls the others")
	story._time = MachineStory.OTHERS_PATIENCE + 1.0
	await wait_physics(40)
	check_eq(story.goal, &"note", "and then the last note")
	will.horn.waits.fill(0.0)
	will.horn.since = INF
	will.horn.choose(&"long")
	await _tap(&"machine_horn")
	check(not will.is_in_control(), "with it the machine is let go")
	check_eq(will.view.film, MachineView.Film.END, "and somebody films the end")
	story._end = MachineStory.LAST_SECONDS
	await wait_physics(2)
	check_eq(Game.outcome, &"done", "the day ends well")
	for key: String in ["people", "evacuated", "taken", "warned", "time", "distance", "steps", "houses", "burnt", "others"]:
		check(Game.stats.has(key), "the result knows %s" % key)


func test_a_march_goes_on_where_it_was_left() -> void:
	await _start(&"march")
	var story := _story()
	story.set_goal(&"town")
	story.record.distance = 321.0
	will.driver.heading += 0.7
	will.horn.choose(&"long")
	await _tap(&"machine_lamps")
	will.powers.breath = 0.4
	will.powers.scan_wait = 9.0
	var heading := will.driver.heading
	var others := story.company.fellows.size()
	await _again()
	story = _story()
	check(will.is_in_control(), "the machine is the player's again")
	check_eq(story.goal, &"town", "with the same goal")
	check_near(story.record.distance, 321.0, 2.0, "the same way behind it")
	check_near(angle_difference(will.driver.heading, heading), 0.0, 0.02, "looking the same way")
	check_eq(will.get_horn_signal().id, &"long", "the same signal chosen")
	check(not (will.get_machine() as Harrow).lamps.lit, "lamps as they were")
	check(will.powers.breath < 0.6 and will.powers.scan_wait > 5.0, "and as tired as before")
	check_eq(story.company.fellows.size(), others, "with the same company")
	check(not (will.get_machine() as Harrow).thinking, "nobody else steers it")


func test_a_march_begins_in_the_street_and_nobody_has_to_wait() -> void:
	await _start(&"march", false)
	check_eq(will.view.film, MachineView.Film.OPEN, "one sees the town first")
	check(not (will.get_machine() as Harrow).lamps.lit, "and a dark machine over it")
	check(will.view.cinema.kind in MachineCinema.FIRST, "from the street: %s" % will.view.cinema.kind)
	await wait_physics(int(MachineWill.OPENS * 60.0) + 20)
	check_eq(will.view.film, MachineView.Film.WAKE, "then it wakes")
	check((will.get_machine() as Harrow).lamps.lit, "with its lamps")
	await wait_physics(int(MachineWill.WAKES * 60.0))
	check(will.is_in_control(), "and is the player's")


func test_a_finger_on_the_glass_ends_the_opening() -> void:
	await wait_physics(1)
	_finger(0, true)
	await _start(&"march", false)
	await wait_physics(30)
	check(not will.is_in_control(), "the finger that has pressed Begin may stay where it is")
	_finger(0, false)
	await wait_physics(5)
	check(not will.is_in_control(), "and leave the glass")
	_finger(0, true)
	await wait_physics(2)
	check(will.is_in_control(), "a new one says that somebody cannot wait")
	check((will.get_machine() as Harrow).lamps.lit, "with the lamps lit")
	_finger(0, false)


func _finger(index: int, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = Vector2(400, 300)
	touch.pressed = down
	Input.parse_input_event(touch)
	Input.flush_buffered_events()


func test_a_rising_can_be_left_half_way() -> void:
	await _start(&"rising")
	check(not will.is_in_control() and will.get_machine() == null, "it still rises")
	check_eq(will.view.film, MachineView.Film.RISE, "and is filmed")
	check(will.save_state().is_empty(), "there is no machine to keep yet")
	await _again()
	check(not will.is_in_control(), "after coming back it rises on")
	Emergence.primary.skip_to(EmergenceEvent.Phase.COMPLETE)
	await wait_physics(int(MachineWill.WAKES * 60.0) + 20)
	check(will.is_in_control(), "it wakes, and then it is the player's")
	check_eq(_story().goal, &"walk", "and the march begins")


func test_the_last_note_can_be_sounded_again_after_a_break() -> void:
	await _start(&"march")
	_story().set_goal(&"note")
	will.horn.choose(&"long")
	await _tap(&"machine_horn")
	check(not will.is_in_control(), "the day is ending")
	await _again()
	check(will.is_in_control(), "after a break the machine is the player's")
	check_eq(_story().goal, &"note", "and the note is still to be sounded")


func test_every_place_sends_up_its_rockets_once() -> void:
	await _start(&"quiet")
	var beacons := _story().beacons
	var town: SettlementInfo = null
	for place in Game.world.get_settlements():
		if place.radius >= MachineBeacons.SMALLEST and (town == null or place.radius > town.radius):
			town = place
	check(town != null, "the stage has a place with people")
	beacons.sent.clear()
	beacons.rockets.clear()
	var machine := will.get_machine() as Harrow
	machine.start_at(town.center + Vector3(town.radius + 100.0, 0.0, 0.0), PI * 0.5)
	will.driver.take(PI * 0.5)
	will.view.face(PI * 0.5)
	beacons._look = 0.0
	beacons.advance(0.1, machine)
	check(beacons.sent.has(town.index) and not beacons.rockets.is_empty(), "%s has seen it" % town.name)
	var highest := 0.0
	var first := beacons.rockets[0]
	for k in int((MachineBeacons.FIRST.y + MachineBeacons.CLIMBS + 1.0) * 30.0):
		beacons.advance(1.0 / 30.0, machine)
		highest = maxf(highest, first.at.y - first.from.y)
	check(highest > MachineBeacons.HEIGHT * 0.95, "the star hangs %.0f m above the roofs" % highest)
	check(Vector2(first.from.x - town.center.x, first.from.z - town.center.z).length() < town.radius, "it was lit in the place")
	var seen := (first.at - will.view.camera.global_position) * will.view.camera.global_basis
	check(absf(atan2(seen.x, -seen.z)) < 0.8, "and it is before the player's eyes")
	for k in 45:
		beacons.advance(1.0, machine)
	check(beacons.rockets.is_empty(), "it burns out, and nobody sends another one")
	await _again()
	check(_story().beacons.sent.has(town.index), "not even after a break")


func test_the_storm_has_left_fires_that_are_not_the_machines_doing() -> void:
	await _start(&"march")
	var embers := _story().embers
	var machine := will.get_machine() as Harrow
	var near := Game.world.get_settlements()[0]
	for place in Game.world.get_settlements():
		if place.radius > near.radius:
			near = place
	machine.start_at(near.center, 0.0)
	embers.lit.clear()
	embers._due = 0.0
	for k in 40:
		embers.advance(0.5, machine, _story().record, _story().columns, _story())
	check(embers.lit.get(near.index, 0) >= 1, "%d houses of %s burn" % [embers.lit.get(near.index, 0), near.name])
	check_eq(_story().record.burnt, 0, "and nobody blames the machine for it")
	for k in 60:
		embers.advance(30.0, machine, _story().record, _story().columns, _story())
	check(embers.lit.get(near.index, 0) <= MachineEmbers.MOST, "but the town does not burn down by itself")
	var were := embers.lit.duplicate()
	await _again()
	check_eq(_story().embers.lit, were, "nor does it begin anew after a break")


func test_the_quiet_valley_has_company_and_no_goals() -> void:
	await _start(&"quiet")
	check(will.is_in_control(), "the machine stands there")
	var story := _story()
	check_eq(story.goal, &"free", "it may go where it likes")
	story._time = 20.0
	await wait_physics(40)
	check(story.title.is_empty(), "and soon nobody says anything any more")


func test_every_view_sees_the_machine_from_outside_the_ground() -> void:
	await _start(&"quiet")
	_axis(JOY_AXIS_LEFT_Y, -0.7)
	var world := Game.world
	for mode: StringName in MachineView.MODES:
		will.view.set_mode(mode)
		check_eq(will.view.get_mode(), mode, "the view is chosen")
		var lowest := INF
		var inside := 0
		for i in 240:
			will.view.pitch = 0.5 * sin(i * 0.05)
			await wait_physics(1)
			var at := will.view.camera.global_position
			lowest = minf(lowest, at.y - world.get_height(at.x, at.z))
			var near := world.get_blockers(at, 20.0)
			for k in range(0, near.size(), 6):
				inside += int(at.y < near[k + 5] and HarrowFooting.distance_to_box(at.x, at.z, near, k) <= 0.0)
		check(lowest > 0.9, "%s: never under the ground (%.1f m above it)" % [mode, lowest])
		if mode != &"eyes":
			check_eq(inside, 0, "%s: never inside a house" % mode)


func test_no_leg_covers_what_is_looked_at_from_the_crown() -> void:
	await _start(&"quiet")
	var machine := will.get_machine() as Harrow
	will.view.set_mode(&"eyes")
	var free := 0
	var nearest := INF
	for k in 24:
		will.view.yaw = TAU * k / 24.0
		will.view.pitch = -0.12
		will.view.settle()
		var least := _nearest_leg(machine, will.view.camera)
		nearest = minf(nearest, least)
		free += int(least > 0.05)
	check(free == 24, "the middle of the picture is free in %d of 24 directions, the nearest leg stands %.2f rad beside it" % [free, nearest])
	will.view.set_mode(&"behind")


## Angle between the middle of the picture and the nearest edge of a leg, below 0 when it is covered.
func _nearest_leg(machine: Harrow, camera: Camera3D) -> float:
	var least := INF
	for leg in HarrowRig.LEGS:
		for k in 60:
			var p := machine.rig.hip[leg].lerp(machine.rig.knee[leg], k / 20.0) if k < 20 else machine.rig.knee[leg].lerp(machine.shown.feet[leg].origin, (k - 20) / 40.0)
			var way := p - camera.global_position
			least = minf(least, way.angle_to(-camera.global_basis.z) - 1.3 / maxf(way.length(), 1.4))
	return least


func test_the_player_changes_the_distance() -> void:
	await _start(&"quiet")
	var view := will.view
	view.set_mode(&"behind")
	Settings.set_value(&"gameplay", &"machine_distance", 1.0)
	await wait_physics(5)
	var near := view.camera.global_position.distance_to(will.global_position)
	view.magnify(-0.6)
	await wait_physics(5)
	check(view.camera.global_position.distance_to(will.global_position) > near + 20.0, "two fingers move the camera away")
	view.magnify(3.0)
	check(float(Settings.get_value(&"gameplay", &"machine_distance")) >= 0.5, "but not into the machine")
	Settings.set_value(&"gameplay", &"machine_distance", 1.0)


func test_a_fellow_comes_and_answers() -> void:
	await _start(&"quiet")
	var story := _story()
	story.company.settle(PackedVector2Array([Vector2(330.0, -330.0)]))
	var fellow := story.company.fellows[-1]
	var far := fellow.machine.global_position.distance_to(will.global_position)
	check(not fellow.machine.thinking, "it has no will of its own")
	will.horn.choose(&"gather")
	var answered := [0]
	will.horn.answered.connect(func(_other: Harrow) -> void: answered[0] += 1)
	await _tap(&"machine_horn")
	check_eq(fellow.does, MachineFellow.Does.COME, "gathered, it comes")
	Engine.time_scale = 4.0
	await wait_physics(60 * 16)
	Engine.time_scale = 1.0
	check(answered[0] >= 1, "it answers")
	check(fellow.machine.global_position.distance_to(will.global_position) < far - 40.0, "and is on its way: %.0f of %.0f m" % [fellow.machine.global_position.distance_to(will.global_position), far])
