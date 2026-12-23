extends MachineCase
## The rise of a machine: exactly on the timeline of its event, the same however one
## gets to a moment, and handed over standing.


func _site(index := 0) -> SiteInfo:
	return Game.world.get_sites(&"emergence")[index]


func _rise(site: SiteInfo) -> Array:
	var machine := director.spawn_machine(site.position, site.yaw) as Harrow
	return [machine, HarrowRise.new(machine.rig, Vector3(site.position.x, Game.world.get_height(site.position.x, site.position.z), site.position.z), site.yaw, machine.walk.get_stance(), 7)]


func test_the_body_climbs_without_falling_back_or_breaking_a_leg() -> void:
	var made := _rise(_site())
	var machine: Harrow = made[0]
	var rise: HarrowRise = made[1]
	var pose := HarrowPose.new()
	var highest := -INF
	var worst_slip := 0.0
	var worst_miss := 0.0
	var fastest := 0.0
	var last := INF
	var t := 0.0
	while t <= HarrowRise.SECONDS:
		rise.pose_at(t, pose)
		machine.rig.apply(pose, machine.model.skeleton.global_position, true)
		var h := rise.height_at(t)
		if h < highest - 0.001 and t < 114.0:
			check(false, "the body sinks at %.1f s" % t)
		highest = maxf(highest, h)
		if last != INF:
			fastest = maxf(fastest, absf(pose.yoke.origin.y - last) / STEP)
		last = pose.yoke.origin.y
		for i in 3:
			worst_miss = maxf(worst_miss, machine.rig.miss[i])
			var bite := HarrowRise.BURST[i] + HarrowRise.GRIP
			if t > bite and t < HarrowRise.STEP[i]:
				worst_slip = maxf(worst_slip, pose.feet[i].origin.distance_to(rise.bites[i].origin))
		if not pose.yoke.is_finite():
			check(false, "broken pose at %.1f s" % t)
		t += STEP
	check(worst_slip == 0.0, "a biting foot slides %.3f m" % worst_slip)
	check(worst_miss < 0.02, "a leg is %.3f m too short" % worst_miss)
	check(fastest < 6.0, "the body jumps at %.1f m/s" % fastest)
	check_near(rise.height_at(0.0), -27.6, 0.01, "it starts deep below")
	check(rise.height_at(120.0) > 28.0, "it ends standing")


func _watch(event: EmergenceEvent) -> MachineEmergence:
	return director.get_emergence(event)


func test_a_rise_entered_at_40_per_cent_shows_that_moment() -> void:
	var event := Emergence.begin_primary(_site())
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.4)
	await get_tree().process_frame
	await get_tree().process_frame
	var seen := _watch(event)
	var t := seen.get_seconds()
	check_near(t, 48.0, 0.3, "seconds into the rise")
	check(seen.machine.visible, "the machine is there")
	check(director.get_machines().is_empty(), "but does not operate yet")
	var expected := HarrowPose.new()
	seen.rise.pose_at(seen.get_shown_seconds(), expected)
	check(seen.pose.yoke.is_equal_approx(expected.yoke), "the body is where the timeline has it")
	for i in 2:  # two of three feet have bitten by now
		check(seen.pose.feet[i].origin.is_equal_approx(seen.rise.bites[i].origin) or i == 1 and t < HarrowRise.BURST[1] + HarrowRise.GRIP + 0.3, "foot %d holds" % i)


func test_the_rise_takes_120_seconds_and_hands_over_without_a_jump() -> void:
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 60
	var event := Emergence.begin_primary(_site())
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.97)
	var started := event.event_time
	var seen := _watch(event)
	var before := Vector3.ZERO
	var guard := 0
	while director.get_machines().is_empty() and guard < 2000:
		before = seen.pose.yoke.origin
		await get_tree().physics_frame
		guard += 1
	Engine.time_scale = 1.0
	check_near(event.event_time - started, 3.6, 0.02, "the last three per cent")
	check_near(event.rise_ended_at - event.rise_started_at, 3.6, 0.02, "length of the phase as skipped")
	check_eq(director.get_machines().size(), 1, "one machine operates")
	var machine := director.get_machines()[0] as Harrow
	check(machine.shown.yoke.origin.distance_to(before) < 0.5, "it stands %.2f m from the last moment of the rise" % machine.shown.yoke.origin.distance_to(before))
	var feet: Array[Vector3] = []
	for foot in machine.shown.feet:
		feet.append(foot.origin)
	await wait_physics(20)
	for i in 3:
		check(machine.walk.steps[i].state != HarrowStep.State.PLANTED or machine.shown.feet[i].origin.distance_to(feet[i]) < 0.001, "foot %d slides after the hand-over" % i)
	check(absf(machine.shown.yoke.origin.y - before.y) < 0.8, "the deck keeps its height")
	check(gap_under_feet(machine) < 0.6, "feet are %.2f m off the ground" % gap_under_feet(machine))


func test_finished_events_leave_craters_and_standing_machines() -> void:
	var sites := Game.world.get_sites(&"emergence")
	for i in 2:
		var event := Emergence.begin_primary(sites[i]) if i == 0 else Emergence.begin_remote(sites[i])
		event.skip_to(EmergenceEvent.Phase.COMPLETE)
	check_eq(director.get_machines().size(), 2, "both machines stand at once")
	for i in 2:
		var at := sites[i].position
		var machine := director.get_machines()[i] as Harrow
		check(machine.global_position.distance_to(at) < 8.0, "machine %d stands at its site" % i)
		check(machine.operating and machine.visible, "machine %d operates" % i)
		check(gap_under_feet(machine) < 0.6, "feet of machine %d are %.2f m off the ground" % [i, gap_under_feet(machine)])
		var deep := Game.world.get_height(at.x + 31.0, at.z) - Game.world.get_height(at.x, at.z)
		check(deep > 6.0, "crater %d is %.1f m deep" % [i, deep])
		check(machine.lamps.power[0] > 0.9, "its lamps burn")


func test_the_ground_is_opened_once_and_given_back() -> void:
	var event := Emergence.begin_primary(_site())
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.5)
	await get_tree().process_frame
	var ground := _watch(event).ground
	check(ground.is_open(), "the hole is open in the middle of the rise")
	event.skip_to(EmergenceEvent.Phase.COMPLETE)
	check(not ground.is_open(), "the hole is closed at the end")


func test_dust_pours_in_real_time_as_it_does_after_a_skip() -> void:
	var event := Emergence.begin_primary(_site())
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var seen := _watch(event)
	seen.set_process(false)
	var before := director.fx.born
	var t := seen.get_shown_seconds()
	while t < 40.0:
		seen.show_moment(t, 1.0 / 30.0)
		t += 1.0 / 30.0
	var slowly := director.fx.born - before
	check(slowly > 80, "a rise watched from the start has its pillar of dust: %d puffs in 40 s" % slowly)
	check(slowly < 400, "and does not drown in it: %d" % slowly)
	before = director.fx.born
	seen.show_moment(75.0, 0.0)
	var at_once := director.fx.born - before
	check(at_once > 12 and at_once < 120, "after a skip the dust of the last seconds hangs there: %d" % at_once)
