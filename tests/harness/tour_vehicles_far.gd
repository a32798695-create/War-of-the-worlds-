extends VehicleTourRough
## The third part of the tour: the steepest lane of the valley, how far ahead the world is there at
## full speed, and what the scripts of the vehicles cost. Acts: hill, ahead, cost, and all others.


## On the steepest lane near the start: parked, waiting without a foot on anything, away uphill, back
## uphill, and stopped by the handbrake on the way down.
func _act_hill() -> void:
	var lane := _steepest(float(_option("within", "2500")))
	_say("the steepest lane: %.0f in 100 at %s" % [lane.basis.z.y * 100.0, lane.origin.round()])
	var up := atan2(-lane.basis.z.x, -lane.basis.z.z)
	# Nobody waits behind it: this is about the hill.
	_fleet.traffic.set_physics_process(false)
	for one: TrafficCar in _fleet.traffic.cars.duplicate():
		_fleet.traffic.drop(one)
	for model: StringName in [&"car_b", &"van", &"pickup"]:
		var car := await _sit(model, lane.origin, up)
		await _uphill(car, model)
		_leave_it()
		await _wait(0.2)
		# Nose down now: backwards means uphill.
		car = await _sit(model, lane.origin, up + PI)
		await _back_up(car, model)
		_leave_it()
		await _wait(0.2)


## It stands with nobody's foot on anything, and drives off without rolling back.
func _uphill(car: Car, model: StringName) -> void:
	await _wait(1.0)
	var stood := car.global_position
	await _wait(6.0)
	_expect(car.global_position.distance_to(stood) < 0.05, "%s waits without a foot on the brake: %.3f m" % [model, car.global_position.distance_to(stood)])
	var ahead := -car.global_basis.z
	var back := 0.0
	var began := Engine.get_physics_frames()
	Input.action_press(&"drive_accelerate")
	for i in 60 * 12:
		await get_tree().physics_frame
		back = minf(back, (car.global_position - stood).dot(ahead))
		if car.speed > 20.0 / 3.6:
			break
	_say("uphill: %s" % _state_of(car))
	Input.action_release(&"drive_accelerate")
	_expect(car.speed > 19.0 / 3.6 and back > -0.15, "%s drives off uphill: 20 km/h after %.1f s, %.2f m back first" % [model, (Engine.get_physics_frames() - began) / 60.0, -back])


## What may keep a car from going, for the message.
func _state_of(car: Car) -> String:
	return "%.1f m/s, pedal %.2f, brakes %.2f by themselves, %s, on %s with grip %.2f, slides %.1f m/s, %d people within 12 m, %s" % [car.speed, car.pedal, car.held, "beaten by the hill" if car.is_beaten else "pulls",
		WorldProvider.Surface.keys()[car.wheels[0].surface], car.wheels[0].grip, car.slide, Game.population.count_in_radius(car.global_position, 12.0), _touches(car)]


## Backwards up the hill, then down again and stopped by the handbrake, where it stays.
func _back_up(car: Car, model: StringName) -> void:
	var stood := car.global_position
	var ahead := -car.global_basis.z
	var down := 0.0
	Input.action_press(&"drive_reverse")
	for i in 60 * 6:
		await get_tree().physics_frame
		down = maxf(down, (car.global_position - stood).dot(ahead))
		if car.speed < -2.5:
			break
	Input.action_release(&"drive_reverse")
	_expect(car.speed < -1.5 and down < 0.15, "%s goes back uphill: %.1f m/s, %.2f m down first" % [model, -car.speed, down])
	await _press_until(&"drive_brake", func() -> bool: return absf(car.speed) < 0.1, 4.0)
	await _press_until(&"drive_accelerate", func() -> bool: return car.speed > 8.0, 8.0)
	_say("downhill: %s" % _state_of(car))
	stood = car.global_position
	var fast := car.speed
	# Its tail may come round: it stands when it no longer slides sideways either.
	await _press_until(&"handbrake", func() -> bool: return car.linear_velocity.length() < 0.1, 9.0)
	_expect(car.linear_velocity.length() < 0.3, "%s: the handbrake stops it from %.1f m/s downhill in %.0f m" % [model, fast, car.global_position.distance_to(stood)])
	stood = car.global_position
	await _wait(4.0)
	_expect(car.global_position.distance_to(stood) < 0.25, "%s stays there: %.2f m" % [model, car.global_position.distance_to(stood)])


## A place on the right-hand lane of the steepest road, -Z uphill along the ground.
func _steepest(within: float) -> Transform3D:
	var graph := Game.world.get_road_graph()
	var here := Vector3(-206.0, 0.0, 430.0)
	var best := Transform3D.IDENTITY
	var most := 0.0
	for i in graph.points.size():
		if graph.half[i] < 1.9 or _flat(graph.points[i], here) > within:
			continue
		for next in graph.neighbors(i):
			if not graph.may_drive(i, next):
				continue
			var way := graph.points[next] - graph.points[i]
			var long := Vector2(way.x, way.z).length()
			if long < 5.0 or way.y / long <= most:
				continue
			# Two pieces in a row, so that it is a hill and not a step.
			for after in graph.neighbors(next):
				var on := graph.points[after] - graph.points[next]
				var length := Vector2(on.x, on.z).length()
				if length > 5.0 and on.normalized().dot(way.normalized()) > 0.95 and on.y / length > way.y / long * 0.7:
					most = way.y / long
					var level := Vector3(way.x, 0.0, way.z).normalized()
					best = Transform3D(Basis(level.cross(Vector3.UP), Vector3.UP, Vector3(level.x, most, level.z)), graph.lane_at(i, level) + way * 0.5)
	return best


