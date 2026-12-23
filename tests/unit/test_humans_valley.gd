extends HumansCase
## The real village from an ordinary afternoon to its last hour, as somebody on the green would see it.

const PLACE := 0


## Who is out of doors in the village, and what they do.
func _scene(title: String) -> Dictionary:
	var crowd := people.crowd
	var out := {"out": 0, "chat": 0, "up": 0, "flee": 0, "leave": 0, "hide": 0, "watch": 0}
	for i in crowd.people_in(Game.world.get_settlements()[PLACE].center, 380.0):
		if crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		out.out += 1
		match crowd.mode[i]:
			CrowdState.Mode.CHAT:
				out.chat += 1
			CrowdState.Mode.FLEE:
				out.flee += 1
			CrowdState.Mode.LEAVE:
				out.leave += 1
			CrowdState.Mode.HIDE, CrowdState.Mode.COWER:
				out.hide += 1
			CrowdState.Mode.WATCH:
				out.watch += 1
		if crowd.clip_of(i) in [crowd.clip_look_up, crowd.clip_point, crowd.clip_shield]:
			out.up += 1
	print("%-24s %s  away %d taken %d, script %.2f ms, longest %.1f" % [title, out, people.get_evacuated_count(), people.get_captured_count(), spent * 0.001 / maxi(steps, 1), slowest * 0.001])
	spent = 0
	slowest = 0
	steps = 0
	return out


## Where people gather: not on the road, and not in the wall of a house. And who sits, sits on a bench.
func test_talks_and_benches() -> void:
	await _start(false)
	var on_road := {}
	var spots := {}
	for here in people.crowd.places:
		for spot in here.spots:
			if spot.capacity > 1:
				spots[spot.kind] = int(spots.get(spot.kind, 0)) + 1
				if not CrowdPlace.is_off_road(spot.position):
					on_road[spot.kind] = int(on_road.get(spot.kind, 0)) + 1
	print("places to talk: ", spots, ", on asphalt: ", on_road)
	check(int(on_road.get(&"corner", 0)) == 0, "corners on the road")
	check(int(spots.get(&"corner", 0)) > 40, "enough corners left: %d" % int(spots.get(&"corner", 0)))
	await _live(100.0)
	var talking := 0
	var in_the_way := 0
	var in_walls := 0
	var seats := {}
	var sitting := 0
	for i in people.crowd.count:
		var at := people.crowd.where(i)
		if people.crowd.mode[i] == CrowdState.Mode.CHAT:
			talking += 1
			in_the_way += 0 if CrowdPlace.is_off_road(at) else 1
			in_walls += 0 if CrowdFear.is_free(at) else 1
		elif people.crowd.mode[i] == CrowdState.Mode.SIT:
			sitting += 1
			var bench := people.crowd.places[people.crowd.home[i]].spots[people.crowd.goal[i]]
			# Whoever is just sitting down still moves back onto the seat.
			var seat := (people.crowd.target_of(i) - bench.position).rotated(Vector3.UP, -bench.yaw)
			seats["%d %d %d" % [people.crowd.home[i], people.crowd.goal[i], signf(seat.x)]] = true
			check(absf(absf(seat.x) - 0.36) < 0.05 and absf(seat.z) < 0.12, "somebody sits beside a bench: %s" % seat)
	print("%d talk, %d of them on asphalt, %d in a wall; %d sit" % [talking, in_the_way, in_walls, sitting])
	check(in_the_way < maxi(talking * 0.04, 1), "talks on the road: %d of %d" % [in_the_way, talking])
	check(in_walls <= talking / 100, "talks in a wall: %d of %d" % [in_walls, talking])
	check(sitting >= 4, "people on benches: %d" % sitting)
	check_eq(seats.size(), sitting, "everybody has a seat of their own")


func test_village_through_the_day() -> void:
	await _start(false)
	await _live(90.0)
	var calm := _scene("afternoon")
	check(calm.out > 250, "%d people are out in the village" % calm.out)
	check(calm.chat > 30, "%d of them stand and talk" % calm.chat)
	var site := Game.world.get_sites(&"emergence")[0]
	var event := EmergenceEvent.new(site, Game.config.emergence_profile, true)
	Events.emergence_phase_changed.emit(event, EmergenceEvent.Phase.DARK_CLOUDS, 0)
	event.skip_to(EmergenceEvent.Phase.DARK_CLOUDS, 0.6)
	await _live(40.0)
	var dark := _scene("dark clouds")
	check(dark.up > 25, "%d look up" % dark.up)
	event.skip_to(EmergenceEvent.Phase.YELLOW_CLOUDS, 0.5)
	await _live(45.0)
	var yellow := _scene("yellow clouds, wind")
	check(yellow.out < calm.out * 0.85, "people go in when the wind rises (%d of %d)" % [yellow.out, calm.out])
	event.skip_to(EmergenceEvent.Phase.LIGHTNING, 0.2)
	for n in 8:
		Events.emergence_strike.emit(event, n + 1, 26, site.position)
		await _live(4.0)
	_scene("lightning")
	event.skip_to(EmergenceEvent.Phase.WAIT, 0.0)
	await _live(120.0)
	_scene("silence")
	event.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.4)
	await _live(30.0)
	_scene("ground opens")
	event.skip_to(EmergenceEvent.Phase.COMPLETE, 0.0)
	var fake := _send_machine(site.position)
	var graph := Game.world.get_walk_graph(PLACE)
	# Always the same walk, down to the last houses in the south, however many points the ways have.
	var way := graph.find_path(site.position, graph.points[graph.nearest_point(Vector3(97.0, 80.0, 925.0))])
	var left := 0
	for minute in 8:
		for step in 15:
			fake.machine.global_position = way[mini((minute * 15 + step) * way.size() / 120, way.size() - 1)]
			await _live(4.0)
			if step % 5 == 4:
				var at := fake.machine.global_position
				people.capture_along(at, at + Vector3(sin(step + minute), 0.0, cos(step + minute)) * 70.0, 8.0)
		left = _scene("invasion, minute %d" % (minute + 1)).out
	# People already live while the session waits for its workers, so no two days are the same: 110 to 170 of
	# 500 are left. When something keeps them from getting away it is more than two thirds.
	check(left < calm.out * 0.5, "the streets are quiet at the end (%d of %d)" % [left, calm.out])
	check(people.get_evacuated_count() > 150, "%d people got out" % people.get_evacuated_count())
	_check_sum("at the end of the village")
