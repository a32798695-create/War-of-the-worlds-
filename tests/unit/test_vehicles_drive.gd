extends VehiclesCase
## How cars drive, in numbers.

const KINDS: Array[String] = ["car_a", "car_b", "car_c", "pickup", "van", "utility"]
## What such a car does in life, with some room: seconds from 0 to 60 km/h, metres to stop from 60,
## and across the circle its middle drives at full lock.
const LIFE := {
	"car_a": [5.0, 8.0, 15.0, 21.0, 7.0, 10.0], "car_b": [5.5, 9.0, 15.0, 21.0, 6.5, 9.5], "car_c": [4.5, 7.5, 15.0, 21.0, 7.5, 10.5],
	"pickup": [5.0, 9.0, 16.0, 23.0, 8.5, 12.0], "van": [6.0, 10.0, 16.0, 24.0, 8.5, 12.0], "utility": [4.5, 8.5, 16.0, 23.0, 7.5, 11.5]}


func _kind(named: String) -> CarKind:
	return load("res://resources/vehicles/%s.tres" % named) as CarKind


## Drives until this speed (km/h) is reached, straight ahead. Seconds it took, or INF.
func _reach(goal: float, patience := 40.0) -> float:
	car.pedal = 1.0
	var steps := 0
	while kmh() < goal:
		await get_tree().physics_frame
		steps += 1
		if steps > patience * 60.0:
			return INF
	car.pedal = 0.0
	return steps / 60.0


func test_it_stands_on_its_springs() -> void:
	await lay()
	for named in KINDS:
		await bring(_kind(named))
		var from := car.global_position
		await wait_physics(120)
		var weight := 0.0
		for w in car.wheels:
			check(w.touching, "%s: every wheel is on the ground" % named)
			check(absf(w.lift) < 0.01, "%s: stands as it was built: %.3f" % [named, w.lift])
			weight += w.load
		check_near(weight, car.mass * 9.81, car.mass * 0.2, "%s: the wheels carry it" % named)
		check(apart(from, car.global_position) < 0.005 and absf(car.speed) < 0.01, "%s: and it stands still" % named)
		car.queue_free()


func test_speed_and_brakes() -> void:
	await lay()
	for named in KINDS:
		await bring(_kind(named), Vector3(0, 0, 1300))
		var quick := await _reach(60.0)
		var from := car.global_position
		car.brake = 1.0
		while car.speed > 0.05:
			await get_tree().physics_frame
		var stop := apart(from, car.global_position)
		await wait_physics(60)
		check(absf(car.speed) < 0.02, "%s: it stands after braking" % named)
		car.brake = 0.0
		await _reach(100.0)
		from = car.global_position
		car.brake = 1.0
		while car.speed > 0.05:
			await get_tree().physics_frame
		var stop_fast := apart(from, car.global_position)
		car.brake = 0.0
		var life: Array = LIFE[named]
		check(quick > life[0] and quick < life[1], "%s: 0 to 60 km/h in %.1f s" % [named, quick])
		check(stop > life[2] and stop < life[3], "%s: stops from 60 km/h within %.1f m" % [named, stop])
		check(stop_fast > stop * 2.2 and stop_fast < 65.0, "%s: stops from 100 km/h within %.1f m" % [named, stop_fast])
		check(absf(car.global_position.x) < 0.5, "%s: runs straight, %.2f m aside" % [named, car.global_position.x])
		car.queue_free()


func test_wet_and_soft_ground_hold_less() -> void:
	var stops := PackedFloat32Array()
	var starts := PackedFloat32Array()
	for case: Array in [[WorldProvider.Surface.ASPHALT, 0.0], [WorldProvider.Surface.ASPHALT, 1.0], [WorldProvider.Surface.GRAVEL, 0.0], [WorldProvider.Surface.GRASS, 0.0], [WorldProvider.Surface.GRASS, 1.0], [WorldProvider.Surface.FIELD, 1.0]]:
		ground.under = case[0]
		air.rain = case[1]
		await lay()
		await bring(_kind("car_a"), Vector3(0, 0, 1200))
		var quick := await _reach(50.0)
		var from := car.global_position
		car.brake = 1.0
		while car.speed > 0.05:
			await get_tree().physics_frame
		starts.append(quick)
		stops.append(apart(from, car.global_position))
		car.queue_free()
	check(stops[1] > stops[0] * 1.15, "a wet road takes longer to stop on: %.1f and %.1f m" % [stops[0], stops[1]])
	check(stops[2] > stops[0] * 1.2, "so does gravel: %.1f m" % stops[2])
	check(stops[4] > stops[3] * 1.15 and stops[3] > stops[0], "grass, and more so in the rain: %.1f and %.1f m" % [stops[3], stops[4]])
	check(starts[5] > starts[0] * 2.0 and starts[5] < 40.0, "a wet field holds the car back, but it gets on: %.1f s to 50 km/h" % starts[5])


