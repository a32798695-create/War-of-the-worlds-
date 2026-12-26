class_name TrafficDriver
extends RefCounted
## What somebody at the wheel sees and does about it: he keeps his distance, stops for people, gives
## way where roads cross, swings out round whatever stands at the kerb, and waits before such a place
## while somebody comes the other way.

## What can stand in a lane.
const STANDING: Array[StringName] = [&"car", &"pickup", &"van", &"utility", &"truck", &"bus", &"tractor", &"trailer", &"car_wreck"]
## Half the width a car needs, and what it keeps beside something that stands.
const HALF := 1.02
const BESIDE := 0.3
## Metres it stops before a narrow place, so that the other can come through.
const BEFORE := 8.0
## Seconds after which one of two who wait for each other loses patience.
const PATIENCE := 5.0
## Size of the squares in which it is remembered what stands there, metres, and for how long, seconds.
const SQUARE := 64.0
const KEPT := 6.0

var traffic: VehicleTraffic

var _squares: Dictionary[Vector2i, Array] = {}
var _kept: Dictionary[Vector2i, float] = {}


func _init(of: VehicleTraffic) -> void:
	traffic = of


## One look. `again` is the time in seconds since the last one.
func look(car: TrafficCar, again: float) -> void:
	if car.is_backing() and room_behind(car, 9.0) < 3.0:
		car.back_no_more()
	car.unseen -= again
	if car.unseen <= 0.0:
		car.unseen = 1.5
		survey(car)
	var front := car.front()
	var stop := car.speed * car.speed / 7.0 + car.speed * 0.5 + 5.0
	var waited := car.person < INF
	car.gap = INF
	car.leading = 0.0
	car.person = INF
	var others := _others(car, stop + 45.0)
	for other in others:
		var far := _meets(car, front, stop + 14.0, other)
		if other.on_foot:
			car.person = minf(car.person, far)
		elif far < car.gap:
			car.gap = far
			car.leading = maxf(other.pace.dot(-car.global_basis.z), 0.0)
	var narrow := _narrow_ahead(car, front, stop + 14.0, others)
	if narrow < car.gap:
		car.gap = narrow
		car.leading = 0.0
	_mind_people(car, front, waited)
	car.waited = car.waited + again if car.speed < 0.1 and car.gap < 12.0 else 0.0


func _mind_people(car: TrafficCar, front: float, waited: bool) -> void:
	var from := car.way.at(front)
	Game.population.make_way(from, car.way.at(front + maxf(car.speed, 2.0) * 2.6), HALF + 0.1, 2.6)
	# From near to far, so that it is known how much road is left before the first of them.
	var brakes := car.speed * car.speed / 9.0 + car.speed * 0.3 + (3.2 if waited else 1.8)
	for share: float in [0.35, 0.65, 1.0]:
		var far := brakes * share
		if Game.population.make_way(from, car.way.at(front + far), HALF + 0.1, far / maxf(car.speed, 2.0)) > 0:
			car.person = minf(car.person, maxf(far - brakes * 0.33, 0.5))
			return


## Metres that are free behind a car, up to `reach`, as one sees them over the shoulder. People there
## are asked to step aside; whoever cannot counts.
func room_behind(car: TrafficCar, reach: float) -> float:
	var tail := car.kind.shape.size.z * 0.5
	var inside := car.global_transform.affine_inverse()
	var free := reach
	for other in _others(car, reach + tail):
		var place := inside * other.place
		var wide := absf(place.basis.x.x) * other.half.x + absf(place.basis.z.x) * other.half.y
		var long := absf(place.basis.x.z) * other.half.x + absf(place.basis.z.z) * other.half.y
		if place.origin.z > 0.0 and absf(place.origin.x) < wide + HALF and absf(place.origin.y) < 2.5:
			free = minf(free, place.origin.z - long - tail)
	var from := car.global_transform * Vector3(0.0, 0.0, tail)
	Game.population.make_way(from, from + car.global_basis.z * minf(reach, 9.0), HALF + 0.1, 1.8)
	if Game.population.make_way(from, from + car.global_basis.z * 4.0, HALF + 0.1, 0.9) > 0:
		free = minf(free, 2.0)
	return free


# --- What moves ------------------------------------------------------------------------------------------------------

## Somebody else on or near the road.
class Other:
	extends RefCounted
	var place := Transform3D.IDENTITY
	var half := Vector2.ONE
	var pace := Vector3.ZERO
	## Comes from the side and goes first: it counts where it will be, not only where it is.
	var crosses := false
	var on_foot := false
	## Waits at a narrow place for somebody else to come through.
	var waits := false


