extends Node
## Uses the cars of the valley the way a player does: stands beside one, presses the keys, drives real
## roads, brakes, reverses, parks and gets out, and says what went wrong. Use through
## tools/vehicles/tour.sh.
##
## Options: --acts=ride,road,field,wall (default: ride), --cars=6123,6139 (objects of the world),
## --to=x,z (where `road` goes); with a screen --pictures=/abs/folder. It never plays faster by
## Engine.time_scale: that makes the steps of the physics longer, and no spring survives it.

const SIDE := 2.4
## Sideways acceleration this driver allows himself in bends, m/s², and how he brakes for them.
const BEND := 3.2
const GENTLE := 3.0

var _fleet: VehicleFleet
var _player: PlayerBody
var _pictures := ""
var _faults := PackedStringArray()
var _blows := 0
var _shots := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _option(key: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % key):
			return argument.get_slice("=", 1)
	return fallback


func _run() -> void:
	Settings.path = "user://tool_settings.cfg"
	Game.mode = Game.Mode.HUMAN
	Game.chapter = StringName(_option("chapter", "free_roam"))
	Settings.set_value(&"gameplay", &"drive_view", 0)
	if DisplayServer.get_name() != "headless":
		_pictures = _option("pictures", "")
		DirAccess.make_dir_recursive_absolute(_pictures)
		Settings.set_quality(int(_option("quality", "1")))
		Settings.set_value(&"graphics", &"auto_resolution", false)
		await ViewPoint.first_frame(self)
		ViewPoint.draw(false)
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	await get_tree().physics_frame
	_fleet = Game.vehicles as VehicleFleet
	_player = Game.player as PlayerBody
	for act in _option("acts", "ride").split(","):
		_say("act %s" % act)
		await call(&"_act_" + act)
	_say("%s, %d faults" % ["well" if _faults.is_empty() else "NOT WELL", _faults.size()])
	for fault in _faults:
		_say("fault: %s" % fault)
	get_tree().quit(0 if _faults.is_empty() else 1)


# --- Acts ------------------------------------------------------------------------------------------------------

## In, some way along the road, stop, back, stop, out; then away, until the car stands in the world again.
func _act_ride() -> void:
	for text in _option("cars", "6123").split(","):
		var id := text.to_int()
		if not await _get_in(id):
			continue
		var car := _fleet.ride.car
		var from := car.global_position
		await _picture("seat")
		var graph := Game.world.get_road_graph()
		var start := graph.closest(from)
		var way := _way_on(graph, start, -car.global_basis.z, 60)
		await _follow(way, 90.0)
		_expect(car.global_position.distance_to(from) > 150.0, "car %d came %.0f m far" % [id, car.global_position.distance_to(from)])
		await _press_until(&"drive_brake", func() -> bool: return absf(car.speed) < 0.2, 8.0)
		_expect(absf(car.speed) < 0.3, "car %d stands after braking" % id)
		await _press_until(&"drive_reverse", func() -> bool: return car.speed < -2.0, 5.0)
		if car.speed > -1.5:
			_say("does not go back: %.2f m/s, driven %s, back %.2f, handbrake %.2f, up %.2f, %s" % [car.speed, _fleet.get_driven() == car, car.back, car.handbrake, car.global_basis.y.y, _touches(car)])
		_expect(car.speed < -1.5, "car %d goes back" % id)
		await _get_out(id)


## In, a few metres on, out and away, with many cars: none may stay behind or move by itself.
func _act_swap() -> void:
	for text in _option("cars", "6117,6123,6114,6263,5500,5475,5484,5487,5477,6055").split(","):
		var id := text.to_int()
		var stood := Game.world.get_object(id).place.origin
		if not await _get_in(id):
			continue
		var car := _fleet.ride.car
		_expect(car.global_position.distance_to(stood) < 0.25 and car.global_basis.y.y > 0.8, "%d stands still when it is let loose (%.2f m)" % [id, car.global_position.distance_to(stood)])
		await _press_until(&"drive_accelerate", func() -> bool: return car.speed > 3.0, 2.5)
		await _press_until(&"drive_brake", func() -> bool: return absf(car.speed) < 0.2, 5.0)
		var turned := car.speed
		await _press_until(&"drive_reverse", func() -> bool: return car.speed < -1.6, 4.0)
		_say("%d reached %.1f m/s back from %.1f, %s" % [id, car.speed, turned, _touches(car)])
		await _get_out(id)


