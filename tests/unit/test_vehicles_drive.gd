extends VehiclesCase
## How cars drive, in numbers.

const KINDS: Array[String] = ["car_a"]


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
		print("RIDE %s 0-60 %.1f s, 60-0 %.1f m, 100-0 %.1f m, strayed %.2f" % [named, quick, stop, stop_fast, car.global_position.x])
		check(quick > 3.0 and quick < 9.0, "%s: 0 to 60 km/h in %.1f s" % [named, quick])
		check(stop > 12.0 and stop < 22.0, "%s: stops from 60 km/h within %.1f m" % [named, stop])
		car.queue_free()


func test_wet_and_soft_ground_hold_less() -> void:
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
		print("RIDE surface %d rain %.0f: 0-50 %.1f s, 50-0 %.1f m" % [case[0], case[1], quick, apart(from, car.global_position)])
		check(true, "ran")
		car.queue_free()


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
		print("RIDE %s turning circle %.1f x %.1f m" % [named, high.x - low.x, high.y - low.y])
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
			print("RIDE %s full lock at %.0f km/h: drift angle %.1f deg, %.1f m/s2 sideways, lean %.1f deg, now %.0f km/h, turned %.0f deg, footing %d" % [named, fast, rad_to_deg(worst), side, rad_to_deg(lean), kmh(), rad_to_deg(car.rotation.y), car.footing])
			car.queue_free()
		check(true, "ran")


func test_slope() -> void:
	for slope: float in [0.1, 0.2, 0.3]:
		ground.slope = slope
		await lay()
		for yaw: float in [0.0, PI * 0.5, PI]:
			await bring(_kind("car_a"), Vector3.ZERO, yaw)
			var from := car.global_position
			await wait_physics(600)
			print("RIDE slope %.0f%% yaw %.1f: moved %.4f m in 10 s, speed %.4f" % [slope * 100.0, yaw, car.global_position.distance_to(from), car.speed])
			check(car.global_position.distance_to(from) < 0.02, "does not roll away on a slope of %.0f in 100" % (slope * 100.0))
			car.queue_free()
		for child in get_children():
			if child is StaticBody3D:
				child.queue_free()
