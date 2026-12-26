extends VehicleTour
## The second half of the tour: other people's cars, a machine that comes down the road, and what a car
## does to fences, signs, walls and fields. Acts: traffic, flee, fence, things, wall,
## field, hill.

const SOFT: Array[String] = ["picket", "hedge_low", "wire", "panel", "post_rail", "mesh_fence", "chain"]
const HARD: Array[String] = ["wall_brick", "wall_stone", "wall_field"]
const THINGS: Array[StringName] = [&"sign_street", &"sign_road", &"litter_bin", &"bin_wheeled", &"bench", &"lamp_street", &"road_works", &"notice_board"]


## Watches the other cars of the valley for some minutes: none through another, a person or anything
## that stands, none stuck for ever. Then a machine comes.
func _act_traffic() -> void:
	var traffic := _fleet.traffic
	var where := _option("to", "")
	if where != "":
		_player.place(Vector3(where.get_slice(",", 0).to_float(), Game.world.get_floor_height(where.get_slice(",", 0).to_float(), where.get_slice(",", 1).to_float()) + 0.05, where.get_slice(",", 1).to_float()))
	await _wait(3.0)
	var stood: Dictionary[int, float] = {}
	var longest := 0.0
	var driven := 0.0
	var touches := 0
	var slowest := 0.0
	var total := 0.0
	var steps := int(_option("seconds", "150").to_float() * 60.0)
	for i in steps:
		await get_tree().physics_frame
		var spent := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		total += spent
		slowest = maxf(slowest, spent)
		for car in traffic.cars:
			if car.state != TrafficCar.State.DRIVES:
				continue
			driven += car.speed / 60.0
			var key := car.get_instance_id()
			stood[key] = stood.get(key, 0.0) + 1.0 / 60.0 if car.speed < 0.1 else 0.0
			if stood[key] > longest:
				longest = stood[key]
				if longest > 25.0 and fmod(longest, 10.0) < 1.0 / 59.0:
					_say("%s stands for %.0f s at %s: gap %.1f person %.1f waits %s claim %s narrows %s" % [car.kind.title, longest, car.global_position.round(), car.gap, car.person, car.waits, car.claim, car.way.narrows.map(func(n: TrafficWay.Narrow) -> String: return "%.0f..%.0f %.1f%s" % [n.from - car.front(), n.to - car.front(), n.shift, " shut" if n.shut else ""])])
		if i % 6 == 0:
			for car in traffic.cars:
				var bump := _runs_into(car)
				if bump != "":
					touches += 1
					if touches <= 12:
						_say("%s at %s, %.1f m/s, touches %s" % [car.kind.title, car.global_position.round(), car.speed, bump])
		if i % 1200 == 1199:
			_say("%d s: %d cars, %.0f m driven, physics step %.2f ms on average, longest %.1f ms: %s" % [i / 60, traffic.cars.size(), driven, total / (i + 1), slowest, traffic.cars.map(func(c: TrafficCar) -> String: return "%s %s %.0f" % [c.kind.title, c.global_position.round(), c.speed * 3.6])])
			slowest = 0.0
	_expect(driven > steps / 60.0 * 12.0, "%.0f m driven by all in %d s" % [driven, steps / 60])
	_expect(touches == 0, "touched something %d times" % touches)
	_expect(longest < 45.0, "nobody stood longer than %.0f s" % longest)


