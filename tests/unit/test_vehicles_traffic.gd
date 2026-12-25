extends VehiclesCase
## The other cars: on the right, as fast as the road allows, never through anybody or anything, and
## left behind when a machine comes.

const MODELS: Array[StringName] = [&"car_a", &"car_b", &"car_c", &"pickup", &"van", &"utility"]


## Two roads that cross in the middle of the map, and one round them; parked cars far out.
class Town:
	extends Ground
	var graph := RoadGraph.new()
	var parked: Dictionary[int, WorldObject] = {}
	var out: Dictionary[int, bool] = {}
	var wrecks := 0

	func make() -> void:
		_road([Vector3(-600, 0, 0), Vector3(600, 0, 0)], 3.5, 13.0)
		_road([Vector3(0, 0, -600), Vector3(0, 0, 600)], 2.8, 11.0)
		_road([Vector3(-600, 0, -600), Vector3(600, 0, -600), Vector3(600, 0, 600), Vector3(-600, 0, 600), Vector3(-600, 0, -600)], 3.5, 20.0)
		graph.build()
		for i in 60:
			var one := WorldObject.new()
			one.id = i
			one.model = MODELS[i % MODELS.size()]
			one.kind = &"car" if i % MODELS.size() < 3 else one.model
			var a := TAU * (i + 0.5) / 60.0
			one.place = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0.0, cos(a)) * (190.0 + (i * 37) % 230))
			one.size = Vector3(1.75, 1.5, 4.4)
			parked[i] = one

	## Points every ten metres; where a point is there already, it is used again.
	func _road(corners: Array[Vector3], half: float, pace: float) -> void:
		var before := -1
		for c in corners.size() - 1:
			var steps := roundi(corners[c].distance_to(corners[c + 1]) / 10.0)
			for n in steps + 1:
				var at := corners[c].lerp(corners[c + 1], float(n) / steps)
				var i := -1
				for old in graph.points.size():
					if graph.points[old].distance_to(at) < 1.0:
						i = old
				if i < 0:
					i = graph.points.size()
					graph.points.append(at)
					graph.half.append(half)
					graph.pace.append(pace)
					graph.way.append(0)
					graph.cost.append(1.0)
				if before >= 0 and before != i:
					graph.edges.append_array([before, i])
				before = i

	func get_road_graph() -> RoadGraph:
		return graph

	func find_objects(_kinds: Array[StringName], center: Vector3, radius: float) -> Array[WorldObject]:
		var found: Array[WorldObject] = []
		for id in parked:
			if not out.has(id) and parked[id].place.origin.distance_to(center) < radius:
				found.append(parked[id])
		return found

	func get_object(id: int) -> WorldObject:
		return parked.get(id)

	func take_object(id: int) -> bool:
		if out.has(id):
			return false
		out[id] = true
		return true

	func place_object(id: int, at: Transform3D, wrecked := false) -> bool:
		out.erase(id)
		parked[id].place = at
		parked[id].wrecked = wrecked
		wrecks += int(wrecked)
		return true


class Machines:
	extends MachineProvider
	var one: Node3D

	func get_nearest(_at: Vector3) -> Node3D:
		return one


class Crowd:
	extends Statues
	var came_out: Array[Vector3] = []

	func step_out(at: Vector3, _yaw: float, _fright := 0.0) -> bool:
		came_out.append(at)
		return true


var fleet: VehicleFleet
var traffic: VehicleTraffic
var town: Town
var focus: Node3D
var crowd: Crowd
var _machines: MachineProvider
var _phase: Game.Phase


func before_each() -> void:
	super()
	town = Town.new()
	town.make()
	add_child(town)
	Game.world = town
	crowd = Crowd.new()
	add_child(crowd)
	people = crowd
	Game.population = crowd
	_machines = Game.machines
	_phase = Game.phase
	var machines := Machines.new()
	add_child(machines)
	Game.machines = machines
	Game.phase = Game.Phase.PROLOGUE
	focus = Node3D.new()
	add_child(focus)
	var camera := Camera3D.new()
	camera.position.y = 1.7
	focus.add_child(camera)
	camera.make_current()
	fleet = (load("res://scenes/vehicles/vehicles.tscn") as PackedScene).instantiate() as VehicleFleet
	add_child(fleet)
	await fleet.prepare()
	fleet.set_focus(focus)
	traffic = fleet.traffic


func after_each() -> void:
	Game.machines = _machines
	Game.phase = _phase
	super()


