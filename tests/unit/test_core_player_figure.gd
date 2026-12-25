extends AtmosphereCase
## The player as the camera behind sees them: the figure goes where the body goes and does what the body does.

var _node: PlayerFigure
var _figure: CivFigure


func before_each() -> void:
	await start(&"free_roam")
	_node = player.figure
	_figure = _node.get_figure() as CivFigure
	_see(true)


func after_each() -> void:
	Settings.set_value(&"gameplay", &"human_view", 0)
	await stop()


func _see(behind: bool) -> void:
	Game.view.set_mode(&"behind" if behind else &"eyes")


func _head() -> float:
	return _figure.get_eyes().y - _figure.global_position.y


func test_the_figure_goes_with_the_body() -> void:
	check(_figure != null, "there is somebody to look at")
	await seconds(1.0)
	check(_figure._body.visible, "seen from behind")
	check_eq(_figure.movement, &"stand", "nobody walks on the spot")
	check_near(_head(), 1.62, 0.09, "stands upright")
	hold(&"move_forward")
	await seconds(1.2)
	check(_figure.movement in CivFigure.GAITS, "walks (%s)" % _figure.movement)
	check(_figure.global_position.distance_to(player.global_position) < 0.35, "where the body is")
	check(absf(angle_difference(_figure.global_rotation.y, player.view.yaw)) < 0.12, "looking ahead")
	hold(&"move_forward", false)
	hold(&"move_right")
	await seconds(0.8)
	check(absf(angle_difference(_figure.global_rotation.y, player.view.yaw - PI / 2.0)) < 0.2, "turns to where it goes")
	hold(&"move_right", false)
	_see(false)
	await seconds(0.5)
	check(not _figure._body.visible, "nobody looks at their own back")
	check(_figure._shades[0].visible, "but a shadow stays")


func test_crouching_and_jumping() -> void:
	Settings.set_value(&"controls", &"toggle_crouch", false)
	hold(&"move_forward")
	hold(&"sprint")
	await seconds(0.7)
	# Hurried changes one after the other leave nothing behind.
	hold(&"move_forward", false)
	hold(&"sprint", false)
	await seconds(0.12)
	hold(&"crouch")
	await seconds(1.4)
	check_eq(_figure.movement, &"crouch", "ducks")
	check(_head() < 1.2, "and is low then (%.2f m)" % _head())
	hold(&"move_forward")
	await seconds(0.8)
	check_eq(_figure.movement, &"crouch_walk", "goes on like that")
	hold(&"move_forward", false)
	hold(&"crouch", false)
	await seconds(1.0)
	check(_head() > 1.5, "gets up (%.2f m)" % _head())
	hold(&"jump")
	await wait_physics(3)
	hold(&"jump", false)
	await seconds(0.2)
	check_eq(_figure.movement, &"jump", "off the ground")
	await seconds(1.4)
	check_eq(_figure.movement, &"stand", "and back on it")


func test_swimming() -> void:
	var pond := Vector3(-230, 0, 190)
	var deepest := 0.0
	for x in range(-250, -210, 4):
		for z in range(170, 210, 4):
			if Game.world.get_water_depth(x, z) > deepest:
				deepest = Game.world.get_water_depth(x, z)
				pond = Vector3(x, 0, z)
	player.place(Vector3(pond.x, Game.world.get_water_height(pond.x, pond.z), pond.z), 0.0)
	await seconds(1.5)
	check(player.swimming, "in the pond")
	check_eq(_figure.movement, &"swim_idle", "treads water")
	hold(&"move_forward")
	await seconds(0.8)
	check_eq(_figure.movement, &"swim", "swims")
	check(_figure.get_eyes().y > Game.world.get_water_height(player.global_position.x, player.global_position.z) + 0.02, "with the eyes above the water")


