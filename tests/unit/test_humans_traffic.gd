extends HumansCase
## People and cars: nobody is ever run over, and somebody gets out of a car that is left behind.


func _street() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in people.initial:
		if people.crowd.mode[i] == CrowdState.Mode.STAND or people.crowd.mode[i] == CrowdState.Mode.WALK or people.crowd.mode[i] == CrowdState.Mode.CHAT:
			out.append(i)
	return out


func test_people_jump_aside() -> void:
	await _start()
	await _live(4.0)
	var jumped := 0
	var stuck := 0
	for who in _street().slice(0, 40):
		var at := people.crowd.where(who)
		var from := at + Vector3(24, 0, 0)
		# A car at 12 m/s that would hit this person in the middle, asked four times a second.
		var car := from
		var closest := INF
		for tick in 14:
			people.make_way(car, car + Vector3(-28, 0, 0), 1.1, 28.0 / 12.0)
			await _live(0.25)
			car.x -= 3.0
			var now := people.crowd.where(who)
			if absf(now.x - car.x) < 2.4 and people.crowd.mode[who] > CrowdState.Mode.INSIDE:
				closest = minf(closest, absf(now.z - car.z))
		if closest > 1.1:
			jumped += 1
		else:
			stuck += 1
	check(jumped > 20 and stuck == 0, "%d jumped aside or were gone, %d did not" % [jumped, stuck])


func test_those_beside_the_road_stay_there() -> void:
	await _start()
	await _live(4.0)
	var who := _street()[0]
	var at := people.crowd.where(who)
	var before := people.crowd.fear[who]
	people.make_way(at + Vector3(20, 0, 3.0), at + Vector3(-20, 0, 3.0), 1.1, 2.0)
	check(people.crowd.mode[who] != CrowdState.Mode.FLEE and people.crowd.fear[who] == before, "a car that passes by frightens nobody")
	check_eq(people.make_way(at + Vector3(20, 0, 3.0), at + Vector3(20, 0, 3.1), 1.1, 2.0), 0, "one that stands even less")


func test_somebody_gets_out_of_a_car() -> void:
	await _start()
	await _live(1.0)
	var crowd := people.crowd
	var indoors := 0
	for i in people.initial:
		indoors += int(crowd.mode[i] == CrowdState.Mode.INSIDE)
	check(indoors > 0, "somebody is indoors: %d" % indoors)
	var at := Vector3(12, 0, 34)
	at.y = Game.world.get_floor_height(at.x, at.z)
	var near := people.count_in_radius(at, 1.0)
	var who := people.traffic.step_out(at, 0.5, 0.9)
	check(who >= 0, "somebody was in it")
	check_eq(people.count_in_radius(at, 1.0), near + 1, "and stands beside it now")
	var after := 0
	for i in people.initial:
		after += int(crowd.mode[i] == CrowdState.Mode.INSIDE)
	check_eq(after, indoors - 1, "one of those who were indoors")
	await _live(6.0)
	check(crowd.where(who).distance_to(at) > 4.0, "and runs: %.1f m" % crowd.where(who).distance_to(at))
	check_eq(people.get_active_count() + people.evacuated + people.captured, people.initial, "nobody is counted twice")
