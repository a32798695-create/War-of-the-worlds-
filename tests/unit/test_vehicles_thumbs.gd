extends VehiclesCase
## Somebody with two thumbs on two arrows, who sees and acts a fifth of a second late and can only press
## fully left, fully right or nothing, keeps the car in a lane three metres wide.

const LATE := 12
## A thumb does not tap shorter than this, steps of a sixtieth.
const TAP := 5
## How far ahead he thinks, seconds.
const SOON := 0.75


## Drives along a road that winds by `bend` (1/m, left and right in turn, every `length` metres).
## Returns how far the car strays from the middle of the lane at most, and how often a thumb moves.
func _wind(kind: String, fast: float, bend: float, length: float) -> Vector3:
	await bring(load("res://resources/vehicles/%s.tres" % kind) as CarKind, Vector3(0, 0, 1400))
	# The middle of the lane, step by step of one metre.
	var points := PackedVector3Array()
	var at := Vector3(0, 0, 1400)
	var yaw := 0.0
	for i in 1400:
		points.append(at)
		if i > 200:
			var share := fposmod(i - 200.0, length * 2.0) / length
			yaw += (bend if share < 1.0 else -bend) * smoothstep(0.0, 0.25, fposmod(share, 1.0)) * (1.0 - smoothstep(0.75, 1.0, fposmod(share, 1.0))) * (0.5 if i < 200 + length else 1.0)
		at += Vector3(-sin(yaw), 0.0, -cos(yaw))
	var seen: Array[float] = []
	var pressed := 0
	var held := 0
	var most := 0.0
	var sum := 0.0
	var count := 0
	var presses := 0
	var near := 0
	for i in 60 * 60:
		car.pedal = clampf((fast - car.speed) * 0.8, 0.0, 1.0)
		car.brake = clampf((car.speed - fast - 1.0) * 0.3, 0.0, 1.0)
		var here := car.global_position
		while near < points.size() - 2 and points[near + 1].distance_squared_to(here) < points[near].distance_squared_to(here):
			near += 1
		if near > 1250:
			break
		var way := (points[near + 1] - points[near]).normalized()
		var off := (here - points[near]).dot(way.cross(Vector3.UP))
		if near > 190:
			most = maxf(most, absf(off))
			sum += off * off
			count += 1
		# He sees where the car will be in a moment if nothing changes, and how far that is from the
		# middle of the lane there; a fifth of a second later his thumb acts on it.
		var pace := car.linear_velocity
		pace.y = 0.0
		var soon := here + pace.rotated(Vector3.UP, car.angular_velocity.y * SOON * 0.5) * SOON
		var there := mini(near + int(car.speed * SOON), points.size() - 2)
		var road := (points[there + 1] - points[there]).normalized()
		seen.append((soon - points[there]).dot(road.cross(Vector3.UP)))
		var known := seen[maxi(seen.size() - 1 - LATE, 0)]
		var wish := pressed
		if absf(known) < 0.10 or signf(known) == pressed:
			wish = 0
		if absf(known) > 0.28:
			wish = -int(signf(known))
		held += 1
		if wish != pressed and held >= TAP:
			presses += int(wish != 0)
			pressed = wish
			held = 0
		car.wheel = pressed
		await get_tree().physics_frame
	car.queue_free()
	return Vector3(most, sqrt(sum / maxf(count, 1.0)), presses)


func test_two_thumbs_keep_the_lane() -> void:
	await lay()
	for case: Array in [["car_a", 9.0, 0.020, 45.0], ["car_a", 13.9, 0.010, 70.0], ["van", 13.9, 0.010, 70.0], ["pickup", 13.9, 0.010, 70.0], ["car_a", 25.0, 0.003, 120.0]]:
		var way := await _wind(case[0], case[1], case[2], case[3])
		var room := 1.5 - (load("res://resources/vehicles/%s.tres" % case[0]) as CarKind).shape.size.x * 0.5
		check(way.x < room, "%s at %.0f km/h strays %.2f m, there is room for %.2f" % [case[0], case[1] * 3.6, way.x, room])


## What one tap does, and how long it takes to the end.
func test_a_tap_is_a_small_correction() -> void:
	await lay()
	for fast: float in [3.0, 8.0, 13.9, 27.8]:
		await bring(load("res://resources/vehicles/car_a.tres") as CarKind, Vector3(0, 0, 1200))
		for i in 1500:
			car.pedal = clampf((fast - car.speed) * 0.8, 0.0, 1.0)
			await get_tree().physics_frame
			if car.speed > fast - 0.3 and i > 60:
				break
		car.pedal = 0.15
		var yaw := car.global_rotation.y
		car.wheel = 1.0
		await wait_physics(6)
		car.wheel = 0.0
		await wait_physics(60)
		var tap := rad_to_deg(absf(angle_difference(yaw, car.global_rotation.y)))
		car.wheel = 1.0
		var full := 0
		var begin := car.global_rotation.y
		var at_half := 0.0
		for i in 120:
			await get_tree().physics_frame
			if full == 0 and car.steering.now > 0.98:
				full = i + 1
			if i == 29:
				at_half = rad_to_deg(absf(angle_difference(begin, car.global_rotation.y)))
		check(tap < 2.0 and tap > 0.15, "a tap at %.0f km/h turns by %.2f degrees" % [fast * 3.6, tap])
		check(full > 24 and full < 56, "held, the wheel is at its end after %.2f s" % (full / 60.0))
		check(at_half > 2.0, "and half a second turns the car by %.1f degrees" % at_half)
		car.queue_free()
