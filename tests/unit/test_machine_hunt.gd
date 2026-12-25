extends MachineCase
## The hunt on the test ground: finding the way, seeing people and the player,
## firing, and getting on with it afterwards.


## A player who stands where they are told and counts what hits them.
class Prey:
	extends Node3D

	var shows := 1.0
	var exposed := 0.0

	func get_detectability() -> float:
		return shows

	func get_eye_position() -> Vector3:
		return global_position + Vector3.UP * 1.65

	func expose(amount: float, _source: Node3D) -> void:
		exposed += amount


var prey: Prey


func after_each() -> void:
	Game.player = null
	if prey:
		prey.queue_free()
		prey = null
	await super.after_each()


func _put_player(at: Vector3) -> void:
	prey = Prey.new()
	stage.add_child(prey)
	prey.global_position = Vector3(at.x, stage.get_height(at.x, at.z), at.z)
	Game.player = prey


func test_the_map_leads_around_water_and_houses() -> void:
	var nav := director.get_nav()
	nav.finish_build()
	check(nav.is_ready, "map is ready")
	var ticket := nav.request(Vector2(-300.0, 190.0), Vector2(-160.0, 190.0))
	wait_for_path(nav, ticket)
	var path := nav.take(ticket)
	check(path.size() >= 1, "a way past the pond exists")
	check(path[-1].distance_to(Vector2(-160.0, 190.0)) < 1.0, "and ends at the goal")
	var from := Vector2(-300.0, 190.0)
	var deepest := 0.0
	for corner in path:
		for k in 40:
			var p := from.lerp(corner, k / 39.0)
			deepest = maxf(deepest, stage.get_water_depth(p.x, p.y))
		from = corner
	check(deepest < 2.5, "it stays out of deep water (%.1f m)" % deepest)


func test_a_machine_reaches_goals_all_over_the_place() -> void:
	director.get_nav().finish_build()
	var machine := director.spawn_machine(Vector3(-60.0, 0.0, 40.0)) as Harrow
	machine.thinking = false
	var pilot := machine.brain.pilot
	for goal: Vector2 in [Vector2(120.0, -130.0), Vector2(-330.0, 260.0), Vector2(300.0, 200.0)]:
		pilot.go(goal, 8.0, 14.0)
		var limit := machine.walk.body.distance_to(goal) / 8.0 * 1.6 + 25.0
		var t := 0.0
		while not pilot.arrived and t < limit:
			simulate(machine, 0.5, func(dt: float) -> void: pilot.advance(dt))
			t += 0.5
		check(pilot.arrived and not pilot.failed, "arrived at %s after %.0f of %.0f s" % [goal, t, limit])


func test_people_are_hunted_and_taken() -> void:
	director.get_nav().finish_build()
	crowd.gather(Vector3(150.0, 0.0, 120.0), 24, 9.0)
	var states: Array[StringName] = []
	var note := func(_machine: Node3D, state: StringName) -> void: states.append(state)
	Events.machine_state_changed.connect(note)
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 0.0)) as Harrow
	for k in 240:
		simulate(machine, 0.5)
		if crowd.captured > 5:
			break
	Events.machine_state_changed.disconnect(note)
	check(states.has(&"stalk"), "it has seen the people: %s" % [states])
	check(states.has(&"charge") and states.has(&"fire"), "it has opened fire")
	check(crowd.calls > 5, "the ray asked the population %d times" % crowd.calls)
	check(crowd.captured > 5, "people taken: %d" % crowd.captured)


func test_a_player_in_the_open_is_noticed_warned_and_hit() -> void:
	director.get_nav().finish_build()
	_put_player(Vector3(0.0, 0.0, 180.0))
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 0.0), PI) as Harrow
	var spotted := {"at": -1.0, "charge": -1.0, "hit": -1.0}
	var t := 0.0
	for k in 160:
		simulate(machine, 0.25)
		t += 0.25
		if spotted.at < 0.0 and machine.brain.senses.spotted:
			spotted.at = t
		if spotted.charge < 0.0 and machine.brain.weapon.phase == HarrowWeapon.Phase.CHARGE:
			spotted.charge = t
		if spotted.hit < 0.0 and prey.exposed > 0.5:
			spotted.hit = t
			break
	check(spotted.at > 0.5, "seen after %.1f s, not at once" % spotted.at)
	check(spotted.charge > spotted.at, "charges after it has seen them (%.1f s)" % spotted.charge)
	check(spotted.hit > spotted.charge + 3.4, "hit %.1f s after the charge began" % (spotted.hit - spotted.charge))
	check(director.get_threat_at(prey.global_position) > 0.6, "and they know it")