## A car that begins at one point of the graph, towards another.
func _send(model: StringName, from: Vector3, to: Vector3, id: int) -> TrafficCar:
	town.take_object(id)
	var one := traffic.bring(id, model)
	var a := town.graph.closest(from)
	var next := -1
	for n in town.graph.neighbors(a):
		if (town.graph.points[n] - from).dot(to - from) > 0.0 and absf((town.graph.points[n] - from).normalized().dot((to - from).normalized())) > 0.9:
			next = n
	check(traffic._begin(one, Vector2i(a, next)), "a way for %s" % model)
	return one


## Smallest gap between the boxes of two cars, 0 when they touch. The corners tell enough here.
func _between(a: Node3D, a_size: Vector3, b: Node3D, b_size: Vector3) -> float:
	var least := INF
	for pair: Array in [[a, a_size, b, b_size], [b, b_size, a, a_size]]:
		var size: Vector3 = pair[1]
		var other: Vector3 = pair[3]
		for x: float in [-0.5, 0.0, 0.5]:
			for z: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var at := (pair[2] as Node3D).global_transform.affine_inverse() * ((pair[0] as Node3D).global_transform * Vector3(size.x * x, 0.0, size.z * z))
				least = minf(least, Vector2(maxf(absf(at.x) - other.x * 0.5, 0.0), maxf(absf(at.z) - other.z * 0.5, 0.0)).length())
	return least


func test_keeps_right_and_to_the_pace() -> void:
	traffic.set_physics_process(false)
	for model in MODELS:
		var one := _send(model, Vector3(-600, 0, -590), Vector3(-600, 0, 600), 3)
		var off := 0.0
		var top := 0.0
		for i in 1500:
			if i % 7 == 0:
				traffic.look_ahead(one)
			await get_tree().physics_frame
			top = maxf(top, one.speed)
			var at := one.global_position
			if absf(at.x) > 590.0 and absf(at.z) < 560.0:
				# In the middle of its own half, which is the right one.
				off = maxf(off, absf(absf(at.x + 600.0) - 1.75))
		check(off < 0.25, "%s stays %.2f m beside the middle of its lane" % [model, off])
		check(top > 16.0 and top < 20.5, "%s drives %.0f km/h where one drives 72" % [model, top * 3.6])
		check(one.global_position.x < -600.5 and absf(one.global_position.y) < 0.05, "%s is on the right, wheels on the ground: %s" % [model, one.global_position])
		traffic.drop(one)
		town.out.clear()


func test_slows_down_for_a_corner() -> void:
	traffic.set_physics_process(false)
	var one := _send(&"car_a", Vector3(-600, 0, 400), Vector3(-600, 0, 600), 3)
	var worst := 0.0
	var before := one.global_basis.z
	for i in 1500:
		if i % 7 == 0:
			traffic.look_ahead(one)
		await get_tree().physics_frame
		worst = maxf(worst, absf(before.signed_angle_to(one.global_basis.z, Vector3.UP)) * 60.0 * one.speed)
		before = one.global_basis.z
	check(one.global_position.x > -560.0, "round the corner, now at %s" % one.global_position)
	check(worst < 5.0, "at most %.1f m/s² sideways" % worst)


func test_never_touches_anybody() -> void:
	traffic.set_physics_process(false)
	for case: Array in [[40.0, "who has stood there for long"], [9.0, "who steps into the road just before it"], [5.0, "who jumps out right before it"]]:
		var one := _send(&"van", Vector3(-590, 0, 0), Vector3(600, 0, 0), 4)
		people.stand.clear()
		var least := INF
		for i in 1300:
			if i == 420:
				people.stand.append(one.place_at(case[0]))
			if i % 7 == 0:
				traffic.look_ahead(one)
			await get_tree().physics_frame
			for at in people.stand:
				var here := one.global_transform.affine_inverse() * at
				least = minf(least, Vector2(maxf(absf(here.x) - one.kind.shape.size.x * 0.5, 0.0), maxf(absf(here.z) - one.kind.shape.size.z * 0.5, 0.0)).length())
		check(least > 0.35, "stops %.2f m before somebody %s" % [least, case[1]])
		check(one.speed < 0.01, "and waits")
		people.stand.clear()
		for i in 240:
			if i % 7 == 0:
				traffic.look_ahead(one)
			await get_tree().physics_frame
		check(one.speed > 3.0, "and drives on")
		traffic.drop(one)
		town.out.clear()


