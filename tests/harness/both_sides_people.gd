class_name BothSidesPeople
extends RefCounted
## The people's side of BothSides: first steps, a house from its door to the bedroom, a car.

const PARKED: Array[StringName] = [&"car", &"pickup", &"van", &"utility", &"truck", &"bus"]
## The way through the cottage in its own frame: up to the door, hall, living room, stairs, bedroom.
const TO_THE_DOOR := Vector3(-0.6, 0.0, -4.4)
const INSIDE: Array[Vector3] = [Vector3(-0.6, 0.0, -2.2), Vector3(-0.65, 0.0, -0.3), Vector3(-1.9, 0.0, -0.3)]
const UPSTAIRS: Array[Vector3] = [Vector3(-1.9, 0.0, -0.3), Vector3(-0.65, 0.0, -0.3), Vector3(-0.5, 0.0, -2.42), Vector3(0.45, 0.0, -2.42), Vector3(0.42, 0.2, -1.6),
	Vector3(0.42, 2.75, 1.25), Vector3(-0.6, 2.75, 1.2), Vector3(-0.62, 2.75, 0.05), Vector3(-2.0, 2.75, 0.05)]
const OUT: Array[Vector3] = [Vector3(-0.62, 2.75, 0.05), Vector3(-0.6, 2.75, 1.2), Vector3(0.42, 2.75, 1.25), Vector3(0.42, 0.2, -1.6), Vector3(0.45, 0.0, -2.42),
	Vector3(-0.6, 0.0, -2.3), Vector3(-0.6, 0.0, -4.6)]

var _main: BothSides
var _hand: Fingers
var _player: PlayerBody
var _left_at := Vector3.ZERO
var _car := -1
var _car_at := Vector3.ZERO


func _init(main: BothSides) -> void:
	_main = main
	_hand = main.hand


func first_steps() -> void:
	_player = Game.player as PlayerBody
	_main.expect(_hand.get_pad() != null and _hand.get_pad().kind == UiTouchLayouts.Kind.FOOT, "the controls of somebody on foot lie on the picture")
	_main.expect(Game.view.shows_player(), "one sees oneself from behind")
	await _main.picture("start")
	var from := _player.global_position
	_hand.walk(Vector2(0.0, 0.9))
	await _main.wait(1.6)
	_main.expect(_player.global_position.distance_to(from) > 2.5, "the stick walks (%.1f m)" % _player.global_position.distance_to(from))
	_hand.walk(Vector2(0.0, 1.7))
	await _main.wait(1.2)
	_hand.lift(Fingers.WALK)
	await _main.wait(0.8)
	_main.expect(_player.get_ground_speed() > _player.walk_speed + 0.8, "pushed past the ring it runs on by itself (%.1f m/s)" % _player.get_ground_speed())
	_hand.walk(Vector2.ZERO)
	_hand.lift(Fingers.WALK)
	await _main.wait(1.0)
	_main.expect(_player.get_ground_speed() < 0.3, "a touch ends the run")
	var yaw := Game.view.yaw
	for k in 40:
		_hand.look(Vector2(1.0, 0.0))
		await _main.tick()
	_hand.lift(Fingers.LOOK)
	_main.expect(absf(angle_difference(Game.view.yaw, yaw)) > 0.4, "a sliding thumb looks around (%.0f degrees)" % rad_to_deg(absf(angle_difference(Game.view.yaw, yaw))))
	var high := [_player.global_position.y]
	_hand.press_button(&"jump")
	for k in 40:
		await _main.tick()
		high[0] = maxf(high[0], _player.global_position.y)
	_hand.lift(Fingers.PRESS)
	_main.expect(high[0] - from.y > 0.0 or not _player.is_on_floor(), "jump")
	await _main.wait(1.0)
	await _hand.tap_button(&"crouch")
	await _main.wait(0.5)
	_main.expect(_player.crouched, "crouch")
	await _hand.tap_button(&"crouch")
	await _main.wait(0.5)
	_main.expect(not _player.crouched, "and stand again")
	await _hand.tap_button(&"view")
	await _main.wait(0.6)
	_main.expect(Game.view.get_mode() == &"eyes", "the camera button leads into the eyes")
	await _main.picture("eyes")
	await _hand.tap_button(&"view")
	await _main.wait(0.6)
	_main.expect(Game.view.get_mode() == &"behind", "and out again")
	var far := float(Settings.get_value(&"gameplay", &"human_distance"))
	await _hand.pinch(0.5)
	_main.expect(not is_equal_approx(far, float(Settings.get_value(&"gameplay", &"human_distance"))), "two fingers set the distance: %.2f" % float(Settings.get_value(&"gameplay", &"human_distance")))
	Settings.set_value(&"gameplay", &"human_distance", 1.0)
	await _hand.tap_button(&"map")
	await _main.wait(1.2)
	await _main.picture("map")
	await _hand.tap_words("Back")
	await _main.wait(0.8)
	_main.expect(_hand.get_pad() != null, "the map opens and closes")