func test_a_hidden_player_is_left_alone() -> void:
	director.get_nav().finish_build()
	_put_player(Vector3(0.0, 0.0, 190.0))
	prey.shows = 0.03
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 0.0), PI) as Harrow
	machine.brain.haunts.place = 0
	for k in 60:
		simulate(machine, 0.5)
	check(prey.exposed == 0.0, "no ray on somebody who hides")


## While the player decides how to go on, the machine must not fire at the empty spot.
func test_a_player_who_has_been_taken_is_gone() -> void:
	director.get_nav().finish_build()
	_put_player(Vector3(0.0, 0.0, 60.0))
	prey.shows = 0.0
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 0.0), PI) as Harrow
	var shots := 0
	var surest := 0.0
	for k in 60:
		simulate(machine, 0.5)
		surest = maxf(surest, machine.brain.senses.suspicion)
		if machine.brain.weapon.is_busy() and machine.brain._house.is_empty():
			shots += 1
	check(surest == 0.0 and not machine.brain.senses.spotted, "there is nobody to see (%.2f)" % surest)
	check(shots == 0 and prey.exposed == 0.0, "and nothing to shoot at")


## Where nobody is left it turns the ray on the houses now and then, and goes on searching.
func test_an_empty_village_is_burnt() -> void:
	director.get_nav().finish_build()
	var info := stage.get_settlements()[0]
	var machine := director.spawn_machine(Vector3(info.center.x - 70.0, 0.0, info.center.z - 40.0), PI) as Harrow
	machine.brain.haunts.place = 0
	machine.brain._enter(HarrowBrain.State.SEARCH)
	var on_house := 0
	var shots := 0
	var was_firing := false
	var states: Array[StringName] = []
	var note := func(_machine: Node3D, state: StringName) -> void: states.append(state)
	Events.machine_state_changed.connect(note)
	for k in 1600:
		simulate(machine, 0.1)
		var firing := machine.brain.weapon.phase == HarrowWeapon.Phase.FIRE
		if firing:
			var at := machine.brain.weapon.impact
			var walls := stage.get_blockers(at, 30.0)
			for i in range(0, walls.size(), 6):
				if HarrowFooting.distance_to_box(at.x, at.z, walls, i) < 1.0:
					on_house += 1
					break
		elif was_firing:
			shots += 1
			if shots >= 2:
				break
		was_firing = firing
	Events.machine_state_changed.disconnect(note)
	check(shots >= 1, "it has fired %d times: %s" % [shots, states])
	check(on_house > 12 * shots, "the ray lay on houses for %.1f s" % (on_house * 0.1))
	check(states.has(&"search") or shots >= 2, "and the search goes on: %s" % [states])


func test_two_machines_come_back_as_they_were() -> void:
	director.get_nav().finish_build()
	var a := director.spawn_machine(Vector3(-200.0, 0.0, -100.0), 0.4) as Harrow
	var b := director.spawn_machine(Vector3(250.0, 0.0, 120.0), 2.0) as Harrow
	for k in 30:
		simulate(a, 0.5)
		simulate(b, 0.5)
	b.brain.weapon.cool(7.0)
	b.brain.senses.suspicion = 0.5
	var state := director.save_state()
	var other := (load(DIRECTOR) as PackedScene).instantiate() as MachineDirector
	stage.add_child(other)
	other.prepare()
	other.get_nav().finish_build()
	# One machine stands there already, as after a finished event.
	other.spawn_machine(Vector3.ZERO)
	other.load_state(state)
	var back := other.get_machines()
	check_eq(back.size(), 2, "two machines")
	for i in 2:
		var old: Harrow = [a, b][i]
		var new := back[i] as Harrow
		check(old.global_position.distance_to(new.global_position) < 1.5, "machine %d stands where it was" % i)
		check(gap_under_feet(new) < 0.05, "machine %d has its feet on the ground" % i)
		check(absf(angle_difference(old.walk.yaw, new.walk.yaw)) < 0.01, "machine %d looks the same way" % i)
	check_near((back[1] as Harrow).brain.weapon.get_wait(), 7.0, 0.5, "the weapon is still hot")
	check_near((back[1] as Harrow).brain.senses.suspicion, 0.5, 0.01, "and it is still suspicious")
	other.queue_free()