func _others(car: TrafficCar, reach: float) -> Array[Other]:
	var out: Array[Other] = []
	var here := car.global_position
	for one in traffic.cars:
		if one != car and one.global_position.distance_to(here) < reach + 4.0:
			var other := _of(one.global_transform, one.kind.shape.size, -one.global_basis.z * one.speed)
			other.crosses = one.speed > 1.0 and absf(one.global_basis.z.dot(car.global_basis.z)) < 0.8 and traffic.goes_first(one, car)
			other.waits = one.waits
			out.append(other)
	for own in traffic.fleet.cars:
		if own.global_position.distance_to(here) < reach + 4.0:
			var other := _of(own.global_transform, own.kind.shape.size, own.linear_velocity)
			other.crosses = other.pace.length() > 1.0 and absf(own.global_basis.z.dot(car.global_basis.z)) < 0.8
			out.append(other)
	var player := traffic.fleet.get_focus() as PlayerBody
	if player and player.seat == null and player.global_position.distance_to(here) < reach:
		var other := _of(Transform3D(Basis.IDENTITY, player.global_position), Vector3.ONE * 1.2, player.velocity)
		other.crosses = player.velocity.length() > 0.5
		other.on_foot = true
		out.append(other)
	return out


func _of(place: Transform3D, size: Vector3, pace: Vector3) -> Other:
	var other := Other.new()
	other.place = place
	other.half = Vector2(size.x, size.z) * 0.5
	other.pace = pace
	return other


## Metres until the car would touch somebody, INF when it never does.
func _meets(car: TrafficCar, front: float, reach: float, other: Other) -> float:
	var inside := other.place.affine_inverse()
	var run := inside.basis * other.pace
	for i in int(reach / 2.0):
		var far := i * 2.0 + 1.0
		var at := inside * car.way.at(front + far)
		if absf(at.y) > 2.5:
			continue
		if absf(at.x) < other.half.x + HALF and absf(at.z) < other.half.y + 0.4:
			return maxf(far - 1.0, 0.1)
		if other.crosses:
			at -= run * (far / maxf(car.speed, 3.0))
			if absf(at.x) < other.half.x + HALF and absf(at.z) < other.half.y + 2.5:
				return maxf(far - 4.0, 0.1)
	return INF


# --- What stands -----------------------------------------------------------------------------------------------------

## Looks along the road for whatever stands in the lane, and plans how to get round it.
func survey(car: TrafficCar) -> void:
	var way := car.way
	var from := car.along - 25.0
	var to := minf(car.along + 140.0, way.length())
	var found: Array[TrafficWay.Narrow] = []
	var been: Dictionary[Vector2i, bool] = {}
	var s := from + 12.0
	while s < to:
		var square := _square(way.on(s))
		if not been.has(square):
			been[square] = true
			for thing: Array in _standing_in(square):
				_go_round(car, thing[0], thing[1], from, to, found)
		s += 12.0
	for own in traffic.fleet.cars:
		if own.speed < 0.3 and own != traffic.fleet.get_driven():
			_go_round(car, own.global_transform, Vector2(own.kind.shape.size.x, own.kind.shape.size.z) * 0.5, from, to, found)
	for one in traffic.cars:
		if one != car and one.state == TrafficCar.State.LEFT:
			_go_round(car, one.global_transform, Vector2(one.kind.shape.size.x, one.kind.shape.size.z) * 0.5, from, to, found)
	found.sort_custom(func(a: TrafficWay.Narrow, b: TrafficWay.Narrow) -> bool: return a.from < b.from)
	way.narrows = _join(found)


static func _square(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))


## Whatever stands in one square of the map or at its border: place, and half its width and length.
func _standing_in(square: Vector2i) -> Array:
	var now := Time.get_ticks_msec() * 0.001
	if _kept.get(square, -INF) > now:
		return _squares[square]
	if _squares.size() > 60:
		_squares.clear()
		_kept.clear()
	var middle := Vector3((square.x + 0.5) * SQUARE, 0.0, (square.y + 0.5) * SQUARE)
	var out := []
	for object in Game.world.find_objects(STANDING, middle, SQUARE * 0.71 + 5.0):
		out.append([object.place, Vector2(object.size.x, object.size.z) * 0.5])
	_squares[square] = out
	_kept[square] = now + KEPT
	return out


