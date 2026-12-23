extends HumansCase
## Storm, invasion, evacuation and capture on the test ground, with a machine that is only a point.

func _modes() -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	for m in people.crowd.mode:
		out[m] = out.get(m, 0) + 1
	return out


func test_long_invasion_adds_up() -> void:
	await _start()
	await _live(10.0)
	var fake := _send_machine(Vector3(-150.0, 0.0, -150.0))
	var taken := 0
	var fled := 0
	for step in 90:
		var angle := step * 0.13
		fake.machine.global_position = Vector3(cos(angle) * 90.0, 0.0, sin(angle) * 90.0)
		await _live(4.0)
		fled = maxi(fled, _modes().get(CrowdState.Mode.FLEE, 0))
		if step % 3 == 1:
			var at := fake.machine.global_position
			taken += people.capture_along(at, at + Vector3(sin(step), 0.0, cos(step)) * 60.0, 9.0)
			Events.machine_weapon_fired.emit(fake.machine, at, at + Vector3(sin(step), 0.0, cos(step)) * 60.0)
	check(fled > 60, "people run (%d at once)" % fled)
	check(taken > 3, "the beam takes people (%d)" % taken)
	check_eq(people.get_captured_count(), taken, "as many taken as counted")
	check(people.get_evacuated_count() > 60, "people get out (%d)" % people.get_evacuated_count())
	check(people.get_panic_at(fake.machine.global_position, 160.0) >= 0.0, "panic has a value")
	_check_sum("after six minutes of invasion")
	print("invasion: %d taken, %d away, %d left, modes %s, longest step %d us" % [taken, people.get_evacuated_count(), people.get_active_count(), _modes(), slowest])


func test_rain_empties_the_street() -> void:
	await _start()
	await _live(40.0)
	var dry := people.crowd.count - people.crowd.inside_count
	Events.weather_changed.emit(&"rain")
	await _live(80.0)
	var wet := people.crowd.count - people.crowd.inside_count
	check(wet < dry * 0.7, "%d people out in the rain, %d before" % [wet, dry])


func test_storm_changes_the_day() -> void:
	await _start()
	await _live(5.0)
	var site := Game.world.get_sites(&"emergence")[0]
	var event := EmergenceEvent.new(site, Game.config.emergence_profile, true)
	Events.emergence_phase_changed.emit(event, EmergenceEvent.Phase.DARK_CLOUDS, 0)
	event.skip_to(EmergenceEvent.Phase.DARK_CLOUDS, 0.7)
	await _live(20.0)
	var looking := 0
	for i in people.crowd.count:
		if people.crowd.clip_of(i) in [people.crowd.clip_look_up, people.crowd.clip_point]:
			looking += 1
	check(looking > 25, "%d people look up at the clouds" % looking)
	event.skip_to(EmergenceEvent.Phase.LIGHTNING, 0.1)
	for n in 5:
		Events.emergence_strike.emit(event, n + 1, 26, site.position)
		await _live(4.0)
	check(people.count_in_radius(site.position, 40.0) < 12, "nobody stays under the lightning (%d)" % people.count_in_radius(site.position, 40.0))
	event.skip_to(EmergenceEvent.Phase.WAIT, 0.0)
	await _live(150.0)
	var ring := 0
	for i in people.crowd.people_in(site.position, 45.0):
		if people.crowd.mode[i] == CrowdState.Mode.WATCH:
			ring += 1
	check(ring > 30, "%d curious people stand round the place" % ring)
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.3)
	await _live(35.0)
	var near := 0
	for i in people.crowd.people_in(site.position, 40.0):
		if people.crowd.mode[i] > CrowdState.Mode.INSIDE:
			near += 1
	check(near < 8, "the place is empty when the ground opens (%d)" % near)
	_check_sum("after the storm")
	print("storm: %d looked up, %d in the ring, %d near at the end, modes %s" % [looking, ring, near, _modes()])
