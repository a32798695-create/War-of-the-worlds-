extends WorldCase
## Flocks rest where birds would, take off together when something comes too near, circle and
## settle again. And the ground trembles under heavy steps.

const FIELD := Vector2(-2367, 3224)
const LAKE := Vector2(452, -2420)


func _resting(among: Array[Dictionary]) -> int:
	return among.filter(func(it: Dictionary) -> bool: return it["state"] == WorldBirds.State.REST).size()


func _fly_by(seconds: float, eye: Vector3) -> void:
	for i in int(seconds * 30.0):
		world.birds.follow(null, eye, 1.0 / 30.0)


func test_flocks_rest_where_birds_would() -> void:
	for spot: Vector2 in [FIELD, Vector2(0, 600), Vector2(2300, 2360), LAKE]:
		check(await go(spot.x, spot.y), "there")
		var eye := Vector3(spot.x, world.get_height(spot.x, spot.y) + 1.6, spot.y)
		_fly_by(4.0, eye)
		var flocks := world.birds.get_flocks()
		check(flocks.size() >= 2, "%d flocks at %s" % [flocks.size(), spot])
		for it in flocks:
			var at: Vector3 = it["rest"]
			check(at.distance_to(eye) < WorldBirds.ENDS + 60.0, "within sight")
			match it["seat"]:
				WorldBirds.Seat.WATER:
					check(world.get_water_depth(at.x, at.z) > 0.3 and it["kind"] == WorldBirds.Kind.GULL, "gulls on the water")
				WorldBirds.Seat.GROUND:
					check(world.get_blockers(at, 2.0).is_empty(), "nobody pecks inside a house")
					check(absf(at.y - world.get_height(at.x, at.z)) < 0.01, "on the ground")
				WorldBirds.Seat.CROWN:
					check(at.y > world.get_height(at.x, at.z) + 5.0, "high in a tree")


func test_a_heavy_step_makes_them_rise_and_they_settle_again() -> void:
	check(await go(FIELD.x, FIELD.y), "there")
	var eye := Vector3(FIELD.x, world.get_height(FIELD.x, FIELD.y) + 1.6, FIELD.y)
	_fly_by(4.0, eye)
	var before := world.birds.get_flocks()
	check(_resting(before) >= 2, "%d flocks rest" % _resting(before))
	_fly_by(5.0, eye)
	check(_resting(world.birds.get_flocks()) == _resting(before), "nobody flies without a reason")
	var at: Vector3 = before[0]["rest"]
	Events.ground_impact.emit(at + Vector3(20, 0, 0), 5.5, 0.8)
	_fly_by(3.5, eye)
	var scared := 0
	for it in world.birds.get_flocks():
		if (it["rest"] as Vector3).distance_to(at) < 60.0:
			scared += 1
			check(it["state"] != WorldBirds.State.REST and float(it["aloft"]) > 0.9, "the flock is in the air")
			check((it["at"] as Vector3).y > at.y + 5.0, "well above the ground: %.1f m" % ((it["at"] as Vector3).y - at.y))
	check(scared >= 1, "somebody was scared")
	var lowest := INF
	for i in 80:
		_fly_by(1.0, eye)
		for it in world.birds.get_flocks():
			if it["state"] == WorldBirds.State.FLY:
				var p: Vector3 = it["at"]
				lowest = minf(lowest, p.y - world.get_height(p.x, p.z))
	check(lowest > 4.0, "they keep clear of the ground: %.1f m" % lowest)
	check(_resting(world.birds.get_flocks()) >= 1, "and settle again")


func test_who_is_far_away_does_not_mind() -> void:
	check(await go(FIELD.x, FIELD.y), "there")
	var eye := Vector3(FIELD.x, world.get_height(FIELD.x, FIELD.y) + 1.6, FIELD.y)
	_fly_by(4.0, eye)
	var before := _resting(world.birds.get_flocks())
	Events.ground_impact.emit(eye + Vector3(900, 0, 0), 5.5, 0.8)
	_fly_by(2.0, eye)
	check(before >= 2 and _resting(world.birds.get_flocks()) == before, "a step far away scares nobody")


func test_flocks_are_cheap() -> void:
	check(await go(FIELD.x, FIELD.y), "there")
	var eye := Vector3(FIELD.x, world.get_height(FIELD.x, FIELD.y) + 1.6, FIELD.y)
	_fly_by(4.0, eye)
	world.birds.startle(eye, 4000.0)
	_fly_by(1.0, eye)
	var from := Time.get_ticks_usec()
	_fly_by(10.0, eye)
	var each := (Time.get_ticks_usec() - from) / 300.0
	check(each < 260.0, "%d flocks in the air: %.0f us a picture" % [world.birds.get_flocks().size(), each])


func test_the_two_strongest_shocks_are_felt() -> void:
	check(await go(0, 600), "there")
	var tremor := world.tremor
	tremor.quiet()
	var at := Vector3(10, world.get_height(10, 600), 600)
	Events.ground_impact.emit(at, 5.5, 0.6)
	Events.ground_impact.emit(at + Vector3(30, 0, 0), 5.5, 0.9)
	Events.ground_impact.emit(at + Vector3(2500, 0, 0), 5.5, 1.0)
	var felt := tremor.get_shocks()
	check(felt.size() == 2 and is_equal_approx(felt[0].x + felt[1].x, 50.0), "the two near ones: %s" % [felt])
	for i in 200:
		tremor.follow(Vector3(0, 0, 600), 1.0 / 30.0)
	check(tremor.get_shocks().is_empty(), "after a few seconds everything is quiet")