func _go_round(car: TrafficCar, place: Transform3D, half: Vector2, from: float, to: float, found: Array[TrafficWay.Narrow]) -> void:
	var where := car.way.locate(place.origin, from, to, 8.0)
	if where.x == INF or absf(car.way.on(where.x).y - place.origin.y) > 2.5:
		return
	var ahead := car.way.heading(where.x)
	var right := ahead.cross(Vector3.UP)
	var side := place.basis.x.normalized()
	var length := place.basis.z.normalized()
	var wide := absf(side.dot(right)) * half.x + absf(length.dot(right)) * half.y
	var long := absf(side.dot(ahead)) * half.x + absf(length.dot(ahead)) * half.y
	if absf(where.y) - wide > HALF + BESIDE:
		return
	var one := TrafficWay.Narrow.new()
	one.from = where.x - long
	one.to = where.x + long + car.kind.shape.wheelbase()
	one.shift = where.y - wide - HALF - BESIDE if where.y > -0.2 else where.y + wide + HALF + BESIDE
	# As far as the road goes on both sides, and half a metre of its edge.
	var road := traffic.half_at(car.way.on(where.x))
	one.shut = one.shift < HALF - road * 1.5 - 0.5 or one.shift > road * 0.5 - HALF + 0.5
	found.append(one)


## Places that follow each other closely are passed in one go.
func _join(found: Array[TrafficWay.Narrow]) -> Array[TrafficWay.Narrow]:
	var out: Array[TrafficWay.Narrow] = []
	for one in found:
		var last: TrafficWay.Narrow = null if out.is_empty() else out[-1]
		if last and one.from - last.to < TrafficWay.RAMP * 1.6 and signf(one.shift) == signf(last.shift) and not one.shut and not last.shut:
			last.to = maxf(last.to, one.to)
			last.shift = minf(last.shift, one.shift) if one.shift < 0.0 else maxf(last.shift, one.shift)
		elif last and one.from < last.to and signf(one.shift) != signf(last.shift):
			# Something on both sides: through the middle, if there is any.
			last.shut = last.shut or one.shut or absf(one.shift - last.shift) > 0.55
			last.shift = (one.shift + last.shift) * 0.5
			last.to = maxf(last.to, one.to)
		else:
			out.append(one)
	return out


## Metres to where the car has to wait for others at a narrow place, INF when it may go on. Whoever goes
## in lays claim to it, up to where he is back on his own side; nobody drives into that from the front.
func _narrow_ahead(car: TrafficCar, front: float, reach: float, others: Array[Other]) -> float:
	car.waits = false
	var least := _claimed_by_others(car, front, reach)
	var held := car.claim
	car.claim = Vector3.INF
	for one in car.way.narrows:
		if one.to + 4.0 < front - car.kind.shape.size.z or not _needs_all(car, one):
			continue
		var far := one.from - BEFORE - front
		if far > reach:
			break
		if one.shut:
			return minf(least, maxf(far + BEFORE * 0.5, 0.1))
		var end := car.way.on(one.to + TrafficWay.RAMP)
		var goes := far < -3.0 or (held != Vector3.INF and held.distance_to(end) < 25.0) or car.waited > PATIENCE + float(absi(car.id) % 5)
		if not goes and (least < INF or _somebody_comes(car, front, one, others)):
			car.waits = true
			return minf(least, maxf(far, 0.1))
		if far < car.speed * car.speed / 5.0 + 3.0:
			car.claim = end
			least = INF
		break
	return least


## Whether this place can only be passed on the other side of the road.
func _needs_all(car: TrafficCar, one: TrafficWay.Narrow) -> bool:
	return one.shut or one.shift < -(traffic.half_at(car.way.on(one.from)) * 0.5 - 0.35)


func _claimed_by_others(car: TrafficCar, front: float, reach: float) -> float:
	var least := INF
	for one in traffic.cars:
		if one == car or one.claim == Vector3.INF or one.global_basis.z.dot(car.global_basis.z) > -0.5:
			continue
		var where := car.way.locate(one.claim, front - 6.0, front + reach + 20.0, 5.0)
		if where.x == INF or where.x < front + 0.3 or absf(where.y) > 7.0:
			continue
		# Not in a narrow place of its own either.
		for own in car.way.narrows:
			if where.x > own.from - BEFORE and where.x < own.to + TrafficWay.RAMP and front < own.from - BEFORE + 3.0 and _needs_all(car, own):
				where.x = own.from - BEFORE
		least = minf(least, maxf(where.x - front, 0.1))
	return least


func _somebody_comes(car: TrafficCar, front: float, one: TrafficWay.Narrow, others: Array[Other]) -> bool:
	var through := (one.to + 6.0 - front) / maxf(car.speed, 5.0)
	for other in others:
		if other.on_foot or other.place.basis.z.dot(-car.global_basis.z) < 0.5:
			continue
		var where := car.way.locate(other.place.origin, front, one.to + 120.0, 6.0)
		if where.x == INF or where.y > 1.0 or where.x < front + 1.0:
			continue
		if other.waits and where.x > one.to + TrafficWay.RAMP:
			continue
		if where.x < one.to + other.pace.length() * through + 16.0:
			return true
	return false