## The light comes out of the hand, and the hand is where the lamp looks from.
func test_the_lamp_is_in_the_hand() -> void:
	await seconds(0.5)
	player.tools.set_lamp(true)
	await seconds(1.0)
	var palm := _figure.get_hand(1).origin
	var lamp := player.tools.lamp
	check(lamp.global_position.distance_to(palm) < 0.25, "the light is at the hand (%.2f m)" % lamp.global_position.distance_to(palm))
	check(player.hands.lamp_grip.visible, "and there is a lamp to see")
	check(player.hands.lamp_grip.global_position.distance_to(palm) < 0.12, "in the palm (%.2f m)" % player.hands.lamp_grip.global_position.distance_to(palm))
	check((-lamp.global_basis.z).dot(-player.tools.global_basis.z) > 0.99, "it shines where one looks")
	hold(&"move_back")
	await seconds(0.8)
	check(absf(angle_difference(_figure.global_rotation.y, player.view.yaw)) < 0.3, "nobody turns their back to the light")
	check_eq(_figure.movement, &"step_back", "but walks backwards")
	hold(&"move_back", false)
	player.tools.set_lamp(false)
	hold(&"move_back")
	await seconds(1.0)
	check(absf(angle_difference(_figure.global_rotation.y, player.view.yaw)) > 2.6, "without a lamp they turn round")


func test_in_and_out_of_a_seat() -> void:
	var seat := DriverSeat.new()
	add_child(seat)
	seat.global_position = player.global_position + Vector3(0.95, 0.62, 0.0)
	player.sit_down(seat)
	await seconds(0.2)
	check_eq(_figure.movement, &"get_in", "climbs in")
	check(_figure.get_eyes().distance_to(seat.global_transform * Vector3(-0.95, 1.0, 0.0)) < 0.45, "from beside it")
	await seconds(1.6)
	check_eq(_figure.movement, &"drive", "takes the wheel")
	check(_figure.get_eyes().distance_to(seat.global_transform * DriverSeat.EYES) < 0.12, "and sits where the seat is (%.2f m)" % _figure.get_eyes().distance_to(seat.global_transform * DriverSeat.EYES))
	for i in 40:
		seat.global_position += Vector3(0.1, 0.0, 0.0)
		await get_tree().physics_frame
	check(_figure.global_position.distance_to(seat.global_position) < 0.8, "goes with the seat")
	seat.steer = 1.0
	await seconds(0.4)
	var right := _figure.get_hand(1).origin.y
	seat.steer = -1.0
	await seconds(0.4)
	check(_figure.get_hand(1).origin.y > right + 0.08, "the hands turn the wheel")
	_see(false)
	await seconds(0.4)
	check(_figure._body.visible and not _figure._head.visible, "the driver sees their arms, but not their face")
	_see(true)
	player.stand_up(seat.get_beside(), 0.0)
	await seconds(0.3)
	check_eq(_figure.movement, &"get_out", "climbs out")
	await seconds(1.4)
	check_eq(_figure.movement, &"stand", "and stands there")
	check(_figure.global_position.distance_to(player.global_position) < 0.1, "with the body")
	# A seat that is gone, and a place far away.
	player.sit_down(seat)
	await seconds(0.3)
	player.place(player.global_position + Vector3(30, 1, 0), 0.0)
	await seconds(0.1)
	check(_figure.global_position.distance_to(player.global_position) < 1.0, "whoever is put somewhere else is there at once")
	player.sit_down(seat)
	await seconds(0.3)
	seat.queue_free()
	await seconds(0.4)
	check(player.seat == null and _figure.movement != &"get_in", "nobody hangs on to a seat that is gone")


func test_what_the_arms_do() -> void:
	await seconds(0.4)
	var still := _figure.get_hand(1).origin
	player.tools.flares = 2
	player.tools.throw_flare()
	var far := 0.0
	for i in 40:
		await get_tree().physics_frame
		far = maxf(far, _figure.get_hand(1).origin.distance_to(still))
	check(far > 0.5, "an arm throws the flare (%.2f m)" % far)


func test_whom_the_light_takes() -> void:
	await seconds(0.3)
	for i in 600:
		player.exposure.expose(0.2, _node)
		await get_tree().physics_frame
		if player.exposure.is_taken:
			break
	check(player.exposure.is_taken, "the beam has reached them")
	await seconds(0.6)
	check(not _figure._body.visible, "nobody stands there any more")
	player.exposure.recover()
	await seconds(0.3)
	check(_figure._body.visible, "until they come round")
	check(_figure.global_position.distance_to(player.global_position) < 0.3, "where they are now")
