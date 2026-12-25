extends HumansCase
## Chapters that begin when the machine already stands.


func test_nobody_strolls_under_a_machine() -> void:
	await _start(false)
	var crowd := people.crowd
	var from := Game.world.get_sites(&"emergence")[0].position
	var before := _outside(from, 80.0)
	check(before.size() > 40, "%d people on the green on an ordinary afternoon" % before.size())
	var home := crowd.inside_count
	var began := TestCase.work_clock()
	people.catch_up(from, 1.0)
	print("catching up took %.1f ms" % ((TestCase.work_clock() - began) / 1000.0))
	var after := _outside(from, 80.0)
	check(after.size() < before.size() * 0.15, "%d are left there" % after.size())
	var near := _outside(from, 260.0)
	check(near.size() > 150, "%d run through the streets around it" % near.size())
	var running := 0
	var sunk := 0
	for i in near:
		running += 1 if crowd.mode[i] == CrowdState.Mode.FLEE else 0
		var at := crowd.where(i)
		sunk += 1 if absf(at.y - Game.world.get_floor_height(at.x, at.z)) > 0.6 else 0
	check(running == near.size(), "%d of them run" % running)
	check(sunk <= 2, "%d stand in or above the ground" % sunk)
	check(crowd.inside_count <= maxi(home, int(crowd.count * crowd.tuning.hiding)), "no more in the houses (%d) than find room" % crowd.inside_count)
	await _live(3.0)
	var closer := 0
	for i in near:
		var at := crowd.where(i)
		closer += 1 if crowd.mode[i] == CrowdState.Mode.FLEE and crowd.speed_of(i) > 2.0 and (crowd.target_of(i) - at).dot(from - at) > 0.0 and at.distance_to(from) < 120.0 else 0
	check(closer < near.size() * 0.1, "%d run the wrong way" % closer)


func _outside(at: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in people.crowd.people_in(at, radius):
		if people.crowd.mode[i] > CrowdState.Mode.INSIDE:
			out.append(i)
	return out
