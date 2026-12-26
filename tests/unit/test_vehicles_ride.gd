extends AtmosphereCase
## From the offer beside a parked car to standing beside it again, with the keys a player presses.

const NONE := CarRide.Phase.NONE
const DRIVE := CarRide.Phase.DRIVE

var fleet: VehicleFleet
var car: Car


func before_each() -> void:
	await start(&"free_roam")
	fleet = Game.vehicles as VehicleFleet
	player.place(_ground(60, 200), 0.0)
	await wait_physics(3)


func after_each() -> void:
	for action: StringName in [&"drive_accelerate", &"drive_brake", &"drive_reverse", &"steer_left", &"steer_right"]:
		hold(action, false)
	await stop()


## A saloon that stands so far from the player: to the right and ahead.
func _park(aside := 2.6, ahead := 0.0, yaw := 0.0) -> void:
	var at := _ground(player.global_position.x + aside, player.global_position.z - ahead)
	var up := Game.world.get_normal(at.x, at.z)
	var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
	car = fleet.bring(-2, &"car_a", Transform3D(turn, at))
	await wait_physics(20)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Game.world.get_floor_height(x, z) + 0.02, z)


func _until(phase: CarRide.Phase, seconds := 8.0) -> bool:
	for i in int(seconds * 60.0):
		if fleet.ride.phase == phase:
			return true
		await get_tree().physics_frame
	return false


func _sit() -> void:
	await _park()
	tap(&"vehicle")
	check(await _until(DRIVE), "sits at the wheel")
	await wait_physics(60)


func test_a_car_is_offered_to_who_stands_beside_it() -> void:
	check(fleet.get_offer() == null, "nothing here yet")
	var heard: Array[WorldObject] = []
	fleet.offer_changed.connect(func(to: WorldObject) -> void: heard.append(to))
	await _park()
	check(fleet.get_offer() != null and fleet.get_offer().id == -2, "the car beside the player is offered")
	check_eq(heard.size(), 1, "and said once")
	player.place(_ground(60, 230), 0.0)
	await wait_physics(20)
	check(fleet.get_offer() == null, "not from thirty metres away")
	check(not fleet.toggle_ride(), "and then the key does nothing")


func test_in_drive_brake_reverse_out() -> void:
	await _park()
	tap(&"vehicle")
	await wait_physics(4)
	check(Game.view is CarView, "the camera goes over to the car")
	check(not player.can_move, "the feet obey the car's door now")
	check(await _until(DRIVE), "sits at the wheel")
	check(player.seat == car.seat, "in the driver's seat")
	check(fleet.get_driven() == car, "and drives this car")
	await wait_physics(60)
	check(car.engine.running, "the engine runs")
	check(car.model.doors.x < 0.01, "the door is shut")
	hold(&"drive_accelerate")
	await wait_physics(180)
	check(car.speed > 6.0, "it drives off (%.1f m/s after 3 s)" % car.speed)
	check(float(fleet.get_dashboard().speed) > 6.0, "and the instruments show it")
	hold(&"steer_right")
	await wait_physics(40)
	check(car.global_basis.z.x < -0.05, "to the right it turns right")
	hold(&"steer_right", false)
	hold(&"drive_accelerate", false)
	hold(&"drive_brake")
	await wait_physics(12)
	check(car.is_braking, "the brake lamps are lit")
	check(car.model.lamps.y > 0.9, "and shine")
	await wait_physics(200)
	check(absf(car.speed) < 0.1, "it stands")
	hold(&"drive_brake", false)
	hold(&"drive_reverse")
	await wait_physics(120)
	check(car.speed < -1.0, "it goes back (%.1f m/s)" % car.speed)
	check(car.model.lamps.z > 0.9, "with its white lamps on")
	hold(&"drive_reverse", false)
	tap(&"vehicle")
	check(await _until(NONE), "stops and lets the driver out")
	check(player.seat == null and player.can_move, "stands on the own feet")
	check(absf(car.speed) < 0.1 and not car.engine.running, "the car stands with its engine off")
	var beside := (car.global_transform.affine_inverse() * player.global_position)
	check(beside.x < -1.0 and beside.x > -2.2 and absf(beside.z) < 1.5, "beside the driver's door (%s)" % beside)
	await wait_physics(90)
	check(Game.view is PlayerView, "the camera is the walker's again")
	check(car.model.doors.x < 0.01, "the door is shut")