func test_follows_and_gives_way() -> void:
	# One stands on the road, two come from behind, four meet at the crossing.
	traffic.set_physics_process(false)
	var all: Array[TrafficCar] = []
	all.append(_send(&"car_a", Vector3(-400, 0, 0), Vector3(600, 0, 0), 1))
	all.append(_send(&"utility", Vector3(-440, 0, 0), Vector3(600, 0, 0), 2))
	all.append(_send(&"pickup", Vector3(0, 0, -390), Vector3(0, 0, 600), 3))
	all.append(_send(&"car_b", Vector3(0, 0, 400), Vector3(0, 0, -600), 4))
	all.append(_send(&"van", Vector3(420, 0, 0), Vector3(-600, 0, 0), 5))
	var least := INF
	var who := ""
	var through := 0
	for i in 3600:
		var one := all[i % all.size()]
		traffic.look_ahead(one)
		await get_tree().physics_frame
		for a in all.size():
			for b in range(a + 1, all.size()):
				var gap := _between(all[a], all[a].kind.shape.size, all[b], all[b].kind.shape.size)
				if gap < least:
					least = gap
					who = "%s and %s at %s after %.1f s" % [all[a].kind.title, all[b].kind.title, all[a].global_position.round(), i / 60.0]
	for one in all:
		through += int(one.speed > 1.0)
	check(least > 0.3, "nobody touches: %.2f m between %s" % [least, who])
	check(through >= 4, "and nobody waits for ever: %d of 5 drive" % through)


## Parked cars on the road from west to east: `beside` metres from its middle, to the south above 0.
func _park(along: float, beside: float, turned := 0.0) -> void:
	var one := WorldObject.new()
	one.id = 100 + town.parked.size()
	one.model = &"car_a"
	one.kind = &"car"
	one.size = Vector3(1.75, 1.5, 4.4)
	one.place = Transform3D(Basis(Vector3.UP, -PI * 0.5 + turned), Vector3(along, 0.0, beside))
	town.parked[one.id] = one


func test_goes_round_what_stands_at_the_kerb() -> void:
	traffic.set_physics_process(false)
	# On the right of who drives east, in a row; some on the other side farther on; one left askew.
	for along: float in [-300.0, -293.0, -270.0]:
		_park(along, 2.3)
	for along: float in [-200.0, -190.0]:
		_park(along, -2.3)
	_park(-120.0, 1.9, 0.5)
	var all: Array[TrafficCar] = []
	all.append(_send(&"van", Vector3(-460, 0, 0), Vector3(600, 0, 0), 1))
	all.append(_send(&"car_a", Vector3(-490, 0, 0), Vector3(600, 0, 0), 2))
	all.append(_send(&"utility", Vector3(-60, 0, 0), Vector3(-600, 0, 0), 3))
	all.append(_send(&"pickup", Vector3(-20, 0, 0), Vector3(-600, 0, 0), 4))
	var least := INF
	var touch := INF
	var who := ""
	var turned := 0.0
	for i in 4200:
		traffic.look_ahead(all[i % all.size()])
		await get_tree().physics_frame
		for a in all.size():
			if absf(all[a].global_position.x) < 560.0:
				turned = maxf(turned, absf(all[a].global_basis.z.z))
			for id in town.parked:
				if id >= 100:
					var parked := Node3D.new()
					parked.transform = town.parked[id].place
					add_child(parked)
					least = minf(least, _between(all[a], all[a].kind.shape.size, parked, town.parked[id].size))
					parked.free()
			for b in range(a + 1, all.size()):
				var gap := _between(all[a], all[a].kind.shape.size, all[b], all[b].kind.shape.size)
				if gap < touch:
					touch = gap
					who = "%s and %s at %s" % [all[a].kind.title, all[b].kind.title, all[a].global_position.round()]
		if i % 600 == 599:
			print("RIDE %d s: %s" % [i / 60, all.map(func(o: TrafficCar) -> String: return "%s x %.0f z %.1f v %.1f%s" % [o.kind.title, o.global_position.x, o.global_position.z, o.speed, " waits" if o.waits else ""])])
	check(turned < 0.35, "swings out gently: %.0f degrees at most" % rad_to_deg(asin(turned)))
	check(least > 0.12, "passes parked cars with %.2f m between" % least)
	check(touch > 0.15, "and those who come the other way: %.2f m, %s" % [touch, who])
	check(all[0].global_position.x > 0.0 and all[1].global_position.x > 0.0, "who drives east got through")
	check(all[2].global_position.x < -330.0 and all[3].global_position.x < -330.0, "and who drives west: %s %s" % [all[2].global_position, all[3].global_position])