## From where the player stands to a far place on the roads.
func _act_road() -> void:
	var id := _option("cars", "6123").get_slice(",", 0).to_int()
	if not await _get_in(id):
		return
	var car := _fleet.ride.car
	var to := _option("to", "2300,2360").split_floats(",")
	var graph := Game.world.get_road_graph()
	var from := graph.closest(car.global_position)
	var points := graph.find_way(from, graph.closest(Vector3(to[0], 0, to[1])))
	var way := _lanes(graph, points)
	var began := Time.get_ticks_msec()
	var long := 0.0
	for i in way.size() - 1:
		long += way[i].distance_to(way[i + 1])
	var result := await _follow(way, long / 4.0 + 60.0)
	_say("%.1f km in %.0f s of play, fastest %.0f km/h, %.1f m off the lane at most, %d blows, %d ms real" % [long / 1000.0, result.x, result.y * 3.6, result.z, _blows, Time.get_ticks_msec() - began])
	_expect(car.global_position.distance_to(way[-1]) < 25.0, "arrived (%.0f m short)" % car.global_position.distance_to(way[-1]))
	await _get_out(id)


func _act_probe() -> void:
	var id := _option("cars", "6123").to_int()
	var object := Game.world.get_object(id)
	var at := object.place
	_say("place %s up %s, ground %.2f floor %.2f" % [at.origin, at.basis.y, Game.world.get_height(at.origin.x, at.origin.z), Game.world.get_floor_height(at.origin.x, at.origin.z)])
	_player.place(at * Vector3(-2.2, 0.5, 0.5), 0.0)
	await _wait(3.0)
	var car := _fleet.fetch(id)
	for i in 14:
		if i == 3:
			car.freeze = false
		await _wait(0.1 if i < 10 else 0.6)
		_say("%d at %s v %s up %.2f wheels %d lifts %s %s" % [i, car.global_position, car.linear_velocity, car.global_basis.y.y, car.footing, car.wheels.map(func(w: CarWheel) -> float: return snappedf(w.lift, 0.01)), _touches(car)])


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


# --- Parts of them -----------------------------------------------------------------------------------------------

func _get_in(id: int) -> bool:
	var object := Game.world.get_object(id)
	_expect(object != null, "object %d is there" % id)
	if object == null:
		return false
	var beside := object.place * Vector3(-object.size.x * 0.5 - 0.9, 0.0, 0.6)
	_player.place(Vector3(beside.x, Game.world.get_floor_height(beside.x, beside.z) + 0.05, beside.z), object.place.basis.get_euler().y - PI * 0.5)
	for i in 600:
		await get_tree().physics_frame
		if i > 60 and Game.world.is_ready_at(_player.global_position, 60.0) and _fleet.get_offer():
			break
	var offer := _fleet.get_offer()
	_expect(offer != null and offer.id == id, "%s %d is offered (%s)" % [object.model, id, offer.id if offer else -1])
	if offer == null:
		return false
	await _picture("offer")
	await _tap(&"vehicle")
	await _wait(1.0)
	await _picture("door")
	for i in 600:
		if _fleet.get_driven():
			break
		await get_tree().physics_frame
	_expect(_fleet.get_driven() != null, "sits in %s %d" % [object.model, id])
	if _fleet.get_driven() == null:
		return false
	var car := _fleet.ride.car
	_blows = 0
	car.struck.connect(func(_at: Vector3, change: Vector3) -> void: _blows += int(change.length() > 2.0))
	await _wait(1.0)
	_expect(car.engine.running, "the engine of %d runs" % id)
	return true