## Full speed along the fastest road, and how far ahead the world is there meanwhile: ground, walls and
## models of houses, metres. --from=x,z --top=km/h --seconds=.
func _act_ahead() -> void:
	var from := _option("from", "-206,430").split_floats(",")
	var graph := Game.world.get_road_graph()
	var i := _fastest(graph, Vector3(from[0], 0.0, from[1]), float(_option("within", "3500")))
	var next := graph.neighbors(i)[0]
	var way := _way_on(graph, i, graph.points[next] - graph.points[i], 400)
	var ahead := way[1] - way[0]
	var car := await _sit(StringName(_option("kind", "car_a")), way[0], atan2(-ahead.x, -ahead.z))
	var least := INF
	var worst := Vector3.ZERO
	var fast := 0.0
	var began := Time.get_ticks_msec()
	var limit := float(_option("seconds", "60"))
	var driving := [true]
	var drive := func() -> void:
		await _follow(way, limit)
		driving[0] = false
	drive.call()
	while driving[0]:
		for n in 6:
			await get_tree().physics_frame
		fast = maxf(fast, car.speed)
		var far := 0.0
		var to := car.linear_velocity.normalized()
		while far < 400.0 and Game.world.is_ready_at(car.global_position + to * (far + 16.0), 12.0):
			far += 16.0
		if car.speed > 20.0 and far < least:
			least = far
			worst = car.global_position
	_say("fastest %.0f km/h; at more than 72 km/h the world is ready at least %.0f m ahead (at %s), %.1f s of play in %.1f s" % [fast * 3.6, least, worst.round(), limit, (Time.get_ticks_msec() - began) / 1000.0])
	_expect(least > 100.0, "the world is always there well before the car")
	_leave_it()


## The point from which one can drive fastest for longest.
func _fastest(graph: RoadGraph, here: Vector3, within: float) -> int:
	var best := 0
	var most := 0.0
	for i in range(0, graph.points.size(), 7):
		if graph.neighbors(i).is_empty() or _flat(graph.points[i], here) > within:
			continue
		var next := graph.neighbors(i)[0]
		if not graph.may_drive(i, next):
			continue
		var way := _way_on(graph, i, graph.points[next] - graph.points[i], 160)
		var sum := 0.0
		for at in range(1, way.size() - 2, 4):
			sum += _speed_for(way, at, 25.0)
		if sum > most:
			most = sum
			best = i
	return best


## What the scripts of the vehicles take from one picture: the player's car at the wheel, the cars of
## others round him, and what all share. The middle one of many times, so that other programs on the
## computer do not count.
func _act_cost() -> void:
	var traffic := _fleet.traffic
	await _wait(12.0)
	var car := await _sit(StringName(_option("kind", "car_a")), Vector3(41.4, 0.0, 537.6), -0.32)
	Input.action_press(&"drive_accelerate", 0.5)
	await _wait(2.0)
	var own: Array[Node] = [_fleet, _fleet.ride]
	own.append_array(car.find_children("*", "Node", true, false))
	own.append(car)
	var all: Array[Node] = []
	all.append_array(traffic.find_children("*", "Node", true, false))
	all.append(traffic)
	var shared: Array[Node] = [_fleet.get_node("Glows"), _fleet.get_node("Dust")]
	for part: Array in [["the player's car", own], ["%d cars of others" % traffic.cars.size(), all], ["lamps and dust", shared]]:
		var steps := await _time(part[1], true)
		var frames := await _time(part[1], false)
		_say("%s: %.3f ms a step, %.3f ms a picture; %.3f ms in all at 60 pictures a second" % [part[0], steps, frames, steps + frames])
	Input.action_release(&"drive_accelerate")
	_leave_it()


## Milliseconds the scripts of these nodes take in one step of the physics, or for one picture.
func _time(nodes: Array[Node], physics: bool) -> float:
	var busy: Array[Node] = []
	for node in nodes:
		if is_instance_valid(node) and node.can_process() and (node.is_physics_processing() if physics else node.is_processing()) and node.has_method(&"_physics_process" if physics else &"_process"):
			busy.append(node)
	var times: Array[float] = []
	for i in 240:
		if physics:
			await get_tree().physics_frame
		else:
			await get_tree().process_frame
		var began := Time.get_ticks_usec()
		for node in busy:
			if not is_instance_valid(node):
				continue
			if physics:
				node.call(&"_physics_process", 0.0001)
			else:
				node.call(&"_process", 0.0001)
		times.append((Time.get_ticks_usec() - began) / 1000.0)
	times.sort()
	return times[times.size() / 2]
