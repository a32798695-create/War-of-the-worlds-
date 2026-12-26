extends VehiclesTownCase
## What people in cars do when a machine comes, on foot and in the machine's own game.

var _mode: Game.Mode


func before_each() -> void:
	_mode = Game.mode
	await super()


func after_each() -> void:
	Game.mode = _mode
	super()


## A car on the long road through the middle, heading east or west.
func _on_the_road(id: int, x: float, east: bool, speed: float) -> TrafficCar:
	town.take_object(id)
	var car := traffic.bring(id, MODELS[id % MODELS.size()])
	var a := town.graph.closest(Vector3(x, 0.0, 0.0))
	var way := 1.0 if east else -1.0
	for next in town.graph.neighbors(a):
		if (town.graph.points[next].x - town.graph.points[a].x) * way > 5.0:
			check(traffic._begin(car, Vector2i(a, next)), "a way")
	car.speed = speed
	return car


func _machine_at(at: Vector3) -> Node3D:
	var machine := Node3D.new()
	add_child(machine)
	machine.global_position = at
	(Game.machines as Machines).one = machine
	return machine


func test_everybody_reacts_in_his_own_way() -> void:
	traffic.set_physics_process(false)
	var seconds: Array[float] = []
	var manners := {}
	for id in 24:
		crowd.came_out.clear()
		var car := _on_the_road(id, -300.0, true, 12.0)
		var machine := _machine_at(car.global_position + Vector3(100.0, 0.0, 0.0))
		var stopped := 0.0
		var most := 0.0
		var before := car.global_position
		for i in 60 * 14:
			if i % 6 == 0:
				traffic.look_ahead(car)
			await get_tree().physics_frame
			most = maxf(most, car.global_position.distance_to(before) * 60.0)
			before = car.global_position
			if car.state != TrafficCar.State.DRIVES and stopped == 0.0:
				stopped = (i + 1) / 60.0
			if car.is_empty():
				break
		seconds.append(stopped)
		var turned := absf(rad_to_deg((-car.global_basis.z).signed_angle_to(Vector3.RIGHT, Vector3.UP)))
		var manner := "back" if car._retreat == 0.0 and car.along < 0.0 else ("across" if turned > 8.0 else "aside")
		manners[manner] = int(manners.get(manner, 0)) + 1
		check(car.is_empty() and crowd.came_out.size() == 1, "number %d stands and its driver is out" % id)
		check(most < 14.5, "number %d never jumps, %.1f m/s at most" % [id, most])
		check(car.global_position.x < machine.global_position.x - 45.0, "number %d stands %.0f m before the machine" % [id, machine.global_position.x - car.global_position.x])
		machine.free()
		traffic.drop(car)
	seconds.sort()
	check(seconds[0] < 0.4 and seconds[-1] > 1.5 and seconds[-1] < 3.0, "the first brakes after %.1f s, the last after %.1f s" % [seconds[0], seconds[-1]])
	check(int(manners.get("across", 0)) >= 5 and int(manners.get("aside", 0)) >= 8, "some stand across the road: %s" % manners)


func test_some_go_back_first() -> void:
	traffic.set_physics_process(false)
	var car := _on_the_road(3, -300.0, true, 0.0)
	car.speed = 9.0
	await wait_physics(30)
	car.flee(1.75, TrafficCar.Manner.BACK, 0.2)
	var farthest := car.global_position.x
	var lit := false
	for i in 60 * 10:
		await get_tree().physics_frame
		farthest = maxf(farthest, car.global_position.x)
		lit = lit or (car.speed < -2.0 and not car.is_stopping())
		if car.is_empty():
			break
	check(car.is_empty() and lit, "he stops, goes back and gives up")
	check(farthest - car.global_position.x > 10.0 and farthest - car.global_position.x < 14.0, "%.1f m" % (farthest - car.global_position.x))
	check(not car.is_stopping(), "and nobody stands on the brake any more")
	# With somebody right behind he does not even begin, and he stops for who steps there later.
	traffic.drop(car)
	var other := _on_the_road(7, -300.0, true, 9.0)
	var tail := _on_the_road(9, -309.0, true, 9.0)
	await wait_physics(4)
	check(traffic.room_behind(other, 20.0) < 8.0, "%.1f m to the one behind" % traffic.room_behind(other, 20.0))
	traffic.drop(tail)
	check(traffic.room_behind(other, 20.0) == 20.0, "free again")


