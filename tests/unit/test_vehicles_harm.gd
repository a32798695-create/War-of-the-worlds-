extends VehiclesTownCase
## What happens when a car runs into something, and when it lies where it cannot go on by itself.


## A car on the small road that rolls north at this speed, m/s.
func _roll(fast: float, model := &"car_a", at := Vector3(2.0, 0.0, 300.0)) -> Car:
	await lay()
	var own := fleet.bring(-2, model, Transform3D(Basis.IDENTITY, at))
	own.start()
	await wait_physics(60)
	own.handbrake = 0.0
	own.release()
	own.linear_velocity = -own.global_basis.z * fast
	for w in own.wheels:
		w.spin = fast / w.radius
	await wait_physics(2)
	return own


## Something 6 metres wide across the way of the car, that far in front of it.
func _across(own: Car, far: float, takes: float, layer := 1 << 1) -> StaticBody3D:
	var body := block(Transform3D(Basis.IDENTITY, Vector3(own.global_position.x, 0.6, own.global_position.z - own.kind.shape.size.z * 0.5 - far)), Vector3(6.0, 1.2, 0.12), layer)
	if takes < INF:
		town.brittle[body] = takes
	return body


func test_light_fences_give_way() -> void:
	var own := await _roll(12.0)
	var fence := _across(own, 9.0, 0.2)
	await wait_physics(75)
	check_eq(fence.collision_layer, 0, "the fence is down")
	check(own.speed > 10.0, "the car goes on almost as fast: %.1f of 12 m/s" % own.speed)
	check(own.engine.health > 0.99, "a fence does not harm the engine")


func test_a_wall_stops_it_and_leaves_marks() -> void:
	var told: Array[float] = []
	var hear := func(_who: Node3D, _at: Vector3, hard: float) -> void: told.append(hard)
	var own := await _roll(11.0)
	_across(own, 6.0, INF, 1)
	Events.vehicle_crashed.connect(hear)
	await wait_physics(120)
	Events.vehicle_crashed.disconnect(hear)
	check(told.is_empty(), "nobody is told of a crash without the player in the car")
	check(own.speed < 1.0, "it stands")
	check(own.damage.dents.size() > 0, "it is dented")
	if own.damage.dents.is_empty():
		return
	var dent := own.damage.dents[0]
	check(dent.z < -1.5, "at its front (%s)" % dent)
	check(dent.w > 0.08 and dent.w <= CarDamage.DEEPEST, "as deep as such a blow presses: %.2f m" % dent.w)
	check(own.engine.health < 0.9 and own.engine.health > 0.4, "the engine has suffered (%.2f) and still runs" % own.engine.health)
	check(own.is_on, "one blow at forty does not end the ride")
	# Four more of these, and it is over.
	for i in 6:
		own.damage.hurt(0.12)
	check(not own.is_on, "in the end it gives up")
	own.start()
	check(not own.is_on, "and cannot be started again")


func test_a_blow_at_walking_pace_leaves_nothing() -> void:
	var own := await _roll(1.5)
	_across(own, 1.2, INF, 1)
	await wait_physics(120)
	check(own.damage.dents.is_empty(), "no dent")
	check(own.engine.health > 0.99, "no harm")


func test_a_broken_lamp_stays_dark() -> void:
	var own := await _roll(0.0)
	own.lamps.toggle()
	var lamp := own.kind.shape.head_lamp
	own.damage.add_dent(Vector4(-absf(lamp.x), lamp.y, lamp.z, 0.15))
	check_eq(own.lamps.broken, 1, "the left one is broken")
	check(own.lamps.get_glow().x > 0.9 and int(own.lamps.get_glow().w) == 4, "and the model is told (%s)" % own.lamps.get_glow())
	own.damage.add_dent(Vector4(absf(lamp.x), lamp.y, lamp.z, 0.15))
	check_eq(own.lamps.broken, 3, "now both")


func test_a_car_of_the_traffic_can_be_rammed() -> void:
	traffic.set_physics_process(false)
	focus.position = Vector3(20.0, 0.0, 240.0)
	var own := await _roll(16.0)
	var other := traffic.bring(5, &"van")
	var points := PackedVector3Array()
	for i in 40:
		points.append(Vector3(2.0, 0.0, 290.0 - i * 10.0))
	var fast := PackedFloat32Array()
	fast.resize(40)
	fast.fill(6.0)
	other.start(TrafficWay.new(points, fast), 6.0)
	await wait_physics(240)
	check(not is_instance_valid(other) or other.is_queued_for_deletion(), "it is no car of the traffic any more")
	var struck: Car = null
	for one in fleet.cars:
		if one.id == 5:
			struck = one
	check(struck != null, "it has become a body of its own")
	if struck == null:
		return
	check(struck.global_position.z < own.global_position.z, "in front of the one that struck it")
	check(struck.damage.dents.size() > 0 and struck.damage.dents[0].z > 1.0, "dented at its back: %s" % [struck.damage.dents])
	check(own.global_position.y < 0.4 and struck.global_position.y < 0.4, "nobody flies")
	for i in 600:
		await get_tree().physics_frame
		if not is_instance_valid(struck) or not struck.is_manned:
			break
	check_eq(crowd.came_out.size(), 1, "its driver has got out")
	check(is_instance_valid(struck) and not struck.is_manned and struck.model.doors.x > 0.6, "through the open door")


