extends VehiclesCase
## A car never touches anybody: not even who stands still in front of it, while its driver keeps his
## foot down.

const KINDS: Array[String] = ["car_a", "van", "utility"]

var _watch: CarWatch


func _drive(seconds: float, pedal: float, back := 0.0, wheel := 0.0, top := INF) -> float:
	var nearest := INF
	for i in int(seconds * 60.0):
		car.pedal = pedal if car.speed < top else 0.0
		car.back = back if car.speed > -top else 0.0
		car.wheel = wheel
		_watch.look(car, 1.0 / 60.0)
		await get_tree().physics_frame
		for at in people.stand:
			nearest = minf(nearest, _gap(at))
	return nearest


## Metres from the car's sides to a point, 0 inside.
func _gap(at: Vector3) -> float:
	var here := car.global_transform.affine_inverse() * at
	var s := car.kind.shape.size
	return Vector2(maxf(absf(here.x) - s.x * 0.5, 0.0), maxf(absf(here.z) - s.z * 0.5, 0.0)).length()


func test_stops_for_who_stands_in_the_road() -> void:
	await lay()
	for named in KINDS:
		for case: Array in [[8.0, 0.0], [16.7, 0.0], [28.0, 0.0], [16.7, 1.0]]:
			_watch = CarWatch.new()
			air.rain = case[1]
			people.stand.clear()
			await bring(load("res://resources/vehicles/%s.tres" % named) as CarKind, Vector3(0, 0, 1200))
			await _drive(24.0, 1.0, 0.0, 0.0, case[0])
			people.stand.append(car.global_transform * Vector3(0.3, 0.0, -130.0))
			var top: float = case[0]
			var nearest := await _drive(130.0 / top + 8.0, 1.0, 0.0, 0.0, top)
			var text := "%s at %.0f km/h, rain %.0f" % [named, case[0] * 3.6, case[1]]
			check(nearest > 0.35, "%s: stops %.2f m before the person" % [text, nearest])
			check(absf(car.speed) < 0.05 and nearest < 12.0, "%s: and stands there, %.1f m/s, %.1f m" % [text, car.speed, nearest])
			people.stand.clear()
			await _drive(3.0, 1.0)
			check(car.speed > 2.0, "%s: drives on when the way is free" % text)
			car.queue_free()


func test_looks_round_the_bend_and_behind() -> void:
	await lay()
	var kind := load("res://resources/vehicles/car_a.tres") as CarKind
	for side: float in [-1.0, 1.0]:
		# Where does the car go with its wheel turned? There somebody stands the next time.
		_watch = CarWatch.new()
		await bring(kind)
		await _drive(2.6, 0.6, 0.0, side, 5.0)
		var there := car.global_transform * Vector3(0.0, 0.0, -kind.shape.size.z * 0.5)
		car.queue_free()
		await bring(kind)
		people.stand.assign([there])
		check(await _drive(6.0, 0.6, 0.0, side, 5.0) > 0.3, "stops in a bend to side %.0f" % side)
		people.stand.clear()
		car.queue_free()
	await bring(kind)
	people.stand.assign([Vector3(0.2, 0.0, 9.0)])
	check(await _drive(7.0, 0.0, 1.0) > 0.3, "stops before who stands behind it")
	check(car.global_position.z > 1.0, "but it did go back as far as it could: %.1f m" % car.global_position.z)
	await _drive(3.0, 1.0)
	check(car.global_position.z < 1.0, "and may leave to the front")


## Thrown sideways it goes where its nose does not point: who is there is told, and who stands before
## its nose is not bothered.
func test_asks_for_room_where_it_slides() -> void:
	await lay()
	for angle: float in [60.0, 90.0, 125.0, -75.0]:
		await bring(load("res://resources/vehicles/car_a.tres") as CarKind, Vector3.ZERO, deg_to_rad(angle))
		car.linear_velocity = Vector3(0.0, 0.0, -14.0)
		await wait_physics(1)
		_watch = CarWatch.new()
		people.found = 0
		people.stand.assign([Vector3(0.4, 0.0, -16.0)])
		_watch.look(car, 1.0)
		check(people.found > 0 and car.held == 1.0, "at %.0f degrees: whoever stands where it slides to is told" % angle)
		_watch = CarWatch.new()
		people.found = 0
		people.stand.assign([car.global_transform * Vector3(0.0, 0.0, -14.0)])
		if absf(cos(deg_to_rad(angle))) < 0.3:
			_watch.look(car, 1.0)
			check(people.found == 0 and car.held == 0.0, "at %.0f degrees: not who stands before its nose" % angle)
		people.stand.clear()
		car.queue_free()