## A real machine comes down the road: everybody near it stops, gets out and runs; the cars stay open, and
## the player drives on with one of them. Then it steps on a car.
func _act_flee() -> void:
	var traffic := _fleet.traffic
	for i in 60 * 40:
		await get_tree().physics_frame
		if traffic.cars.size() >= 3:
			break
	await _wait(4.0)
	var first: TrafficCar = null
	for car in traffic.cars:
		if car.state == TrafficCar.State.DRIVES and (first == null or car.global_position.distance_to(_player.global_position) < first.global_position.distance_to(_player.global_position)):
			first = car
	_expect(first != null, "somebody drives here")
	if first == null:
		return
	var people := Game.population.get_active_count()
	var at := first.way.at(first.along + 75.0) + Vector3(14, 0, 9)
	at.y = Game.world.get_height(at.x, at.z)
	var machine := Game.machines.spawn_machine(at, 0.0)
	_say("a machine at %s, %.0f m from %s at %.0f km/h" % [at.round(), first.global_position.distance_to(at), first.kind.title, first.speed * 3.6])
	var began := first.global_position
	var stopped := -1.0
	for i in 60 * 14:
		await get_tree().physics_frame
		if stopped < 0.0 and first.speed < 0.05:
			stopped = i / 60.0
	_expect(first.state == TrafficCar.State.LEFT, "its driver has left it")
	_expect(stopped > 0.0 and first.global_position.distance_to(began) < 60.0, "it stood after %.1f s and %.0f m" % [stopped, first.global_position.distance_to(began)])
	_expect(first.is_empty(), "nobody sits in it any more")
	_say("door %.2f, lamps %s, %d people about (%d before), nearest %s" % [first.door, first.lights, Game.population.get_active_count(), people, Game.population.find_nearest(first.global_position, 60.0).round()])
	for car in traffic.cars:
		if machine.global_position.distance_to(car.global_position) < VehicleTraffic.TERROR - 15.0:
			_expect(car.state != TrafficCar.State.DRIVES, "%s %.0f m from the machine does not drive on" % [car.kind.title, machine.global_position.distance_to(car.global_position)])
	await _picture("fled", first.global_position)
	# The player takes it.
	var beside := first.global_transform * Vector3(-first.kind.shape.size.x * 0.5 - 1.0, 0.0, 0.3)
	var id := first.id
	_player.place(Vector3(beside.x, Game.world.get_floor_height(beside.x, beside.z) + 0.05, beside.z), first.global_rotation.y - PI * 0.5)
	await _wait(1.0)
	var offer := _fleet.get_offer()
	_expect(offer != null and offer.id == id, "it is offered to the player")
	if offer:
		await _tap(&"vehicle")
		for i in 600:
			if _fleet.get_driven():
				break
			await get_tree().physics_frame
		_expect(_fleet.get_driven() != null, "who sits in it now")
		var from := _player.global_position
		await _press_until(&"drive_reverse", func() -> bool: return false, 4.0)
		_expect(_player.global_position.distance_to(from) > 4.0 or _player.global_position.distance_to(machine.global_position) < 12.0, "and backs away %.0f m" % _player.global_position.distance_to(from))
		# A foot comes down on it while he drives.
		var car := _fleet.ride.car
		if car:
			var foot := car.global_position + car.global_basis.x * 0.8
			Events.machine_footfall.emit(machine, foot, 1.0)
			Game.world.apply_impact(foot, 4.2, 1.0, &"foot")
			await _wait(1.0)
			_expect(_player.seat == null and _player.global_position.distance_to(foot) > 5.0, "a foot flattens it, and he stands %.1f m away" % _player.global_position.distance_to(foot))
			var flat := Game.world.get_object(id)
			_expect(flat != null and flat.wrecked, "the car is a wreck")
			_expect(_player.can_move and not _fleet.ride.is_busy(), "and he can run")


## What a car of the traffic overlaps, or nothing.
func _runs_into(car: TrafficCar) -> String:
	var s := car.kind.shape.size
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(s.x - 0.12, s.y - 0.7, s.z - 0.12)
	query.shape = box
	query.transform = car.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.45 + box.size.y * 0.5, 0.0))
	query.collision_mask = 0xFFFF & ~(1 << 5) & ~(1 << 7)
	query.exclude = [car.get_rid()]
	for hit in _player.get_world_3d().direct_space_state.intersect_shape(query, 4):
		var body: Object = hit.collider
		if body is Node and (body as Node).get_parent() is Node and str((body as Node).name).to_lower().contains("ground"):
			continue
		var layer := PhysicsServer3D.body_get_collision_layer(hit.rid)
		if layer == 1 and PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(hit.rid, hit.shape)) == PhysicsServer3D.SHAPE_HEIGHTMAP:
			continue
		return "%s (layer %d, %s)" % [body.name if body is Node else "?", layer, PhysicsServer3D.body_get_state(hit.rid, PhysicsServer3D.BODY_STATE_TRANSFORM).origin.round()]
	return ""


# --- Into things ---------------------------------------------------------------------------------------------------------

## Through one light fence of each kind, with a run-up of 26 m.
func _act_fence() -> void:
	for named in SOFT:
		var at := await _find_run(named)
		if at == Transform3D.IDENTITY:
			_say("no free %s found" % named)
			continue
		await _ram(named, at, true)


## Over one light thing of each kind.
func _act_things() -> void:
	for kind in THINGS:
		var at := await _find_thing(kind)
		if at == Transform3D.IDENTITY:
			_say("no free %s found" % kind)
			continue
		await _ram(kind, at, true)


## Against a wall: the car stops, is dented, the player sits there unhurt and can back off.
func _act_wall() -> void:
	for named in HARD:
		var at := await _find_run(named)
		if at == Transform3D.IDENTITY:
			_say("no free %s found" % named)
			continue
		await _ram(named, at, false)