func _get_out(id: int) -> void:
	var car := _fleet.ride.car
	await _tap(&"vehicle")
	# Nothing may give the car a knock while its driver climbs out and stands beside it.
	var knock := 0.0
	var when := ""
	var before := car.linear_velocity
	var after := 0
	for i in 990:
		await get_tree().physics_frame
		var change := (car.linear_velocity - before).length()
		before = car.linear_velocity
		if change > knock:
			knock = change
			when = "%s, step %d after" % ["seated" if _player.seat else "on foot", after]
		if not _fleet.ride.is_busy():
			after += 1
			if after > 90:
				break
	_expect(_player.seat == null, "out of car %d" % id)
	_expect(knock < 0.6, "nobody knocks car %d on getting out (%.2f m/s, %s)" % [id, knock, when])
	await _picture("out")
	var left := car.global_transform
	# Up and over: a body that is put elsewhere sweeps through whatever lies between.
	_player.place(_player.global_position + Vector3.UP * 12.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.place(left.origin + left.basis.x * 18.0 + Vector3.UP, 0.0)
	await _wait(3.0)
	var object := Game.world.get_object(id)
	if not _fleet.cars.is_empty():
		_say("still out: rested %.2f, v %s, spin %s, %.1f m from the player, %s" % [car.rested, car.linear_velocity.snapped(Vector3.ONE * 0.01), car.angular_velocity.snapped(Vector3.ONE * 0.01), car.global_position.distance_to(_player.global_position), _touches(car)])
	_expect(_fleet.cars.is_empty(), "car %d went back into the world" % id)
	_expect(object.place.origin.distance_to(left.origin) < 0.3, "where it was left (%.2f m)" % object.place.origin.distance_to(left.origin))
	await _picture("parked", left.origin)


## Points along the road, always on, never back.
func _way_on(graph: RoadGraph, from: int, ahead: Vector3, count: int) -> PackedVector3Array:
	var points := PackedInt64Array([from])
	var way := ahead
	for i in count:
		var best := -1
		var most := -INF
		for next in graph.neighbors(points[-1]):
			if points.has(next) or not graph.may_drive(points[-1], next):
				continue
			var fits := way.normalized().dot((graph.points[next] - graph.points[points[-1]]).normalized()) + graph.half[next] * 0.05
			if fits > most:
				most = fits
				best = next
		if best < 0:
			break
		way = graph.points[best] - graph.points[points[-1]]
		points.append(best)
	return _lanes(graph, points)


func _lanes(graph: RoadGraph, points: PackedInt64Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in points.size():
		var ahead := graph.points[points[mini(i + 1, points.size() - 1)]] - graph.points[points[maxi(i - 1, 0)]]
		ahead.y = 0.0
		out.append(graph.lane_at(points[i], ahead.normalized()))
	return out


## Drives along points with the keys. Returns seconds, highest speed, greatest distance from the way.
func _follow(way: PackedVector3Array, limit: float) -> Vector3:
	var car := _fleet.ride.car
	var at := 0
	var out := Vector3.ZERO
	var stuck := 0.0
	var backed := 0
	var next_picture := 4.0
	while out.x < limit and is_instance_valid(car) and _fleet.ride.car == car:
		await get_tree().physics_frame
		var step := get_physics_process_delta_time()
		out.x += step
		var here := car.global_position
		while at < way.size() - 2 and _flat(way[at + 1], here) < _flat(way[at], here):
			at += 1
		if at >= way.size() - 2:
			break
		var far := clampf(car.speed * 0.75, 5.0, 20.0)
		var i := at
		while i < way.size() - 1 and _flat(way[i], here) < far:
			i += 1
		var to := car.global_transform.affine_inverse() * way[i]
		_hold(&"steer_right", &"steer_left", clampf(atan2(to.x, -to.z) * 2.2, -1.0, 1.0))
		var wish := _speed_for(way, at, car.speed)
		var miss := wish - car.speed
		Input.action_release(&"drive_reverse")
		_hold(&"drive_accelerate", &"drive_brake", clampf(miss * 0.6, -1.0, 1.0) if absf(miss) > 0.4 else 0.15)
		out.y = maxf(out.y, car.speed)
		if at > 3:
			out.z = maxf(out.z, _beside(way, at, here))
		stuck = stuck + step if absf(car.speed) < 0.5 else 0.0
		if stuck > 1.0 and backed < 8:
			# Back a little, the nose swung away from what is in the way, like anybody.
			backed += 1
			stuck = 0.0
			out.x += await _back_off(car, to, 1.2 + 0.35 * backed)
			continue
		if stuck > 4.0:
			_expect(false, "stuck at %s, %s" % [here.snapped(Vector3.ONE), _touches(car)])
			break
		if out.x > next_picture:
			next_picture += float(_option("every", "15"))
			await _picture("drive")
	_hold(&"drive_accelerate", &"drive_brake", 0.0)
	_hold(&"steer_right", &"steer_left", 0.0)
	return out


func _back_off(car: Car, to: Vector3, seconds: float) -> float:
	Input.action_release(&"drive_accelerate")
	_hold(&"steer_right", &"steer_left", -1.0 if to.x > 0.0 else 1.0)
	Input.action_press(&"drive_reverse", 0.8)
	var gone := 0.0
	while gone < seconds:
		await get_tree().physics_frame
		gone += get_physics_process_delta_time()
		if gone > 0.7 and absf(car.speed) < 0.2:
			break
	Input.action_release(&"drive_reverse")
	return gone


## What the car leans against, for the message.
func _touches(car: Car) -> String:
	var out := PackedStringArray()
	var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as CollisionObject3D
		out.append("%s layer %d at %s" % [body.name if body else &"?", PhysicsServer3D.body_get_collision_layer(state.get_contact_collider(i)),
			(car.global_transform.affine_inverse() * state.get_contact_local_position(i)).snapped(Vector3.ONE * 0.01)])
	return "gear %d, %.0f revs, %d wheels, touches %s" % [car.engine.gear, car.engine.revs, car.footing, ", ".join(out)]


## As fast as the next bends allow.
func _speed_for(way: PackedVector3Array, at: int, now: float) -> float:
	var top := float(_option("top", "90")) / 3.6
	var gone := 0.0
	for i in range(at + 1, mini(at + 14, way.size() - 1)):
		gone += _flat(way[i], way[i - 1])
		var a := way[i] - way[i - 1]
		var b := way[i + 1] - way[i]
		var turn := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
		var radius := 9.0 / maxf(turn, 0.01)
		var there := sqrt(BEND * radius)
		top = minf(top, sqrt(there * there + 2.0 * GENTLE * maxf(gone - now * 0.4 - 4.0, 0.0)))
	return maxf(top, 3.0)


func _beside(way: PackedVector3Array, at: int, here: Vector3) -> float:
	var best := INF
	for i in range(maxi(at - 2, 0), mini(at + 3, way.size() - 1)):
		var a := Vector2(way[i].x, way[i].z)
		var b := Vector2(way[i + 1].x, way[i + 1].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2(here.x, here.z), a, b).distance_to(Vector2(here.x, here.z)))
	return best


# --- Hands ----------------------------------------------------------------------------------------------------------

func _hold(plus: StringName, minus: StringName, share: float) -> void:
	for one: Array in [[plus, share], [minus, -share]]:
		if float(one[1]) > 0.01:
			Input.action_press(one[0], one[1])
		else:
			Input.action_release(one[0])


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().physics_frame
		await get_tree().process_frame


func _press_until(action: StringName, done: Callable, limit: float) -> void:
	Input.action_press(action)
	for i in int(limit * 60.0):
		await get_tree().physics_frame
		if done.call():
			break
	Input.action_release(action)


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame


# --- What it says -----------------------------------------------------------------------------------------------------

func _picture(what: String, _at := Vector3.ZERO) -> void:
	if _pictures.is_empty():
		return
	ViewPoint.draw(true)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_pictures.path_join("%02d_%s.png" % [_shots, what]))
	_shots += 1
	ViewPoint.draw(false)


func _expect(good: bool, what: String) -> void:
	_say("%s %s" % ["ok   " if good else "FAULT", what])
	if not good:
		_faults.append(what)


func _say(what: String) -> void:
	print("TOUR %s" % what)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
