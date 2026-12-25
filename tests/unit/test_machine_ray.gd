extends MachineCase
## The ray in the player's hand: aiming, reach, the button and the wait.

var machine: Harrow
var trigger: MachineTrigger
var states: Array[MachinePlayer.Weapon] = []
var goal := Vector3.ZERO


func _take(at := Vector3.ZERO) -> void:
	machine = director.spawn_machine(at) as Harrow
	machine.thinking = false
	machine.driver = MachineDriver.new(machine)
	trigger = MachineTrigger.new(machine)
	states.clear()
	trigger.changed.connect(func(state: MachinePlayer.Weapon) -> void: states.append(state))


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, stage.get_height(x, z), z)


## Let it burn for some seconds with the gaze at `goal`.
func _play(seconds: float) -> void:
	simulate(machine, seconds, func(dt: float) -> void:
		machine.driver.armed = trigger.is_open()
		machine.driver.focus = goal
		trigger.advance(dt, goal))


func test_a_tap_lets_a_whole_burst_go() -> void:
	_take()
	goal = _ground(0.0, -95.0)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.READY, "ready at first")
	trigger.press(goal)
	trigger.release()
	_play(1.0)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.CHARGING, "it gathers")
	check(trigger.get_share() > 0.3 and trigger.get_share() < 0.6, "and says how far it is: %.2f" % trigger.get_share())
	_play(2.0)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.FIRING, "the ray is out after 2.3 s")
	_play(2.0)
	check(trigger.weapon.impact.distance_to(goal) < 6.0, "it ends where the player looks: %.1f m off" % trigger.weapon.impact.distance_to(goal))
	_play(7.5)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.COOLING, "it has to cool")
	check(trigger.get_wait() > 1.0, "for %.1f s more" % trigger.get_wait())
	trigger.press(goal)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.COOLING, "and cannot be fired meanwhile")
	_play(9.0)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.READY, "ready again")
	check_eq(states, [MachinePlayer.Weapon.CHARGING, MachinePlayer.Weapon.FIRING, MachinePlayer.Weapon.CLOSING, MachinePlayer.Weapon.COOLING, MachinePlayer.Weapon.READY] as Array[MachinePlayer.Weapon], "every state in its order")


func test_the_ray_follows_the_gaze() -> void:
	_take()
	goal = _ground(0.0, -100.0)
	trigger.press(goal)
	_play(4.0)
	goal = _ground(45.0, -95.0)
	_play(0.5)
	var impact := func() -> float: return trigger.weapon.impact.distance_to(goal)
	check(impact.call() > 12.0, "it cannot jump there")
	_play(2.0)
	check(impact.call() < 8.0, "but it is there soon: %.0f m off" % impact.call())


func test_letting_go_and_a_second_tap_end_it() -> void:
	_take()
	goal = _ground(0.0, -90.0)
	trigger.press(goal)
	_play(4.0)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.FIRING, "held, it burns")
	trigger.release()
	_play(2.6)
	check_eq(trigger.get_state(), MachinePlayer.Weapon.COOLING, "let go, it closes")
	var short := trigger.get_wait()
	check(short < 5.5, "a short burst cools sooner: %.1f s" % short)
	_play(short + 0.3)
	trigger.press(goal)
	trigger.release()
	_play(1.0)
	trigger.press(goal)
	trigger.release()
	_play(0.2)
	check(trigger.get_state() != MachinePlayer.Weapon.CHARGING, "a second tap calls it off")


func test_aiming_finds_ground_walls_and_the_sky() -> void:
	_take()
	var aim := MachineAim.new()
	var eye := _ground(0.0, 90.0) + Vector3.UP * 45.0
	var to := _ground(12.0, -70.0)
	aim.look(eye, (to - eye).normalized(), machine, 1.0)
	check(aim.point.distance_to(to) < 1.5, "the ground that is looked at: %.1f m off" % aim.point.distance_to(to))
	check(aim.in_reach, "the ray gets there")
	aim.look(eye, Vector3(0.0, 0.3, -1.0).normalized(), machine, 1.0)
	check(aim.in_the_sky and not aim.in_reach, "nothing to burn in the sky")
	to = _ground(0.0, -330.0)
	aim.look(eye, (to - eye).normalized(), machine, 1.0)
	check(not aim.in_reach, "too far away")
	check(Vector2(aim.ends.x - machine.walk.body.x, aim.ends.z - machine.walk.body.y).length() < machine.config.weapon_range, "the ray ends on the way there")
	to = _ground(4.0, 4.0)
	aim.look(eye, (to - eye).normalized(), machine, 1.0)
	check(not aim.in_reach, "too close to its own feet")
	# Somebody looks at the wall of a house, not at the ground behind it.
	var houses := stage.get_blockers(Vector3(0.0, 0.0, -100.0), 90.0)
	for i in range(0, houses.size(), 6):
		var middle := Vector3(houses[i], houses[i + 5] - 3.0, houses[i + 1])
		var low := middle + Vector3(0.0, 5.0, 40.0)
		var wide := maxf(houses[i + 2], houses[i + 3]) * 1.5
		if not stage.has_line_of_sight(low, middle + (low - middle).normalized() * wide):
			continue
		aim.look(low, (middle - low).normalized(), machine, 1.0)
		check(aim.point.distance_to(middle) < wide, "the wall of a house: %s" % (aim.point - middle))
		return
	check(false, "a house with a free view of it")


func test_a_place_out_of_reach_is_burnt_as_near_as_it_goes() -> void:
	_take()
	var far := MachineAim.within_range(machine, _ground(0.0, -400.0))
	check(far.z < -150.0 and far.z > -machine.config.weapon_range, "at the end of its reach: %.0f m" % -far.z)
	var near := MachineAim.within_range(machine, _ground(1.0, -2.0))
	check(Vector2(near.x, near.z).length() > machine.config.weapon_minimum, "never its own feet")