## Straight across open country for a minute, over whatever comes.
func _act_field() -> void:
	var from := _option("from", "1500,200").split_floats(",")
	var car := await _sit(StringName(_option("kind", "utility")), Vector3(from[0], 0.0, from[1]), float(_option("yaw", "0.6")))
	var began := car.global_position
	var worst := 1.0
	var wet := 0.0
	Input.action_press(&"drive_accelerate", 0.8)
	for i in int(float(_option("seconds", "60")) * 60.0):
		await get_tree().physics_frame
		worst = minf(worst, car.global_basis.y.y)
		wet = maxf(wet, Game.world.get_water_depth(car.global_position.x, car.global_position.z))
		if i % 600 == 599:
			_say("%.0f m from the start, %.0f km/h, %s, %s" % [car.global_position.distance_to(began), car.speed * 3.6, WorldProvider.Surface.keys()[car.wheels[0].surface], _touches(car)])
			await _picture("field")
	Input.action_release(&"drive_accelerate")
	_say("came %.0f m far, least upright %.2f, deepest water %.2f, health %.2f, %d dents" % [car.global_position.distance_to(began), worst, wet, car.engine.health, car.damage.dents.size()])
	_expect(car.global_position.distance_to(began) > 80.0, "it crosses the fields")
	_expect(car.global_position.y > Game.world.get_height(car.global_position.x, car.global_position.z) - 0.5, "it is not under the ground")
	_leave_it()


## On the steepest lane near the start: parked, waiting without a foot on anything, away uphill, back
## uphill, and stopped by the handbrake on the way down.
func _act_hill() -> void:
	var lane := _steepest(float(_option("within", "2500")))
	_say("the steepest lane: %.0f in 100 at %s" % [lane.basis.z.y * 100.0, lane.origin.round()])
	var up := atan2(-lane.basis.z.x, -lane.basis.z.z)
	for model: StringName in [&"car_b", &"van", &"pickup"]:
		var car := await _sit(model, lane.origin, up)
		car.handbrake = 1.0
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
		Input.action_release(&"drive_accelerate")
		_expect(car.speed > 19.0 / 3.6 and back > -0.15, "%s drives off uphill: 20 km/h after %.1f s, %.2f m back first" % [model, (Engine.get_physics_frames() - began) / 60.0, -back])
		_leave_it()
		await _wait(0.2)
		# Nose down now: backwards means uphill.
		car = await _sit(model, lane.origin, up + PI)
		stood = car.global_position
		ahead = -car.global_basis.z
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
		stood = car.global_position
		var fast := car.speed
		await _press_until(&"handbrake", func() -> bool: return absf(car.speed) < 0.1, 9.0)
		_expect(absf(car.speed) < 0.3, "%s: the handbrake stops it from %.1f m/s downhill in %.0f m" % [model, fast, car.global_position.distance_to(stood)])
		stood = car.global_position
		await _wait(4.0)
		_expect(car.global_position.distance_to(stood) < 0.25, "%s stays there: %.2f m" % [model, car.global_position.distance_to(stood)])
		_leave_it()
		await _wait(0.2)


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


## A car at a place of the open country with the player at its wheel.
func _sit(model: StringName, at: Vector3, yaw: float) -> Car:
	at.y = Game.world.get_floor_height(at.x, at.z) + 0.05
	_player.place(at + Vector3(4.0, 0.3, 0.0))
	for i in 900:
		await get_tree().physics_frame
		if Game.world.is_ready_at(at, 100.0) and i > 60:
			break
	var up := Game.world.get_normal(at.x, at.z)
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var car := _fleet.bring(-2, model, Transform3D(Basis.looking_at(ahead, up), at))
	car.model.clear = 1.0
	_fleet.ride.enter_now(car)
	await _wait(1.0)
	return car


func _leave_it() -> void:
	var car := _fleet.ride.car
	_fleet.ride.drop()
	_player.place(car.global_position + Vector3(3.0, 0.5, 0.0))
	_fleet.cars.erase(car)
	car.queue_free()