func test_the_machine_sees_them_drive() -> void:
	traffic.set_physics_process(false)
	Game.phase = Game.Phase.INVASION
	Game.mode = Game.Mode.HUMAN
	check(not traffic.may_drive() and TrafficFlight.terror() == 130.0, "on foot nobody sets out once they walk")
	Game.mode = Game.Mode.TRIPOD
	check(traffic.may_drive() and TrafficFlight.terror() == 80.0 and TrafficFlight.sight() == 140.0, "but in the machine's game they leave the town")
	# One drives towards it and stops, one drives away and hurries.
	var towards := _on_the_road(4, -370.0, true, 12.0)
	var away := _on_the_road(5, -100.0, false, 12.0)
	_machine_at(Vector3(-200.0, 0.0, 30.0))
	for i in 60 * 12:
		if i % 6 == 0:
			for car in traffic.cars:
				traffic.look_ahead(car)
		if i == 0:
			check(not towards.is_scared(), "at %.0f m nobody has seen it yet" % towards.global_position.distance_to(Vector3(-200.0, 0.0, 30.0)))
		await get_tree().physics_frame
	check(towards.is_empty(), "who drives towards it leaves his car")
	check(away.is_empty(), "who drives into its feet as well")
	var fast := _on_the_road(7, -290.0, false, 12.0)
	var top := 0.0
	for i in 60 * 9:
		if i % 6 == 0:
			traffic.look_ahead(fast)
		await get_tree().physics_frame
		top = maxf(top, fast.speed)
	check(fast.state == TrafficCar.State.DRIVES and top > 14.0, "who drives away from it hurries, %.0f km/h where one drives 47" % (top * 3.6))


## A car at the kerb begins exactly where it stands, and is on its lane a little later, without a jump.
func test_pulls_out_from_the_kerb() -> void:
	traffic.set_physics_process(false)
	Game.mode = Game.Mode.TRIPOD
	Game.phase = Game.Phase.INVASION
	for id: int in [0, 9, 10, 11]:
		var home := Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0 + (3.0 if id % 2 else -2.0))), Vector3(-203.0 + id, 0.0, 3.1))
		town.parked[id].place = home
		var car: TrafficCar = null
		for i in 400:
			if traffic._flight.pull_out(Vector3(-60.0, 0.0, 0.0), traffic._roads):
				if traffic.cars[-1].id == id:
					car = traffic.cars[-1]
					break
				traffic.give_back(traffic.cars[-1], traffic.cars[-1].home)
		check(car != null, "number %d sets out" % id)
		if car == null:
			continue
		check(car.global_position.distance_to(home.origin) < 0.3, "from where it stands, %.2f m" % car.global_position.distance_to(home.origin))
		check(rad_to_deg(car.global_basis.z.angle_to(home.basis.z)) < 4.0, "looking the same way")
		var before := car.global_position
		var jump := 0.0
		for i in 60 * 8:
			await get_tree().physics_frame
			jump = maxf(jump, car.global_position.distance_to(before) * 60.0 - absf(car.speed))
			before = car.global_position
		check(jump < 1.0, "it rolls and does not jump, %.2f m/s" % jump)
		check(car.global_position.x > home.origin.x + 25.0 and absf(car.global_position.z - 1.75) < 0.2, "and is on its lane then: %s" % car.global_position)
		traffic.drop(car)
		town.out.clear()
		town.parked[id].place.origin = Vector3(0.0, 0.0, 550.0)


## The ray and the stamp reach cars that are out of the world: whoever sits in them is beside them first.
func test_blows_find_cars() -> void:
	traffic.set_physics_process(false)
	for kind: StringName in [&"beam", &"foot"]:
		crowd.came_out.clear()
		var radius := 2.6 if kind == &"beam" else 9.0
		var car := _on_the_road(4, -300.0, true, 14.0)
		await wait_physics(20)
		var at := car.global_position + Vector3(radius * 0.8, 0.0, 1.0)
		var here := car.global_position
		Game.world.apply_impact(at, radius, 0.8, kind)
		check(traffic.cars.is_empty() and town.parked[4].wrecked, "%s: a car that drives is hit" % kind)
		check(town.parked[4].place.origin.distance_to(here) < 0.3, "where it was")
		check_eq(crowd.came_out.size(), 1, "its driver is out of it")
		check(apart(crowd.came_out[0], at) > radius + 2.0, "%.1f m from the middle of the blow" % apart(crowd.came_out[0], at))
		town.parked[4].wrecked = false
	# What strikes a roof beside the road does not strike the car under it, and bumps are the car's own.
	var spared := _on_the_road(5, -300.0, true, 14.0)
	Game.world.apply_impact(spared.global_position + Vector3(1.0, 7.0, 0.0), 2.6, 0.8, &"beam")
	Game.world.apply_impact(spared.global_position + Vector3(1.0, 0.0, 0.0), 1.0, 0.8, &"bump")
	check(traffic.cars.size() == 1, "nothing else is taken for it")
	# Sixty rays a second far from all of them.
	for id in 7:
		_on_the_road(20 + id, -400.0 + id * 60.0, true, 0.0)
	var began := Time.get_ticks_usec()
	for i in 6000:
		Events.blow_coming.emit(Vector3(900.0, 0.0, 900.0), 2.6, &"beam")
	var each := (Time.get_ticks_usec() - began) / 6000.0
	check(each * 60.0 < 2000.0, "sixty a second cost %.2f ms in a second, with %d cars out" % [each * 0.06, traffic.cars.size()])
	print("        one blow far from %d cars: %.1f microseconds" % [traffic.cars.size(), each])
