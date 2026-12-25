extends AtmosphereCase
## The camera of whoever drives, behind the car and through the driver's eyes: it does not look
## through walls, comes back by itself, and obeys the fingers.

var fleet: VehicleFleet
var car: Car
var view: CarView
## What was between the car and the lens, the first few times.
var _found := PackedStringArray()
var _nearest := INF


func before_each() -> void:
	await start(&"free_roam")
	fleet = Game.vehicles as VehicleFleet
	player.place(_ground(60, 200), 0.0)
	await wait_physics(3)
	car = fleet.bring(-2, &"car_a", Transform3D(Basis.IDENTITY, _ground(62.6, 200)))
	await wait_physics(20)
	tap(&"vehicle")
	for i in 600:
		if fleet.ride.phase == CarRide.Phase.DRIVE:
			break
		await get_tree().physics_frame
	await seconds(1.5)
	view = Game.view as CarView
	check(view != null, "somebody sits at the wheel and looks from the car's camera")


func after_each() -> void:
	for action: StringName in [&"drive_accelerate", &"steer_right"]:
		hold(action, false)
	for key: StringName in [&"drive_view", &"drive_distance"]:
		Settings.set_value(&"gameplay", key, Settings.DEFAULTS[&"gameplay"][key])
	await stop()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Game.world.get_floor_height(x, z) + 0.02, z)


## A wall beside or behind the car, seen from its middle.
func _wall(local: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	Game.world.add_child(body)
	body.global_transform = Transform3D(car.global_basis, car.global_transform * local)


## Look from over the roof to the lens, and along the lens's own edges.
func _watch() -> void:
	var space := view.get_world_3d().direct_space_state
	var lens := view.camera.global_position
	var from := car.global_transform * Vector3(0.0, car.kind.shape.size.y, 0.0)
	_nearest = minf(_nearest, from.distance_to(lens))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, lens, 1, [car.get_rid(), player.get_rid()]))
	if not hit.is_empty() and _found.size() < 5:
		_found.append("a wall at %s before the lens at %s" % [hit["position"], lens])
	var glass := view.get_viewport().get_visible_rect().size
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
		var query := PhysicsRayQueryParameters3D.create(lens, view.camera.project_position(corner * glass, view.camera.near + 0.001), 1, [car.get_rid(), player.get_rid()])
		query.hit_from_inside = true
		if not space.intersect_ray(query).is_empty() and _found.size() < 5:
			_found.append("corner %s of the lens at %s in a wall" % [corner, lens])


func test_nobody_looks_through_a_wall_at_the_wheel() -> void:
	# A yard hardly wider than the car, closed behind it.
	_wall(Vector3(-1.75, 3.0, 0.0), Vector3(0.4, 7.0, 14.0))
	_wall(Vector3(1.75, 3.0, 0.0), Vector3(0.4, 7.0, 14.0))
	_wall(Vector3(0.0, 3.0, 4.2), Vector3(5.0, 7.0, 0.4))
	await wait_physics(2)
	get_tree().process_frame.connect(_watch)
	# Once round level, once looking up, once looking down; degrees.
	for tilt: float in [0.0, -60.0, 90.0]:
		view.drag(Vector2(0.0, tilt))
		for i in 90:
			view.drag(Vector2(4.0, 0.0))
			await get_tree().process_frame
	get_tree().process_frame.disconnect(_watch)
	check(_found.is_empty(), "it stays in the yard: %s" % ", ".join(_found))
	print("        nearest the lens came to the roof: %.2f m" % _nearest)
	check(_nearest > 0.25, "and outside the car (%.2f m)" % _nearest)


func test_it_comes_back_behind_the_car() -> void:
	var before := view.camera.global_position.distance_to(car.global_position)
	view.drag(Vector2(80.0, 0.0))
	await seconds(0.3)
	var aside := absf(angle_difference(view.yaw, car.global_rotation.y))
	check(aside > 0.5, "a finger turns it (%.2f)" % aside)
	await seconds(3.0)
	check(absf(angle_difference(view.yaw, car.global_rotation.y)) > aside * 0.8, "as long as the car stands it stays there")
	hold(&"drive_accelerate")
	await seconds(5.0)
	check(car.speed > 6.0, "the car drives (%.1f m/s)" % car.speed)
	check(absf(angle_difference(view.yaw, car.global_rotation.y)) < 0.12, "and the camera looks ahead again (%.2f)" % angle_difference(view.yaw, car.global_rotation.y))
	hold(&"steer_right")
	await seconds(1.5)
	hold(&"steer_right", false)
	await seconds(1.0)
	check(absf(angle_difference(view.yaw, car.global_rotation.y)) < 0.35, "it follows round a bend (%.2f)" % angle_difference(view.yaw, car.global_rotation.y))
	hold(&"drive_accelerate", false)
	view.magnify(0.5)
	hold(&"drive_brake")
	await seconds(5.0)
	hold(&"drive_brake", false)
	check(view.camera.global_position.distance_to(car.global_position) < before * 0.75, "two fingers bring it nearer")


func test_through_the_eyes_of_the_driver() -> void:
	view.next_mode()
	await seconds(1.0)
	check_eq(view.get_mode(), &"eyes", "the button changes to the eyes")
	check(not view.shows_player(), "the own head is not in the way")
	var local := car.global_transform.affine_inverse() * view.camera.global_position
	var size := car.kind.shape.size
	check(absf(local.x) < size.x * 0.5 and local.y > size.y * 0.5 and local.y < size.y and absf(local.z) < size.z * 0.5, "the eyes are in the car (%s of %s)" % [local, size])
	check(local.x * car.seat.position.x > 0.0, "on the driver's side")
	for i in 60:
		view.drag(Vector2(4.0, 0.0))
		await get_tree().process_frame
	check(absf(angle_difference(view.yaw, car.global_rotation.y)) < 2.4, "nobody turns the head right round")
	view.next_mode()
	await seconds(1.0)
	check(view.shows_player(), "and back behind the car")
