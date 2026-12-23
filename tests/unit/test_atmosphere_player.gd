extends AtmosphereCase
## Moving, tiring, hiding, and what the beam does.

var _made: Array[Node] = []


func before_each() -> void:
	await start(&"free_roam")
	player.place(_flat(Vector3(60, 0, 92)), 0.0)
	await seconds(0.4)


func after_each() -> void:
	for node in _made:
		node.queue_free()
	_made.clear()
	await stop()


func _flat(at: Vector3) -> Vector3:
	at.y = Game.world.get_floor_height(at.x, at.z) + 0.05
	return at


func _wall(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	session.add_child(body)
	_made.append(body)


## Speed after two seconds with these keys held.
func _speed(actions: Array[StringName]) -> float:
	for action in actions:
		hold(action)
	await seconds(1.6)
	var from := player.global_position
	await seconds(0.5)
	var moved := player.global_position - from
	for action in actions:
		hold(action, false)
	await seconds(0.8)
	return Vector2(moved.x, moved.z).length() / 0.5


func test_paces() -> void:
	check_near(await _speed([&"move_forward"]), 3.2, 0.25, "walking")
	check_near(await _speed([&"move_forward", &"stroll"]), 1.7, 0.2, "strolling")
	check_near(await _speed([&"move_forward", &"sprint"]), 6.1, 0.4, "running")
	check(await _speed([&"move_back", &"sprint"]) < 3.6, "nobody runs backwards")
	check(await _speed([]) < 0.02, "standing still")


func test_crouching() -> void:
	var tall := player.get_eye_position().y - player.global_position.y
	hold(&"crouch")
	await wait_physics(2)
	hold(&"crouch", false)
	await seconds(0.7)
	check(player.crouched, "crouched")
	check(player.get_eye_position().y - player.global_position.y < tall - 0.5, "the eyes come down")
	check_near(await _speed([&"move_forward"]), 1.5, 0.2, "creeping")
	_wall(Vector3(3, 0.2, 3), player.global_position + Vector3(0, 1.45, 0))
	await wait_physics(2)
	hold(&"crouch")
	await wait_physics(2)
	hold(&"crouch", false)
	await seconds(0.5)
	check(player.crouched, "no standing up under a low beam")


func test_jump_height() -> void:
	var ground := player.global_position.y
	var top := ground
	hold(&"jump")
	await wait_physics(2)
	hold(&"jump", false)
	for i in 60:
		await wait_physics(1)
		top = maxf(top, player.global_position.y)
	check_near(top - ground, 0.72, 0.12, "height of a jump")
	check(player.is_on_floor(), "and down again")


func test_steps() -> void:
	var here := player.global_position
	_wall(Vector3(4, 0.35, 2), here + Vector3(0, 0.12, -3.0))
	hold(&"move_forward")
	await seconds(1.0)
	check(player.global_position.y > here.y + 0.2, "a 30 cm step is walked up (%.2f)" % (player.global_position.y - here.y))
	hold(&"move_forward", false)
	player.place(here, 0.0)
	_wall(Vector3(4, 1.6, 0.4), here + Vector3(0, 0.8, -1.6))
	await wait_physics(2)
	hold(&"move_forward")
	await seconds(1.0)
	check(player.global_position.z > here.z - 1.5, "a wall is not")


## A flight of stairs, at a walk and at a run, without stopping or bouncing.
func test_stairs() -> void:
	var here := player.global_position + Vector3(0, -0.05, 0)
	for i in 12:
		_wall(Vector3(3, 0.17 * (i + 1), 0.29), here + Vector3(0, 0.085 * (i + 1), -2.0 - 0.29 * i))
	_wall(Vector3(3, 0.17 * 12, 6), here + Vector3(0, 0.085 * 12, -2.0 - 0.29 * 12 - 2.85))
	for running: bool in [false, true]:
		player.place(here, 0.0)
		await wait_physics(4)
		hold(&"move_forward")
		hold(&"sprint", running)
		var landings := 0
		var count := func(_speed_: float) -> void: landings += 1
		player.landed.connect(count)
		await seconds(1.6 if running else 2.4)
		player.landed.disconnect(count)
		hold(&"move_forward", false)
		hold(&"sprint", false)
		check_near(player.global_position.y - here.y, 0.17 * 12, 0.08, "at the top of twelve steps, running %s" % running)
		check_eq(landings, 0, "no hopping on the way")
		await seconds(0.4)


func test_stamina() -> void:
	hold(&"move_forward")
	hold(&"sprint")
	var ran := 0.0
	while not player.winded and ran < 30.0:
		await seconds(0.25)
		ran += 0.25
		if player.global_position.z < -400.0 or player.get_ground_speed() < 1.0:
			player.place(_flat(Vector3(60, 0, 92)), 0.0)
	check(ran > 9.0 and ran < 18.0, "out of breath after %.1f s" % ran)
	await seconds(0.5)
	check(player.pace != PlayerBody.Pace.RUN, "too tired to run")
	hold(&"move_forward", false)
	hold(&"sprint", false)
	await seconds(11.0)
	check(player.stamina > 0.95 and not player.winded, "recovered after a rest (%.2f)" % player.stamina)


func test_detectability() -> void:
	await wait_physics(4)
	var still := player.get_detectability()
	hold(&"move_forward")
	hold(&"sprint")
	await seconds(1.0)
	var running := player.get_detectability()
	hold(&"move_forward", false)
	hold(&"sprint", false)
	await seconds(0.6)
	hold(&"crouch")
	await wait_physics(2)
	hold(&"crouch", false)
	await seconds(0.5)
	var low := player.get_detectability()
	check(low < still and still < running, "hidden %.2f < still %.2f < running %.2f" % [low, still, running])
	player.tools.light_on = true
	check(player.get_detectability() > low, "a lamp gives the player away")
	for value: float in [low, still, running]:
		check(value >= 0.0 and value <= 1.0, "0..1")


func test_beam_leaves_time_to_react() -> void:
	var beam := Node3D.new()
	session.add_child(beam)
	beam.global_position = player.global_position + Vector3(0, 30, -40)
	_made.append(beam)
	player.expose(5.0, beam)
	await seconds(0.5)
	check(player.exposure.ratio < 0.4, "half a second in the beam is survivable (%.2f)" % player.exposure.ratio)
	check(player.exposure.get_source().is_equal_approx(beam.global_position), "the HUD knows where it comes from")
	var high := player.exposure.ratio
	player.exposure.set(&"_pending", 0.0)
	await seconds(9.0)
	check(player.exposure.ratio < high * 0.2, "it fades again (%.2f)" % player.exposure.ratio)


func test_taken_and_let_go() -> void:
	var beam := Node3D.new()
	session.add_child(beam)
	_made.append(beam)
	await seconds(5.0)
	var safe := player.exposure.safe_position
	check(safe != Vector3.INF, "a safe place is remembered")
	player.place(_flat(Vector3(90, 0, 60)), 1.0)
	var reports: Array[Node3D] = []
	var note := func(by: Node3D) -> void: reports.append(by)
	Events.player_captured.connect(note)
	for i in 30:
		player.expose(0.2, beam)
		await seconds(0.1)
	Events.player_captured.disconnect(note)
	check_eq(reports.size(), 1, "taken once")
	check(player.exposure.is_taken and not player.can_move, "held by the light")
	hold(&"move_forward")
	var held := player.global_position
	await seconds(0.5)
	check(player.global_position.distance_to(held) < 0.1, "no walking away from it")
	hold(&"move_forward", false)
	player.exposure.recover()
	await seconds(0.3)
	check(not player.exposure.is_taken and player.can_move and player.exposure.ratio == 0.0, "let go")
	check(player.global_position.distance_to(safe) < 3.0, "back at the safe place")


func test_exposure_reports_stay_in_range() -> void:
	var values := PackedFloat32Array()
	var note := func(ratio: float) -> void: values.append(ratio)
	Events.player_exposure_changed.connect(note)
	for i in 20:
		player.expose(0.3 if i % 3 else -4.0, null)
		await seconds(0.1)
	Events.player_exposure_changed.disconnect(note)
	check(not values.is_empty(), "exposure is reported")
	for value in values:
		check(value >= 0.0 and value <= 1.0, "ratio %.3f" % value)


func test_shaking_fades_with_distance() -> void:
	var view := player.view
	var amount := func(away: float) -> float:
		view.set(&"_shakes", [] as Array[Dictionary])
		view.shake(player.global_position + Vector3(away, 0, 0), 1.0, 100.0, 1.0)
		var shakes: Array = view.get(&"_shakes")
		return shakes[0].power if not shakes.is_empty() else 0.0
	var near: float = amount.call(5.0)
	var middle: float = amount.call(60.0)
	check(near > middle and middle > 0.0, "nearer is stronger (%.2f, %.2f)" % [near, middle])
	check_eq(amount.call(140.0), 0.0, "nothing beyond the radius")


## However much happens at once, the motor has more pauses than pulses.
func test_pulses_never_become_a_hum() -> void:
	var buzz := player.get_node("Buzz") as PlayerBuzz
	var pulses: Array[Vector2] = []
	buzz.motor = func(length: float, force: float) -> void: pulses.append(Vector2(length, force))
	Settings.set_value(&"controls", &"vibration", true)
	var here := player.global_position
	for i in 40:
		Events.camera_shake.emit(here, 1.0, 170.0, 0.8)
		Events.lightning_struck.emit(here, 1.0)
		await seconds(0.05)
	var running := 0.0
	for pulse in pulses:
		running += pulse.x
		check(pulse.y > 0.0 and pulse.y <= 1.0, "strength %.2f" % pulse.y)
	check(pulses.size() >= 4 and pulses.size() <= 12, "%d pulses in two seconds" % pulses.size())
	check(running < 2.0 * 0.5, "the motor runs %.2f of 2 s" % running)
	await seconds(0.5)
	pulses.clear()
	Events.camera_shake.emit(here + Vector3(20, 0, 0), 1.0, 170.0, 0.8)
	await seconds(0.4)
	Events.camera_shake.emit(here + Vector3(90, 0, 0), 1.0, 170.0, 0.8)
	await seconds(0.4)
	Events.camera_shake.emit(here + Vector3(400, 0, 0), 1.0, 170.0, 0.8)
	await seconds(0.4)
	check(pulses.size() == 2 and pulses[0].y > pulses[1].y, "a near foot is felt more than a far one, a very far one not at all")
	pulses.clear()
	for i in 10:
		Events.player_exposure_changed.emit(0.3 + i * 0.05)
		await seconds(0.1)
	check(pulses.size() >= 2, "the beam beats in the hand")
	pulses.clear()
	for i in 10:
		Events.player_exposure_changed.emit(0.7 - i * 0.05)
		await seconds(0.1)
	check(pulses.size() <= 1, "getting better is quiet")
	pulses.clear()
	Settings.set_value(&"controls", &"vibration", false)
	Events.camera_shake.emit(here, 1.0, 170.0, 0.8)
	await seconds(0.3)
	check(pulses.is_empty(), "off is off")


func test_tools_run_out() -> void:
	var tools := player.tools
	var flares := tools.flares
	var landed := PackedVector3Array()
	var note := func(at: Vector3, _seconds: float) -> void: landed.append(at)
	Events.player_flare_landed.connect(note)
	check(flares > 0, "the player starts with flares")
	await tap(&"flare")
	await seconds(4.0)
	Events.player_flare_landed.disconnect(note)
	check_eq(tools.flares, flares - 1, "one flare is gone")
	check_eq(landed.size(), 1, "it lands once")
	check(landed.size() == 1 and landed[0].distance_to(player.global_position) > 6.0, "a throw away from the player")
	tools.charge = 0.001
	tools.cells = 0
	tools.light_on = true
	await seconds(3.0)
	check(not tools.light_on, "an empty lamp goes out")


func test_swimming() -> void:
	var pond := Vector3(-230, 0, 190)
	var deepest := 0.0
	for x in range(-290, -170, 4):
		for z in range(130, 250, 4):
			if Game.world.get_water_depth(x, z) > deepest:
				deepest = Game.world.get_water_depth(x, z)
				pond = Vector3(x, 0, z)
	check(deepest > 1.4, "the pond is deep enough (%.2f m)" % deepest)
	player.place(Vector3(pond.x, Game.world.get_water_height(pond.x, pond.z), pond.z), 0.0)
	await seconds(3.0)
	check(player.swimming, "swimming")
	check(player.get_eye_position().y > Game.world.get_water_height(player.global_position.x, player.global_position.z), "the head stays above water")


func test_what_lies_at_the_feet_is_at_hand() -> void:
	var feet := player.global_position
	check_near(player.reach.gap_to(feet + Vector3(2.0, 0.5, 0.0)), 2.0, 0.02, "on the flat only the way across counts")
	check_near(player.reach.gap_to(feet + Vector3(0.0, -0.8, 1.7)), Vector2(0.8, 1.7).length(), 0.02, "a gauge down the bank")
	check(player.reach.gap_to(feet + Vector3(0.0, 5.0, 0.0)) > 3.0, "nothing through the ceiling")