func test_turning() -> void:
	await lay()
	for named in KINDS:
		await bring(_kind(named))
		car.wheel = 1.0
		var low := Vector2.INF
		var high := -Vector2.INF
		for i in 60 * 14:
			car.pedal = 0.35 if car.speed < 3.0 else 0.0
			await get_tree().physics_frame
			if i > 120:
				var at := Vector2(car.global_position.x, car.global_position.z)
				low = low.min(at)
				high = high.max(at)
		var life: Array = LIFE[named]
		check(high.x - low.x > life[4] and high.x - low.x < life[5], "%s: turns in %.1f m" % [named, high.x - low.x])
		car.queue_free()
		for fast: float in [40.0, 70.0, 100.0]:
			await bring(_kind(named), Vector3(0, 0, 1200))
			await _reach(fast)
			car.wheel = 1.0
			var worst := 0.0
			var side := 0.0
			var lean := 0.0
			for i in 60 * 4:
				car.pedal = clampf((fast - kmh()) * 0.2, 0.0, 1.0)
				await get_tree().physics_frame
				var slip := atan2(car.linear_velocity.dot(car.basis.x), absf(car.speed))
				worst = maxf(worst, absf(slip))
				side = maxf(side, absf(car.angular_velocity.y * car.speed))
				lean = maxf(lean, absf(car.rotation.z))
			var at := "%s, full lock at %.0f km/h" % [named, fast]
			check(rad_to_deg(worst) < 30.0, "%s: the tail stays where a thumb can catch it, %.0f degrees" % [at, rad_to_deg(worst)])
			check(car.basis.y.y > 0.95 and car.footing == 4 and rad_to_deg(lean) < 9.0, "%s: stays on its wheels, leans %.1f degrees" % [at, rad_to_deg(lean)])
			check(side > 6.0, "%s: and it does turn, %.1f m/s2" % [at, side])
			car.queue_free()


func test_slope() -> void:
	for slope: float in [0.1, 0.2, 0.3]:
		ground.slope = slope
		await lay()
		for yaw: float in [0.0, PI * 0.5, PI]:
			await bring(_kind("car_a"), Vector3.ZERO, yaw)
			var from := car.global_position
			await wait_physics(600)
			check(car.global_position.distance_to(from) < 0.02, "does not roll away on a slope of %.0f in 100" % (slope * 100.0))
			car.queue_free()
		for child in get_children():
			if child is StaticBody3D:
				child.queue_free()


## On a steep lane with somebody at the wheel: it waits by itself, drives off uphill and goes back uphill
## without rolling the wrong way first, and stays where the handbrake has stopped it.
func test_hill_start() -> void:
	for slope: float in [0.1, 0.2, 0.3]:
		ground.slope = slope
		await lay()
		for named: String in ["car_b", "van", "pickup"]:
			var text := "%s on %.0f in 100" % [named, slope * 100.0]
			# The ground rises to the north: nose up first.
			await bring(_kind(named))
			car.linear_velocity = car.global_basis.z * 1.5
			await wait_physics(150)
			check(car.linear_velocity.length() < 0.03, "%s: rolls back no farther, %.2f m/s" % [text, car.linear_velocity.length()])
			var stood := car.global_position
			await wait_physics(300)
			check(car.global_position.distance_to(stood) < 0.03, "%s: and waits, %.3f m" % [text, car.global_position.distance_to(stood)])
			if slope > 0.25:
				# Steeper than any road of the valley: not every car gets up there backwards.
				car.queue_free()
				continue
			var ahead := -car.global_basis.z
			var back := 0.0
			var time := 0.0
			car.pedal = 1.0
			while car.speed < 20.0 / 3.6 and time < 9.0:
				await wait_physics(1)
				time += 1.0 / 60.0
				back = minf(back, (car.global_position - stood).dot(ahead))
			check(time < 7.0 and back > -0.05, "%s: 20 km/h uphill after %.1f s, %.3f m back first" % [text, time, -back])
			car.queue_free()
			await bring(_kind(named), Vector3.ZERO, PI)
			await wait_physics(120)
			stood = car.global_position
			ahead = -car.global_basis.z
			var down := 0.0
			time = 0.0
			car.back = 1.0
			while car.speed > -2.5 and time < 9.0:
				await wait_physics(1)
				time += 1.0 / 60.0
				down = maxf(down, (car.global_position - stood).dot(ahead))
			check(time < 6.0 and down < 0.05, "%s: backwards uphill after %.1f s, %.3f m down first" % [text, time, down])
			car.back = 0.0
			await wait_physics(180)
			check(absf(car.speed) < 0.05, "%s: stands again without a brake, %.2f m/s" % [text, car.speed])
			car.linear_velocity = -car.global_basis.z * 8.0
			car.handbrake = 1.0
			await wait_physics(300)
			car.handbrake = 0.0
			stood = car.global_position
			await wait_physics(240)
			check(car.global_position.distance_to(stood) < 0.1, "%s: stays where the handbrake stopped it, %.2f m" % [text, car.global_position.distance_to(stood)])
			car.queue_free()
		for child in get_children():
			if child is StaticBody3D:
				child.queue_free()