## Drives at something with the pedal down and says what that did. at: the place on the ground, -Z the
## way the car goes.
func _ram(what: String, at: Transform3D, breaks: bool) -> void:
	var from := at * Vector3(0.0, 0.0, 26.0)
	var car := await _sit(&"utility", from, at.basis.get_euler().y)
	var before := 0.0
	var least := INF
	var slow := 0.0
	var passed := false
	var hits := PackedStringArray()
	car.struck.connect(func(where: Vector3, change: Vector3) -> void:
		if change.length() > 1.0:
			hits.append("%s by %.1f m/s, %s" % [where.snapped(Vector3.ONE * 0.1), change.length(), _touches(car)]))
	Input.action_press(&"drive_accelerate")
	for i in 600:
		await get_tree().physics_frame
		var here := at.affine_inverse() * car.global_position
		var nose := here.z - car.kind.shape.size.z * 0.5
		if nose > 1.5:
			before = car.speed
		elif here.z > -8.0:
			least = minf(least, car.speed)
			slow = maxf(slow, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if absf(nose) < 1.0 and not passed:
			passed = true
			await _picture(what)
		if here.z < -8.0 or (passed and car.speed < 0.3):
			break
	Input.action_release(&"drive_accelerate")
	var here := at.affine_inverse() * car.global_position
	if not hits.is_empty():
		_say("%s: struck %s" % [what, "; ".join(hits.slice(0, 3))])
	if not breaks:
		await _wait(0.3)
	_say("%s: %.1f m/s before, at least %.1f after, ended %.1f m behind it, longest step %.1f ms, %d dents, health %.2f" % [what, before, least, -here.z, slow, car.damage.dents.size(), car.engine.health])
	if breaks:
		_expect(here.z < -4.0 and least > before * 0.6, "%s gives way" % what)
	else:
		_expect(here.z > 0.0, "%s stops the car" % what)
		_expect(car.damage.dents.size() > 0, "and dents it")
		_expect(_player.seat == car.seat, "the player is still in his seat")
		await _wait(0.5)
		await _picture(what + "_after")
		var back := car.global_position
		await _press_until(&"drive_reverse", func() -> bool: return car.global_position.distance_to(back) > 3.0, 5.0)
		_expect(car.global_position.distance_to(back) > 2.5, "and he can back off")
	_leave_it()
	await _wait(0.3)


## The nearest piece of this kind of fence with 28 m of free ground before it and 12 behind.
func _find_run(named: String) -> Transform3D:
	var world := Game.world as ValleyWorld
	var rows: PackedFloat32Array = world.data.tables["run_data"]
	var spots: Array[Transform3D] = []
	var here := Vector3(-206.0, 0.0, 430.0)
	for i in rows.size() / 5:
		var o := i * 5
		if world.kit.run_names[int(rows[o])] != named:
			continue
		var along := Vector3(cos(rows[o + 3]), 0.0, -sin(rows[o + 3]))
		var at := Vector3(rows[o + 1], 0.0, rows[o + 2]) + along * world.run_length(int(rows[o])) * rows[o + 4] * 0.5
		if at.distance_to(here) > 3000.0:
			continue
		for turn: float in [1.0, -1.0]:
			spots.append(Transform3D(Basis.looking_at(along.cross(Vector3.UP) * turn, Vector3.UP), at))
	return await _first_free(spots, here)


func _find_thing(kind: StringName) -> Transform3D:
	var spots: Array[Transform3D] = []
	var here := Vector3(-206.0, 0.0, 430.0)
	for object in Game.world.find_objects([kind], here, 2500.0):
		if not object.is_sound():
			continue
		var at := object.place.origin
		at.y = 0.0
		for i in 8:
			spots.append(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), at))
	return await _first_free(spots, here)


## The first of these places, from near to far, where the way of the car is flat and free.
func _first_free(spots: Array[Transform3D], here: Vector3) -> Transform3D:
	spots.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.distance_to(here) < b.origin.distance_to(here))
	var world := Game.world as ValleyWorld
	var tries := 0
	for spot in spots:
		var good := true
		var last := NAN
		for step in range(28, -13, -2):
			var at := spot * Vector3(0.0, 0.0, step)
			var high := world.get_floor_height(at.x, at.z)
			if (not is_nan(last) and absf(high - last) > 0.45) or world.get_water_depth(at.x, at.z) > 0.05 or not world.forest.near(at.x, at.z, 3.0).is_empty():
				good = false
				break
			last = high
		if not good:
			continue
		tries += 1
		if tries > 40:
			break
		_player.place(Vector3(spot.origin.x, world.get_floor_height(spot.origin.x, spot.origin.z) + 0.3, spot.origin.z) + spot.basis.z * 12.0)
		for i in 600:
			await get_tree().physics_frame
			if world.is_ready_at(spot.origin, 60.0) and i > 40:
				break
		if _is_way_free(spot):
			return spot
	return Transform3D.IDENTITY


func _is_way_free(spot: Transform3D) -> bool:
	var space := (Game.world as Node3D).get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 1.25
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = Car.TIGHT | 1 << 3
	query.exclude = [_player.get_rid()]
	for step in range(28, -13, -2):
		if step == 0:
			continue
		var at := spot * Vector3(0.0, 0.0, step)
		at.y = Game.world.get_floor_height(at.x, at.z) + 1.5
		query.transform = Transform3D(Basis.IDENTITY, at)
		if not Car.is_free(space, query):
			return false
	return true