func test_dents_are_still_there_later() -> void:
	focus.position = Vector3(400.0, 0.0, 400.0)
	var id := 7
	var own := fleet.fetch(id)
	own.damage.add_dent(Vector4(0.5, 0.6, -2.0, 0.2))
	own.engine.health = 0.6
	fleet.return_car(own)
	await wait_physics(2)
	check(not town.out.has(id), "the world has it again")
	var stored: Dictionary = bytes_to_var(var_to_bytes(fleet.save_state()))
	var again := fleet.fetch(id)
	check_eq(again.damage.dents.size(), 1, "the dent is back")
	check_near(again.engine.health, 0.6, 0.001, "and the engine as worn as it was")
	fleet.return_car(again)
	fleet.load_state({})
	var plain := fleet.fetch(id)
	check(plain.damage.dents.is_empty(), "a new day begins without it")
	fleet.return_car(plain)
	fleet.load_state(stored)
	again = fleet.fetch(id)
	check_eq(again.damage.dents.size(), 1, "a stored day brings it back")


func test_a_dented_car_stays_a_car_of_its_own_while_one_can_see_it() -> void:
	var id := 7
	focus.position = town.parked[id].place.origin + Vector3(30.0, 0.0, 0.0)
	await lay()
	var own := fleet.fetch(id)
	own.release()
	own.damage.add_dent(Vector4(0.5, 0.6, -2.0, 0.2))
	await wait_physics(120)
	check(fleet.cars.has(own), "thirty metres away it still shows its dent")
	focus.position += Vector3(80.0, 0.0, 0.0)
	await wait_physics(40)
	check(not fleet.cars.any(func(one: Car) -> bool: return is_instance_valid(one) and one.id == id), "from farther away the world has it")
	focus.position -= Vector3(80.0, 0.0, 0.0)
	await wait_physics(40)
	check(fleet.cars.any(func(one: Car) -> bool: return one.id == id and one.damage.dents.size() == 1), "and who comes back sees the dent again")


func test_a_car_on_its_roof_is_put_on_its_wheels() -> void:
	await lay()
	var own := fleet.bring(-2, &"car_a", Transform3D(Basis(Vector3.BACK, PI), Vector3(2.0, 1.7, 300.0)))
	own.release()
	await wait_physics(30)
	check(own.global_basis.y.y < 0.0, "it lies on its roof")
	await wait_physics(240)
	check(own.global_basis.y.y > 0.98, "it stands on its wheels (%.2f)" % own.global_basis.y.y)
	check(own.footing == 4 or own.freeze, "all four of them")
	check(apart(own.global_position, Vector3(2.0, 0.0, 300.0)) < 4.0, "where it lay")


func test_a_car_that_is_stuck_gets_free() -> void:
	var own := await _roll(0.0)
	var here := own.global_position
	# A pen just wider than the car: neither forwards nor back.
	for side: float in [-1.0, 1.0]:
		block(Transform3D(Basis.IDENTITY, here + Vector3(0.0, 0.8, side * 2.45)), Vector3(4.0, 1.6, 0.3))
		block(Transform3D(Basis.IDENTITY, here + Vector3(side * 1.25, 0.8, 0.0)), Vector3(0.3, 1.6, 5.0))
	own.pedal = 1.0
	await wait_physics(60 * 6)
	own.pedal = 0.0
	check(apart(own.global_position, here) > 3.0, "it is out of the pen (%.1f m)" % apart(own.global_position, here))
	check(not own._is_in_something(), "and stands in nothing")


func test_deep_water_stops_the_engine() -> void:
	town.water = 0.35
	var own := await _roll(12.0)
	own.pedal = 1.0
	await wait_physics(120)
	check(own.is_on, "a ford of a hand's breadth and a half does no harm")
	check(own.speed < 11.0 and own.speed > 2.0, "but brakes the car (%.1f m/s)" % own.speed)
	town.water = 1.1
	await wait_physics(30)
	check(not own.is_on, "deep water ends it")
	await wait_physics(120)
	check(own.speed < 2.5, "and holds it fast (%.1f m/s)" % own.speed)


func test_nobody_drives_off_the_map() -> void:
	var edge := town.get_half_extent() - PlayerBody.EDGE
	block(Transform3D(Basis.IDENTITY, Vector3(0.0, -1.0, -edge)), Vector3(400.0, 2.0, 600.0))
	var own := await _roll(25.0, &"car_a", Vector3(2.0, 0.0, -edge + 60.0))
	own.pedal = 1.0
	var most := 0.0
	for i in 60 * 8:
		await get_tree().physics_frame
		most = minf(most, own.global_position.z)
	check(-most < edge, "it stays inside: %.1f of %.1f" % [-most, edge])


## Tools make the time run faster, which makes the steps of the physics longer. Up to five times as long
## the springs bear it.
func test_long_steps_do_not_throw_it_into_the_air() -> void:
	var own := await _roll(8.0)
	own.pedal = 0.5
	Engine.time_scale = 4.0
	var high := 0.0
	for i in 120:
		await get_tree().physics_frame
		high = maxf(high, own.global_position.y)
	Engine.time_scale = 1.0
	check(high < 0.6, "it stays on the road (%.2f m)" % high)