# --- A house -------------------------------------------------------------------------------------------------------

func visit(row: int) -> void:
	var object := Game.world.get_object(row)
	_main.expect(object != null and object.is_sound(), "a %s stands near the start" % object.model)
	_main.expect(await walk_to(object.place * TO_THE_DOOR, 0.5), "up to its door")
	_main.expect(Game.interiors.get_building_at(_chest()) < 0, "still outside")
	await _main.picture("door")
	_main.expect(await _through(object, INSIDE), "through the door into the living room")
	_main.expect(Game.interiors.get_building_at(_chest()) == row, "now inside this house, in the %s" % Game.interiors.get_room(_chest()))
	await _look_to(object.place.basis.get_euler().y + 2.2, 2.0)
	await _main.picture("living_room")
	await _use_something()
	# Straight at the wall: nobody goes through it.
	var before := object.place.affine_inverse() * _player.global_position
	_hand.walk(Vector2(0.0, 1.0))
	await _main.wait(2.0)
	_hand.lift(Fingers.WALK)
	_main.expect(Game.interiors.get_building_at(_chest()) == row, "walls and furniture hold (came %.1f m)" % (object.place.affine_inverse() * _player.global_position).distance_to(before))
	_main.expect(await _through(object, UPSTAIRS), "back through the hall and up the stairs into the bedroom")
	_main.expect(_player.global_position.y > object.place.origin.y + 2.2, "%.1f m above the ground floor, in the %s" % [_player.global_position.y - object.place.origin.y, Game.interiors.get_room(_chest())])
	await _look_to(object.place.basis.get_euler().y + 1.2, 2.0)
	await _main.picture("bedroom")
	_main.expect(await _through(object, OUT), "down again and out of the door")
	_main.expect(Game.interiors.get_building_at(_chest()) < 0, "outside")
	await _main.picture("outside")


## The first thing within reach that can be used: a lamp, a drawer, a tap, a seat.
func _use_something() -> void:
	var found := ""
	for k in 220:
		_hand.look(Vector2(0.5, 0.25 if k < 60 else 0.0))
		await _main.tick()
		if _hand.is_offered(&"use"):
			found = _player.reach.prompt
			break
	_hand.lift(Fingers.LOOK)
	if found.is_empty():
		_main.say("nothing within reach in this room")
		return
	await _hand.tap_button(&"use")
	await _main.wait(0.8)
	_main.expect(_player.reach.prompt != found or _player.seat != null, "\"%s\" does something" % found)
	if _player.seat:
		_hand.walk(Vector2(0.0, 1.0))
		await _main.wait(1.5)
		_hand.lift(Fingers.WALK)
		_main.expect(_player.seat == null, "and one can get up again")


func _through(object: WorldObject, points: Array[Vector3]) -> bool:
	for point in points:
		if not await walk_to(object.place * point, 0.24, 14.0, 0.75):
			_main.say("stuck at %s on the way to %s" % [(object.place.affine_inverse() * _player.global_position).snapped(Vector3.ONE * 0.01), point])
			return false
	return true


# --- A car ---------------------------------------------------------------------------------------------------------