func test_gets_out_on_the_other_side_of_a_wall() -> void:
	await _sit()
	_wall(car.global_transform * Vector3(-1.35, 1.0, 0.0), Vector3(0.3, 3.0, 9.0))
	await wait_physics(2)
	tap(&"vehicle")
	var knock := await _knock(210)
	check_eq(fleet.ride.phase, NONE, "gets out")
	check(car.is_parked(), "the car is parked, and may go back into the world")
	var beside := car.global_transform.affine_inverse() * player.global_position
	check(beside.x > 1.0, "through the other door (%s)" % beside)
	check(knock < 0.6, "the car stays where it is as he climbs out through it (knock of %.2f m/s)" % knock)
	# And it is solid for him again.
	check(player.test_move(player.global_transform, car.global_basis.x * -1.2), "he cannot walk through it afterwards")


func test_put_elsewhere_from_the_seat_the_car_is_not_thrown() -> void:
	await _sit()
	player.place(_ground(car.global_position.x + 14.0, car.global_position.z), 0.0)
	var knock := await _knock(60)
	check(knock < 0.6, "the car keeps its place (knock of %.2f m/s)" % knock)


## The hardest knock the car gets in so many steps: how much its speed changes in one.
func _knock(steps: int) -> float:
	var most := 0.0
	var before := car.linear_velocity
	for i in steps:
		await get_tree().physics_frame
		most = maxf(most, (car.linear_velocity - before).length())
		before = car.linear_velocity
	return most


func test_stays_in_where_there_is_no_room() -> void:
	await _sit()
	for one: Array in [[Vector3(-1.2, 1, 0), Vector3(0.3, 3, 9)], [Vector3(1.2, 1, 0), Vector3(0.3, 3, 9)], [Vector3(0, 1, 2.7), Vector3(4, 3, 0.3)], [Vector3(0, 1, -2.7), Vector3(4, 3, 0.3)]]:
		_wall(car.global_transform * (one[0] as Vector3), one[1])
	await wait_physics(2)
	tap(&"vehicle")
	await wait_physics(90)
	check(fleet.ride.phase == DRIVE and player.seat == car.seat, "nobody is put into a wall")


func test_thinks_better_of_getting_out() -> void:
	await _sit()
	hold(&"drive_accelerate")
	await wait_physics(120)
	hold(&"drive_accelerate", false)
	tap(&"vehicle")
	await wait_physics(20)
	check(car.is_braking, "brakes to let the driver out")
	hold(&"drive_accelerate")
	await wait_physics(120)
	check(fleet.ride.phase == DRIVE and car.speed > 5.0, "a foot on the pedal drives on")


func test_taken_or_put_elsewhere_the_car_stops() -> void:
	await _sit()
	hold(&"drive_accelerate")
	await wait_physics(90)
	player.place(_ground(30, 200), 0.0)
	await wait_physics(3)
	check(fleet.ride.phase == NONE and player.can_move, "the player is free")
	await wait_physics(240)
	check(absf(car.speed) < 0.1, "and the empty car comes to a stop")


func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	Game.world.add_child(body)
	body.global_transform = Transform3D(car.global_basis, at)


func test_a_crash_is_told_once() -> void:
	await _park(2.6, 0.0, 0.0)
	var heard: Array[float] = []
	var listen := func(_what: Node3D, _at: Vector3, hard: float) -> void: heard.append(hard)
	Events.vehicle_crashed.connect(listen)
	tap(&"vehicle")
	check(await _until(DRIVE), "sits at the wheel")
	await wait_physics(80)
	check(heard.is_empty(), "getting in is no crash")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(12, 6, 1)
	wall.add_child(shape)
	add_child(wall)
	wall.global_transform = Transform3D(car.global_basis, car.global_transform * Vector3(0, 0, -26))
	hold(&"drive_accelerate")
	await wait_physics(330)
	hold(&"drive_accelerate", false)
	Events.vehicle_crashed.disconnect(listen)
	check(heard.size() >= 1 and heard.size() <= 3, "the wall is told %d times" % heard.size())
	check(heard.size() > 0 and heard.max() > 0.2 and heard.max() <= 1.0, "and how hard: %s" % [heard])
	wall.queue_free()


## The ray comes down on the car he drives: he stands beside it, unhurt, and the world has the car.
func test_the_ray_on_the_car_he_drives() -> void:
	await _sit()
	var under := car.global_position + Vector3(0.0, 0.0, 1.5)
	Events.blow_coming.emit(under + Vector3(0.0, 8.0, 0.0), 2.6, &"beam")
	Events.blow_coming.emit(under, 1.0, &"bump")
	check(fleet.get_driven() == car, "neither the roof above nor a bump takes it from him")
	Events.blow_coming.emit(under, 2.6, &"beam")
	check(fleet.get_driven() == null and fleet.cars.is_empty(), "the ray does")
	await wait_physics(5)
	var far := Vector2(player.global_position.x - under.x, player.global_position.z - under.z).length()
	check(far > 4.6 and far < 8.0 and player.can_move, "he stands %.1f m from the ray and can run" % far)
