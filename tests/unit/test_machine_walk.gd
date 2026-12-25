extends MachineCase
## The walk itself: ten minutes of changing speeds, turns and slopes, looked at tick
## by tick.


func test_ten_minutes_of_walking_keep_every_promise() -> void:
	var machine := director.spawn_machine(Vector3(-150.0, 0.0, 60.0)) as Harrow
	machine.thinking = false
	var walk := machine.walk
	var rig := machine.rig
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var planted: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
	var stands: Array[bool] = [false, false, false]
	var slip := 0.0
	var gap := 0.0
	var miss := 0.0
	var knee := INF
	var bell := INF
	var steps := {"n": 0}
	var broken := false
	walk.foot_landed.connect(func(_leg: int, _strength: float) -> void: steps.n += 1)
	for tick in 36000:
		if tick % 400 == 0:
			# A new wish every few seconds, always back towards the middle.
			var home := -walk.body / 400.0 + Vector2.from_angle(rng.randf() * TAU) * 0.7
			walk.desired = home.normalized() * [0.0, 4.0, 8.0, 13.0][rng.randi() % 4]
			walk.face_goal = walk.face_yaw + rng.randf_range(-2.5, 2.5)
		walk.tick(STEP)
		if not (is_finite(walk.height) and is_finite(walk.body.x) and is_finite(walk.body.y) and is_finite(walk.yaw)):
			broken = true
			break
		for i in 3:
			var on_ground := walk.steps[i].state == HarrowStep.State.PLANTED
			if on_ground and stands[i]:
				slip = maxf(slip, planted[i].origin.distance_to(walk.pose.feet[i].origin))
			elif on_ground:
				var foot := walk.steps[i].foot
				var sole := foot.origin - foot.basis.y * rig.ankle_height
				gap = maxf(gap, absf(sole.y - stage.get_height(sole.x, sole.z)))
			planted[i] = walk.pose.feet[i]
			stands[i] = on_ground
		if tick % 4 == 0:
			rig.apply(walk.pose, Vector3.ZERO, true)
			for i in 3:
				miss = maxf(miss, rig.miss[i])
				knee = minf(knee, rig.knee[i].y - walk.pose.yoke.origin.y)
			bell = minf(bell, walk.height - HarrowLocomotion.BELL_DROP - stage.get_height(walk.body.x, walk.body.y))
	check(not broken, "no number breaks in ten minutes")
	check(steps.n > 180, "it has walked (%d steps)" % steps.n)
	check(slip == 0.0, "a planted foot never moves (%.5f m)" % slip)
	check(gap < 0.02, "every foot comes down on the ground (%.3f m)" % gap)
	check(miss < 0.01, "no leg is stretched or crushed (%.4f m)" % miss)
	check(knee > 5.0, "the lowest knee stays %.1f m above the yoke" % knee)
	check(bell > 1.5, "the bell keeps %.1f m from the ground" % bell)


## The long run (tools/common/soak.sh) plays twenty times as fast: a distant machine then moves on by
## more than a second at once. The springs of its body burst and it was gone for good.
func test_long_ticks_do_not_burst_the_springs() -> void:
	var machine := director.spawn_machine(Vector3(-150.0, 0.0, 60.0)) as Harrow
	machine.thinking = false
	var walk := machine.walk
	var rest := walk.height - stage.get_height(walk.body.x, walk.body.y)
	var highest := 0.0
	for tick in 900:
		if tick % 25 == 0:
			walk.desired = -walk.body.normalized().rotated(0.6) * [0.0, 8.0, 13.0][(tick / 25) % 3]
		walk.tick(80.0 / 60.0)
		if not (is_finite(walk.height) and walk.body.is_finite() and walk.pose.yoke.is_finite()):
			check(false, "numbers break after %d long ticks" % tick)
			return
		highest = maxf(highest, absf(walk.height - stage.get_height(walk.body.x, walk.body.y) - rest))
	check(highest < 25.0, "the body stays on its legs (%.1f m off)" % highest)


func test_five_machines_stay_within_the_budget() -> void:
	var list: Array[Harrow] = []
	for i in 5:
		list.append(director.spawn_machine(Vector3(-240.0 + 120.0 * i, 0.0, 250.0 - 90.0 * (i % 3))) as Harrow)
	director.get_nav().finish_build()
	for machine in list:
		simulate(machine, 8.0)
	var spent := 0
	for tick in 1200:
		var t := TestCase.work_clock()
		for machine in list:
			machine._physics_process(STEP)
		director._physics_process(STEP)
		spent += TestCase.work_clock() - t
		if tick % 30 == 0:
			director.get_nav().finish_work()
	var each := spent / 1200.0 / 5.0
	# Generous, because other programs share this computer; the usual value is 85.
	check(each < 260.0, "one machine takes %.0f us per tick" % each)


func test_legs_are_solid_and_a_landing_foot_throws_the_player_aside() -> void:
	var player := Walker.new()
	add_child(player)
	player.global_position = Vector3(-150.0, 0.0, 95.0)
	Game.player = player
	var machine := director.spawn_machine(Vector3(-150.0, 0.0, 60.0)) as Harrow
	machine.thinking = false
	simulate(machine, 0.5)
	await wait_physics(2)
	var space := machine.get_world_3d().direct_space_state
	for i in 3:
		var foot := machine.walk.steps[i].foot.origin
		var out := foot.direction_to(Vector3(machine.walk.body.x, foot.y, machine.walk.body.y))
		var ray := PhysicsRayQueryParameters3D.create(foot + out * 9.0, foot, 1 << 4)
		check(not space.intersect_ray(ray).is_empty(), "foot %d stands in the way" % i)
		ray = PhysicsRayQueryParameters3D.create(foot + out * 14.0 + Vector3.UP * 8.0, foot - out * 9.0 + Vector3.UP * 8.0, 1 << 4)
		check(not space.intersect_ray(ray).is_empty(), "shin %d stands in the way" % i)
	# Wait below the next foot that is about to come down.
	machine.walk.desired = Vector2(0.0, 8.0)
	var landed := {"at": Vector3.INF}
	machine.walk.foot_landed.connect(func(leg: int, _strength: float) -> void:
		if landed.at == Vector3.INF:
			landed.at = machine.walk.steps[leg].foot.origin
			landed.leg = leg)
	for k in 1200:
		for step in machine.walk.steps:
			if step.state == HarrowStep.State.SWINGING and landed.at == Vector3.INF:
				player.global_position = step.to.origin + Vector3(1.0, -2.0, 0.5)
		simulate(machine, STEP * 1.01)
		if landed.at != Vector3.INF:
			break
	check(landed.at != Vector3.INF, "a foot has landed")
	check(player.velocity.length() > 4.0, "the player is thrown aside at %.1f m/s" % player.velocity.length())
	check(player.felt > 0.0, "and feels it")
	var foot_body := machine.get_node("Foot%d" % landed.leg) as AnimatableBody3D
	check(foot_body.collision_layer == 0, "the foot is not solid while they lie beneath it")
	player.global_position += Vector3(9.0, 0.0, 0.0)
	simulate(machine, STEP * Harrow.TICKS[Harrow.Tier.NEAR] * 1.01)
	check(foot_body.collision_layer != 0, "but as soon as they are out")


class Walker:
	extends CharacterBody3D

	var felt := 0.0

	func expose(amount: float, _source: Node3D) -> void:
		felt += amount