func drive(row: int) -> void:
	var object := Game.world.get_object(row)
	_main.expect(object != null, "a %s is parked near by" % object.model)
	var side := object.place * Vector3(-object.size.x * 0.5 - 1.0, 0.0, 0.2)
	_main.expect(await walk_far(side), "over to the car")
	_main.expect(await _main.until(_hand.is_offered.bind(&"ride"), 3.0), "\"Get in\" appears beside it")
	await _main.picture("car")
	await _hand.tap_button(&"ride")
	_main.expect(await _main.until(func() -> bool: return Game.vehicles.get_driven() != null, 10.0), "one sits at the wheel")
	if Game.vehicles.get_driven() == null:
		return
	await _main.wait(1.5)
	_main.expect(_hand.get_pad() != null and _hand.get_pad().kind == UiTouchLayouts.Kind.DRIVE, "the controls of a car lie on the picture")
	await _main.picture("seat")
	var car := Game.vehicles.get_driven()
	var from := car.global_position
	await _follow_road(car, 170.0, 45.0)
	_main.expect(car.global_position.distance_to(from) > 80.0, "it drives along the road (%.0f m)" % car.global_position.distance_to(from))
	await _hand.tap_button(&"view")
	await _main.wait(0.5)
	_main.expect(Game.view.get_mode() != &"behind", "the camera button leads into the seat")
	await _main.picture("dashboard")
	await _hand.tap_button(&"view")
	_hand.press_button(&"brake")
	_main.expect(await _main.until(func() -> bool: return absf(_speed()) < 0.3, 8.0), "it brakes until it stands")
	_hand.lift(Fingers.PRESS)
	await _main.wait(0.2)
	_hand.press_button(&"reverse")
	_main.expect(await _main.until(func() -> bool: return _speed() < -1.5, 6.0), "it goes back")
	_hand.lift(Fingers.PRESS)
	_hand.press_button(&"brake")
	await _main.until(func() -> bool: return absf(_speed()) < 0.3, 6.0)
	_hand.lift(Fingers.PRESS)
	var lit: bool = Game.vehicles.get_dashboard().get("lights", false)
	await _hand.tap_button(&"headlights")
	_main.expect(Game.vehicles.get_dashboard().get("lights", false) != lit, "the lamps answer their button")
	await _hand.tap_button(&"klaxon")
	await _hand.tap_button(&"handbrake")
	await _main.picture("stands")
	await _hand.tap_button(&"leave")
	_main.expect(await _main.until(func() -> bool: return Game.vehicles.get_driven() == null and _player.seat == null, 10.0), "one gets out")
	_car = row
	_car_at = car.global_position
	from = _player.global_position
	await _main.wait(0.6)
	_hand.walk(Vector2(0.0, 0.9))
	await _main.wait(2.0)
	_hand.lift(Fingers.WALK)
	_main.expect(_player.global_position.distance_to(from) > 1.0 or _player.get_ground_speed() > 0.5, "and walks away")
	await _main.wait(0.5)
	await _main.picture("parked")
	_left_at = _player.global_position


func _speed() -> float:
	return Game.vehicles.get_dashboard().get("speed", 0.0)


## Along the lane with two arrows, the pedal and the brake, until so many metres are done.
func _follow_road(car: Node3D, metres: float, seconds: float) -> void:
	var graph := Game.world.get_road_graph()
	var way := _lane_ahead(graph, car)
	var gone := 0.0
	var last := car.global_position
	var next := 0
	var left := seconds
	var taken := false
	var still := 0.0
	while gone < metres and left > 0.0 and next < way.size() - 1:
		await _main.tick()
		left -= 1.0 / Engine.physics_ticks_per_second
		var here := car.global_position
		gone += here.distance_to(last)
		last = here
		while next < way.size() - 1 and _flat(way[next], here) < clampf(_speed() * 0.6, 4.5, 9.0):
			next += 1
		var to := car.global_transform.affine_inverse() * way[next]
		var off := atan2(to.x, -to.z)
		_hand.steer(int(signf(off)) if absf(off) > 0.05 else 0)
		var slow := 9.0 if absf(off) < 0.2 else 4.5
		if _speed() < slow - 1.0 and not _hand.is_down(Fingers.PRESS):
			_hand.press_button(&"go")
		elif _speed() > slow:
			_hand.lift(Fingers.PRESS)
		still = still + 1.0 / Engine.physics_ticks_per_second if absf(_speed()) < 0.5 else 0.0
		if still > 2.0:
			still = 0.0
			_main.say("stands at %s with %.0f degrees to go to %s, touching %s" % [here.snapped(Vector3.ONE * 0.1), rad_to_deg(off), way[next].snapped(Vector3.ONE * 0.1), _touched(car)])
			await _back_off(1 if off < 0.0 else -1)
			left -= 2.4
		if not taken and gone > metres * 0.4:
			taken = true
			await _main.picture("drive")
	_hand.lift(Fingers.PRESS)
	_hand.steer(0)
	_main.say("%.0f m in %.0f s, now %.0f km/h" % [gone, seconds - left, _speed() * 3.6])


## A little back with the nose swung away from what is in the way, like anybody.
func _back_off(side: int) -> void:
	_hand.lift(Fingers.PRESS)
	await _main.wait(0.1)
	_hand.steer(side)
	_hand.press_button(&"reverse")
	await _main.wait(2.0)
	_hand.lift(Fingers.PRESS)
	_hand.steer(0)
	await _main.wait(0.3)


func _touched(car: Node3D) -> String:
	var out := PackedStringArray()
	var state := PhysicsServer3D.body_get_direct_state((car as CollisionObject3D).get_rid())
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as Node
		out.append("%s layer %d" % [body.name if body else &"something", PhysicsServer3D.body_get_collision_layer(state.get_contact_collider(i))])
	return ", ".join(out) if not out.is_empty() else "nothing"


