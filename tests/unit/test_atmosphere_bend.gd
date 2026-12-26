extends FingerCase
## Somebody with two thumbs takes a car round two bends: the left one steers, the right one rests on the
## accelerator. The thumbs are as slow as real ones; still the car has to stay in its lane.

## From seeing where the car goes to moving the thumb, in physics frames.
const REACTS := 12
## A thumb does not touch or let go more often than this, in frames.
const TAPS := 5
## Half of what is free beside the car in a lane.
const LANE := 1.1

var fleet: VehicleFleet
var car: Car
var _lane := PackedVector3Array()


func before_each() -> void:
	UiDevice.use(PlayerControls.Device.TOUCH)
	await start(&"free_roam")
	fleet = Game.vehicles as VehicleFleet
	player.place(_ground(60.0, 200.0), 0.0)
	await wait_physics(3)
	car = fleet.bring(-2, &"car_a", Transform3D(Basis.IDENTITY, _ground(62.6, 200.0)))
	await wait_physics(20)
	tap(&"vehicle")
	for i in 600:
		if fleet.ride.phase == CarRide.Phase.DRIVE:
			break
		await get_tree().physics_frame
	await seconds(1.0)
	check(pad().kind == UiTouchLayouts.Kind.DRIVE, "the controls of a car lie on the picture")


func after_each() -> void:
	UiTouchWheel.pretend_tilt = INF
	Settings.set_value(&"controls", &"drive_controls", Settings.DEFAULTS[&"controls"][&"drive_controls"])
	await stop()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Game.world.get_floor_height(x, z) + 0.02, z)


## Straight on, a bend to the right, one to the left, and straight on again: over open ground, there are no houses.
func _lay_lane(bend: float) -> void:
	_lane.clear()
	var at := Vector2(car.global_position.x, car.global_position.z)
	var way := -car.global_basis.z
	var turned := atan2(way.x, -way.z)
	for part: Vector2 in [Vector2(24.0, 0.0), Vector2(bend * 1.2, 1.0 / bend), Vector2(bend * 1.2, -1.0 / bend), Vector2(20.0, 0.0)]:
		for i in int(part.x):
			at += Vector2(sin(turned), -cos(turned))
			turned += part.y
			_lane.append(Vector3(at.x, 0.0, at.y))


## Drives the lane and says how: far from its middle on the average and at most, and how often the thumb moved.
func _drive(way: UiTouchWheel.Way, bend: float, speed: float) -> Dictionary:
	Settings.set_value(&"controls", &"drive_controls", int(way))
	await wait_physics(4)
	_lay_lane(bend)
	var wheel: UiTouchWheel = pad().get(&"_wheel")
	var seen: Array[float] = []
	var pull := 0
	var rests := 0
	var taps := 0
	var turned := 0.0
	var next := 0
	var worst := 0.0
	var sum := 0.0
	var frames := 0
	var gas := false
	if way == UiTouchWheel.Way.WHEEL:
		await touch(0, wheel.home + Vector2(0.0, -UiTouchWheel.RADIUS * 0.8))
	while next < _lane.size() - 1 and frames < 3000:
		await get_tree().physics_frame
		frames += 1
		rests += 1
		var here := Vector3(car.global_position.x, 0.0, car.global_position.z)
		var near := INF
		for i in range(maxi(next - 25, 0), mini(next + 6, _lane.size())):
			near = minf(near, here.distance_to(_lane[i]))
		sum += near * near
		worst = maxf(worst, near)
		while next < _lane.size() - 1 and here.distance_to(_lane[next]) < clampf(car.speed * 0.75, 5.0, 16.0):
			next += 1
		var to := car.global_transform.affine_inverse() * Vector3(_lane[next].x, car.global_position.y, _lane[next].z)
		seen.append(atan2(to.x, -to.z))
		# Late by a moment, but everybody who drives looks where it is going.
		var late := maxi(seen.size() - REACTS, 0)
		var off := seen[late] + (seen[late] - seen[maxi(late - 6, 0)]) * REACTS / 6.0
		if gas != (car.speed < speed):
			gas = not gas
			if gas:
				await touch(1, button(&"go").spot)
			else:
				await lift(1)
		match way:
			UiTouchWheel.Way.ARROWS:
				var wish := int(signf(off)) if absf(off) > 0.05 else 0
				if wish != pull and rests >= TAPS:
					rests = 0
					if pull != 0:
						await lift(0)
					if wish != 0:
						taps += 1
						await touch(0, wheel.home + Vector2(wish * (UiTouchWheel.RADIUS - UiTouchWheel.ARROW), 0.0))
					pull = wish
			UiTouchWheel.Way.WHEEL:
				var goal := clampf(off * 1.6, -1.0, 1.0) * deg_to_rad(UiTouchWheel.LOCK_TURN)
				turned = move_toward(turned, goal, 5.0 / 60.0)
				await slide(0, wheel.home + Vector2(sin(turned), -cos(turned)) * UiTouchWheel.RADIUS * 0.8, 1)
			UiTouchWheel.Way.TILT:
				turned = move_toward(turned, clampf(off * 80.0, -30.0, 30.0), 120.0 / 60.0)
				UiTouchWheel.pretend_tilt = turned
	if gas:
		await lift(1)
	if _down.has(0):
		await lift(0)
	return {"mean": sqrt(sum / maxi(frames, 1)), "worst": worst, "taps": taps, "frames": frames}


func test_a_thumb_follows_a_bend() -> void:
	for way: UiTouchWheel.Way in [UiTouchWheel.Way.ARROWS, UiTouchWheel.Way.WHEEL, UiTouchWheel.Way.TILT]:
		car.put(Transform3D(Basis(Vector3.UP, -PI * 0.5), _ground(80.0, 206.0)))
		await wait_physics(30)
		var how := await _drive(way, 30.0, 9.0)
		print_verbose("%s: %s" % [UiTouchWheel.Way.keys()[way], how])
		check(how["frames"] < 1500, "%s: it gets there" % UiTouchWheel.Way.keys()[way])
		check(how["mean"] < 0.7 and how["worst"] < LANE, "%s: stays in its lane (%.2f m, at most %.2f m beside the middle, %d taps)" % [
			UiTouchWheel.Way.keys()[way], how["mean"], how["worst"], how["taps"]])


## A held arrow never asks for more than the road can give, but close to standing it reaches the end.
func test_an_arrow_pulls_as_far_as_the_road_allows() -> void:
	var wheel: UiTouchWheel = pad().get(&"_wheel")
	await touch(0, wheel.home + Vector2(UiTouchWheel.RADIUS - UiTouchWheel.ARROW, 0.0))
	await seconds(0.12)
	check(wheel.value().x > 0.02 and wheel.value().x < 0.4, "a tap is a small correction (%.2f)" % wheel.value().x)
	await seconds(0.8)
	check(wheel.value().x > 0.98, "at rest the front wheels turn as far as they go (%.2f)" % wheel.value().x)
	car.put(Transform3D(Basis(Vector3.UP, -PI * 0.5), _ground(80.0, 206.0)))
	await touch(1, button(&"go").spot)
	for i in 900:
		await get_tree().physics_frame
		if car.speed > 9.0:
			break
	var asked := car.speed * car.speed * tan(absf(car.steering.asked)) / car.steering.wheelbase
	check(asked < CarSteering.SHARPEST, "at %d km/h it asks for %.1f m/s² to the side, tyres hold %.1f" % [int(car.speed * 3.6), asked, CarSteering.SHARPEST])
	await lift(1)
	await lift(0)
	await seconds(0.5)
	check(absf(wheel.value().x) < 0.01, "let go, it comes back to the middle")