func test_cars_come_and_go_out_of_sight() -> void:
	var seen := PackedStringArray()
	var came := 0
	var where: Dictionary[int, Vector3] = {}
	for i in 5400:
		# Looks round slowly, as one does.
		focus.rotation.y = i * 0.004
		await get_tree().physics_frame
		var now: Dictionary[int, Vector3] = {}
		for one in traffic.cars:
			var key := one.get_instance_id()
			now[key] = one.global_position
			if not where.has(key) or where[key].distance_to(now[key]) > 5.0:
				came += 1
				if _in_sight(now[key]):
					seen.append("%s appears at %s" % [one.kind.title, now[key].round()])
		for key in where:
			if (not now.has(key) or where[key].distance_to(now[key]) > 5.0) and _in_sight(where[key]):
				seen.append("one vanishes at %s" % where[key].round())
		where = now
	check(came >= 8, "%d times one came" % came)
	check(seen.is_empty(), "nobody sees them come or go: %s" % ", ".join(seen))
	check_eq(traffic.cars.size(), VehicleTraffic.MOST[clampi(Settings.level(), 0, 3)], "as many as this level has")
	for one in traffic.cars:
		check(one.state == TrafficCar.State.DRIVES and one.speed > 1.0, "%s drives" % one.kind.title)
	focus.global_position = Vector3(5000, 0, 0)
	await wait_physics(300)
	check_eq(traffic.cars.size(), 0, "far away from every road none is left")
	check_eq(town.out.size(), 0, "all stand in the world again")


func _in_sight(at: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return at.distance_to(camera.global_position) < 370.0 and camera.is_position_in_frustum(at + Vector3.UP)


func test_left_when_a_machine_comes() -> void:
	for i in 1500:
		await get_tree().physics_frame
	var many := traffic.cars.size()
	var one := traffic.cars[0]
	var machine := Node3D.new()
	add_child(machine)
	(Game.machines as Machines).one = machine
	for car in traffic.cars.duplicate():
		if car != one:
			traffic.give_back(car, car.home)
	machine.global_position = one.global_position + Vector3(60, 0, 40)
	Game.phase = Game.Phase.INVASION
	for i in 420:
		await get_tree().physics_frame
	check(many > 0 and one.state == TrafficCar.State.LEFT, "the car stands")
	check_eq(crowd.came_out.size(), 1, "its driver got out")
	var beside := one.global_transform.affine_inverse() * crowd.came_out[0]
	check(absf(beside.x) > one.kind.shape.size.x * 0.5 + 0.3, "beside it, %.1f m from its middle" % beside.x)
	check(one.door > 0.9 or not one._keeps_door, "the door is open")
	var stored := traffic.save_state()
	check_eq((stored.left as Array).size(), 1, "kept in a stored day")
	check(var_to_bytes(stored).size() < 2000, "which stays small")
	var stood := one.global_position
	var id := one.id
	focus.global_position = stood + Vector3(20, 0, 0)
	# A new day begins with the car parked where it always was.
	town.out.clear()
	traffic.load_state(bytes_to_var(var_to_bytes(stored)))
	await wait_physics(80)
	check(traffic.cars.size() == 1 and traffic.cars[0].global_position.distance_to(stood) < 0.01 and traffic.cars[0].door > 0.9, "and there again with its door open")
	# Going away and coming back changes nothing.
	focus.global_position = stood + Vector3(3000, 0, 0)
	await wait_physics(80)
	check_eq(traffic.cars.size(), 0, "far away the world has it")
	check(not town.out.has(id) and town.parked[id].place.origin.distance_to(stood) < 0.01, "where it was left")
	focus.global_position = stood + Vector3(20, 0, 0)
	await wait_physics(80)
	check(traffic.cars.size() == 1 and traffic.cars[0].door > 0.9, "and open again when one comes back")
	var mine := fleet.fetch(id)
	check(mine != null and traffic.cars.is_empty(), "the player can take it")
	check(mine.global_position.distance_to(stood) < 0.05 and mine.door_goal.x > 0.9, "as it stands there, door open")
	Events.machine_footfall.emit(machine, stood + Vector3(1.0, 0.0, 0.5), 1.0)
	check(fleet.cars.is_empty() and not town.out.has(id), "a foot comes down on it: the world has it, and flattens it")


func test_a_foot_on_a_driven_car() -> void:
	traffic.set_physics_process(false)
	var one := _send(&"pickup", Vector3(-460, 0, 0), Vector3(600, 0, 0), 1)
	for i in 300:
		traffic.look_ahead(one)
		await get_tree().physics_frame
	var foot := one.global_position + Vector3(1.0, 0.0, 1.0)
	Events.machine_footfall.emit(null, foot, 1.0)
	check_eq(traffic.cars.size(), 0, "the world has the car")
	check_eq(crowd.came_out.size(), 1, "its driver is out")
	check(apart(crowd.came_out[0], foot) > 6.5, "%.1f m from the foot" % apart(crowd.came_out[0], foot))