func _lane_ahead(graph: RoadGraph, car: Node3D) -> PackedVector3Array:
	var points := PackedInt64Array([graph.closest(car.global_position)])
	var way := -car.global_basis.z
	for i in 60:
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
	var out := PackedVector3Array()
	for i in points.size() - 1:
		var from := graph.points[points[i]]
		var to := graph.points[points[i + 1]]
		var along := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		var right := along.cross(Vector3.UP)
		for k in 3:
			var at := from.lerp(to, k / 3.0)
			var side := graph.half[points[i]] * 0.5
			# Pull out round what is parked at the kerb.
			for thing in Game.world.find_objects(PARKED, at, 12.0):
				var off := thing.place.origin - at
				if absf(off.dot(along)) < 10.0 and off.dot(right) > -1.0 and off.dot(right) < side + 2.5:
					side = minf(side, off.dot(right) - 3.1)
			out.append(at + right * side)
	return out


# --- Coming back --------------------------------------------------------------------------------------------------

func goes_on() -> void:
	_player = Game.player as PlayerBody
	_main.expect(_player != null, "one is a person again")
	if _player == null:
		return
	if _left_at != Vector3.ZERO:
		_main.expect(_player.global_position.distance_to(_left_at) < 0.6, "at the place where one had left (%.1f m)" % _player.global_position.distance_to(_left_at))
	if _car >= 0:
		# Either as a thing of the world again, or still as the car that was driven.
		var object := Game.world.get_object(_car)
		var off := object.place.origin.distance_to(_car_at) if object else INF
		for car in Game.vehicles.get_vehicles():
			off = minf(off, car.global_position.distance_to(_car_at))
		_main.expect(off < 1.0, "and the car stands where it was parked (%.1f m)" % off)
	await _main.picture("back_again")


# --- Walking ------------------------------------------------------------------------------------------------------

func _chest() -> Vector3:
	return _player.global_position + GameSession.CHEST


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _look_to(yaw: float, seconds: float) -> void:
	await _main.until(func() -> bool:
		var off := angle_difference(yaw, Game.view.yaw)
		_hand.look(Vector2(off, 0.0))
		return absf(off) < 0.06, seconds)
	_hand.lift(Fingers.LOOK)


## By the map of walkable ground, as somebody goes who sees the houses and hedges.
func walk_far(to: Vector3) -> bool:
	for attempt in 9:
		var here := _player.global_position
		if _flat(here, to) < 1.6:
			break
		# The map of the ways reaches only so far round the player: walk to its edge, then ask again.
		var path := NavigationServer3D.map_get_path(_player.get_world_3d().navigation_map, here, to, true)
		var known := path.size() > 1 and _flat(path[0], here) < 3.0 and _flat(path[-1], to) < maxf(_flat(here, to) - 2.0, 1.5)
		if not known:
			path = PackedVector3Array([here, to])
		var stuck := false
		for i in range(1, path.size()):
			if not await walk_to(path[i], 0.8 if i < path.size() - 1 else 0.6, 6.0 + _flat(path[i], _player.global_position)):
				_main.say("stuck at %s on the way to %s, %s" % [_player.global_position.snapped(Vector3.ONE * 0.1), path[i].snapped(Vector3.ONE * 0.1), "by the map" if known else "straight on"])
				stuck = true
				break
		if not stuck:
			continue
		# Back and round the thing in the way, like anybody.
		_hand.walk(Vector2(1.0 if attempt % 2 else -1.0, -0.6))
		await _main.wait(1.2)
	_hand.lift(Fingers.WALK)
	_hand.lift(Fingers.LOOK)
	return _flat(_player.global_position, to) < 1.6


## The left thumb pushes straight towards the place, the right one turns the view after it. A shut
## door in the way is opened with its button.
func walk_to(to: Vector3, near: float, patience := 12.0, push := 0.95) -> bool:
	var still := 0.0
	var last := _player.global_position
	while patience > 0.0:
		var here := _player.global_position
		var way := to - here
		if Vector2(way.x, way.z).length() < near and absf(way.y) < 1.2:
			_hand.lift(Fingers.WALK)
			_hand.lift(Fingers.LOOK)
			return true
		var off := angle_difference(Game.view.yaw, atan2(-way.x, -way.z))
		var brisk := push * clampf(Vector2(way.x, way.z).length() / 0.7, 0.45, 1.0)
		_hand.walk(Vector2(-sin(off), cos(off)) * brisk)
		_hand.look(Vector2(-off, _level_out()))
		await _main.tick()
		patience -= 1.0 / Engine.physics_ticks_per_second
		still = still + 1.0 / Engine.physics_ticks_per_second if _player.global_position.distance_to(last) < 0.004 else 0.0
		last = _player.global_position
		if still > 0.25 and _hand.is_offered(&"use") and _player.reach.prompt == "Open door":
			_hand.lift(Fingers.WALK)
			await _hand.tap_button(&"use")
			await _main.wait(0.5)
			still = 0.0
	_hand.lift(Fingers.WALK)
	_hand.lift(Fingers.LOOK)
	return false


## Radians to look down so that the gaze becomes level again.
func _level_out() -> float:
	return clampf(Game.view.pitch + 0.08, -0.3, 0.3) * 0.5
