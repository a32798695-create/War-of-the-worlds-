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
