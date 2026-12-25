extends HumansCase
## Falling, being helped up, and crouching in a shelter.


func _runners(number: int) -> PackedInt32Array:
	var crowd := people.crowd
	var out := PackedInt32Array()
	for i in crowd.count:
		if crowd.mode[i] > CrowdState.Mode.INSIDE and crowd.home[i] == 0:
			out.append(i)
			if out.size() == number:
				break
	return out


func test_somebody_helps_up() -> void:
	await _start()
	await _live(5.0)
	var crowd := people.crowd
	var helped := 0
	var tried := 0
	var closest := INF
	for round_ in 40:
		var at := Vector3(-60.0 + round_ * 5.0, 0.0, 70.0 + round_ % 5 * 6.0)
		if not CrowdTogether._is_open(at, at + Vector3(0.0, 0.0, 7.5)) or not CrowdFear.is_free(at + Vector3(0.0, 0.0, 7.0)):
			continue
		at.y = Game.world.get_floor_height(at.x, at.z)
		tried += 1
		var pair := _runners(2)
		for k in 2:
			crowd.put_down(pair[k], at + Vector3(0.0, 0.0, 7.0 * k), 0.3)
			crowd.mode[pair[k]] = CrowdState.Mode.FLEE
			crowd.fear[pair[k]] = 0.8
			crowd.temper[pair[k]] = CrowdFear.Temper.HELPER if k == 1 else CrowdFear.Temper.STEADY
		crowd._trip(pair[0], at)
		for step in 200:
			crowd.advance(1.0 / 30.0, 30)
			if crowd.clip_of(pair[1]) == crowd.clip_help and crowd.mode[pair[0]] == CrowdState.Mode.FALL:
				closest = minf(closest, crowd.where(pair[1]).distance_to(crowd.where(pair[0])))
				helped += 1
				break
	print("helped %d of %d times, %.2f m away" % [helped, tried, closest])
	check(tried > 4 and helped >= tried * 0.8, "helped %d of %d times" % [helped, tried])
	check(closest < 1.2, "helpers stand %.2f m away" % closest)


func test_shelter_fills_and_empties() -> void:
	await _start(false)
	var crowd := people.crowd
	check(crowd.shelters.size() > 0, "shelters known: %d" % crowd.shelters.size())
	var used := 0
	var down := 0
	var roofed := 0
	for s in mini(crowd.shelters.size(), 5):
		var middle := crowd.shelters[s].position
		var group := _runners(14)
		var threat := middle + Vector3(0.0, 0.0, -160.0)
		for k in group.size():
			var at := middle + Vector3(sin(k * 2.4), 0.0, cos(k * 2.4)) * (9.0 + k)
			at.y = Game.world.get_floor_height(at.x, at.z)
			crowd.put_down(group[k], at, 0.0)
			crowd.mode[group[k]] = CrowdState.Mode.FLEE
			crowd.fear[group[k]] = 0.8
			crowd.scare[group[k]] = threat
			crowd.safe[group[k]] = 400.0
			crowd._find_shelter(group[k], at)
		for step in 240:
			crowd.advance(1.0 / 30.0, 30)
		var here := 0
		for i in group:
			if crowd.legs[i] == CrowdTogether.SHELTERED and crowd.mode[i] == CrowdState.Mode.COWER:
				here += 1
				roofed += 1 if Game.world.is_sheltered(crowd.where(i) + Vector3.UP) else 0
				check(CrowdFear.is_free(crowd.where(i)), "somebody crouches in a wall")
		print("%s (%.0f m wide): %d of 14 inside" % [crowd.shelters[s].name, crowd.shelters[s].radius, here])
		down += here
		used += 1 if here > 0 else 0
		for i in group:
			crowd.fear[i] = 0.0
			crowd.scare[i] = Vector3.INF
	print("%d shelters used by %d people, %d of them under a roof" % [used, down, roofed])
	check(used >= 3, "shelters used: %d" % used)
	crowd.dread.fill(0.0)
	for step in 2400:
		crowd.advance(1.0 / 30.0, 30)
	var left := 0
	for i in crowd.count:
		left += 1 if crowd.legs[i] == CrowdTogether.SHELTERED and crowd.mode[i] == CrowdState.Mode.COWER else 0
	check(left == 0, "%d people never came out again" % left)


