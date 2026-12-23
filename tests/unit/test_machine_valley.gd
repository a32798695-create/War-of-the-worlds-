extends TestCase
## Ten minutes in the life of one machine in the real valley, on its own and with
## nobody to be seen: it has to keep finding its way from place to place.

const WORLD := "res://scenes/world/world.tscn"
const DIRECTOR := "res://scenes/tripod/machine_director.tscn"
const STEP := 1.0 / 60.0
const SECONDS := 600


func test_ten_minutes_between_the_settlements() -> void:
	var world := (load(WORLD) as PackedScene).instantiate() as WorldProvider
	add_child(world)
	await world.prepare()
	Game.world = world
	var director := (load(DIRECTOR) as PackedScene).instantiate() as MachineDirector
	add_child(director)
	@warning_ignore("redundant_await")
	await director.prepare()
	Game.machines = director
	director.get_nav().finish_build()
	var site := world.get_sites(&"emergence")[0].position
	var machine := director.spawn_machine(site) as Harrow
	machine.tier = Harrow.Tier.MIDDLE
	var walked := 0.0
	var resting := 0.0
	var longest_rest := 0.0
	var deepest := 0.0
	var hovering := 0.0
	var seen: Dictionary[int, bool] = {}
	var last := machine.walk.body
	var anchor := machine.walk.body
	var spent := 0
	var slowest := 0
	for second in SECONDS:
		for k in 60:
			var t := TestCase.work_clock()
			machine._physics_process(STEP)
			director._physics_process(STEP)
			var took := TestCase.work_clock() - t
			spent += took
			slowest = maxi(slowest, took)
		machine._process(STEP)
		director.get_nav().finish_work()
		var now := machine.walk.body
		walked += now.distance_to(last)
		last = now
		if now.distance_to(anchor) > 3.0:
			anchor = now
			resting = 0.0
		elif not machine.brain.is_attacking():
			resting += 1.0
		longest_rest = maxf(longest_rest, resting)
		for step in machine.walk.steps:
			if step.state == HarrowStep.State.PLANTED:
				deepest = maxf(deepest, world.get_water_depth(step.foot.origin.x, step.foot.origin.z))
				var sole := step.foot.origin - step.foot.basis.y * machine.rig.ankle_height
				hovering = maxf(hovering, absf(sole.y - world.get_height(sole.x, sole.z)))
		for info in world.get_settlements():
			if Vector2(info.center.x, info.center.z).distance_to(now) < info.radius * 0.7:
				seen[info.index] = true
	print("machine in the valley: %.0f m walked, %d places, longest rest %.0f s, deepest foothold %.1f m, %.0f us per tick, slowest %.1f ms" % [walked, seen.size(), longest_rest, deepest, spent / (SECONDS * 60.0), slowest / 1000.0])
	check(walked > 1500.0, "it covers ground: %.0f m" % walked)
	check(seen.size() >= 2, "it has been in %d settlements" % seen.size())
	check(longest_rest <= 20.0, "it never stands around for long (%.0f s)" % longest_rest)
	check(deepest < 4.0, "it keeps out of deep water (%.1f m)" % deepest)
	# The ground gives way under every step, and the foot goes down with it.
	check(hovering < 0.05, "its soles rest in their prints (%.2f m off)" % hovering)
	Game.clear_services()