## Two who come straight at each other pass side by side, and so does one who meets the player.
func test_people_step_aside() -> void:
	await _start()
	await _live(1.0)
	var crowd := people.crowd
	var player := Game.player
	var nearest := func(a: int, b: int, seconds: float) -> float:
		var closest := INF
		for step in int(seconds * 30.0):
			people._process(1.0 / 30.0)
			var one := people.avatars.find(a)
			var other := player.global_position if b < 0 else people.avatars.find(b).global_position
			closest = minf(closest, Vector2(one.global_position.x - other.x, one.global_position.z - other.z).length())
		return closest
	var tried := 0
	for round_ in 12:
		var pair := _runners(2)
		var middle := player.global_position + Vector3(5.0, 0.0, 0.0).rotated(Vector3.UP, round_ * TAU / 12.0)
		var way := Vector3(3.6, 0.0, 0.0).rotated(Vector3.UP, round_ * TAU / 12.0 + PI * 0.5)
		if not CrowdTogether._is_open(middle - way, middle + way):
			continue
		tried += 1
		for k in 2:
			var from := middle + way * (1.0 - 2.0 * k)
			crowd.put_down(pair[k], from, 0.0)
			crowd.mode[pair[k]] = CrowdState.Mode.FLEE
			crowd.go(pair[k], from - way * 2.0, 3.0, crowd.clip_run[0])
			crowd.wake_in(pair[k], 9.0)
		people._process(0.12)
		var closest: float = nearest.call(pair[0], pair[1], 1.9)
		check(closest > 0.5, "%d: they pass %.2f m apart" % [round_, closest])
		await _live(1.0)
		check(people.drawing.aside.of(pair[0]) == Vector2.ZERO, "and are back on their way")
	check(tried > 2, "open ground for %d tries" % tried)
	var alone := _runners(1)[0]
	var start := player.global_position + Vector3(0.0, 0.0, 4.0)
	crowd.put_down(alone, start, 0.0)
	crowd.mode[alone] = CrowdState.Mode.WALK
	crowd.go(alone, start - Vector3(0.0, 0.0, 8.0), 1.4, crowd.gait[alone])
	crowd.wake_in(alone, 9.0)
	people._process(0.12)
	var past: float = nearest.call(alone, -1, 5.0)
	check(past > 0.55 and past < 1.2, "somebody passes the player at %.2f m" % past)


## Looking out for each other costs next to nothing, also in the thick of a crowd.
func test_stepping_aside_is_cheap() -> void:
	await _start()
	await _live(1.0)
	var crowd := people.crowd
	var eye := Game.player.global_position
	var keys := PackedInt64Array()
	for i in _runners(CrowdAside.PEOPLE):
		var at := eye + Vector3(sin(i * 2.4), 0.0, cos(i * 2.4)) * (1.0 + i % 9)
		crowd.put_down(i, at, 0.0)
		crowd.go(i, eye + (eye - at), 3.0, crowd.clip_run[0])
		keys.append((int(at.distance_to(eye) * 1000.0) << 13) + i)
	keys.sort()
	crowd.advance(0.05, 0)
	var began := Time.get_ticks_usec()
	for round_ in 50:
		people.drawing.aside.update(keys, 30.0, 0.1)
	var took := (Time.get_ticks_usec() - began) / 50.0
	print("%d people look out for each other in %.0f microseconds, ten times a second" % [keys.size(), took])
	check(took < 2500.0, "takes %.0f microseconds" % took)


## Somebody who gave up their place to help another keeps no hold on any place, whoever calls them next.
func test_who_helps_books_no_place() -> void:
	await _start()
	var crowd := people.crowd
	var here: CrowdPlace
	var who := -1
	for i in crowd.count:
		here = crowd.places[crowd.home[i]]
		if crowd.mode[i] > CrowdState.Mode.INSIDE and here.spots.size() > 3:
			who = i
			break
	check(who >= 0, "somebody is out of doors")
	crowd._release_spot(who)
	crowd._errand(who, 0, CrowdDaily.Plan.CHAT)
	crowd.startle(who, crowd.where(who) + Vector3.FORWARD * 8.0, 60.0)
	var used := here.spot_used.duplicate()
	used[1] += 1
	here.spot_used[1] += 1
	# As in _trip(): from now on the goal is a person or a shelter.
	crowd.goal[who] = 1
	crowd.call_out(who)
	check_eq(here.spot_used, used, "nobody else's place is given away")
	crowd.goal[who] = crowd.count - 1
	crowd.start_leaving(who)
	check_eq(here.spot_used, used, "nor one that is none")
