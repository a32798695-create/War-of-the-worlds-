extends AtmosphereCase
## The player's body sits down on something that moves and gets up again, and the view goes
## behind it or into its eyes.

var _seat: Node3D


func before_each() -> void:
	await start(&"free_roam")
	_seat = Node3D.new()
	add_child(_seat)


func after_each() -> void:
	Settings.set_value(&"gameplay", &"human_view", 0)
	_seat.queue_free()
	await stop()


func test_a_seat_carries_the_body() -> void:
	var from := player.global_position
	var heard: Array[Node3D] = []
	player.seated.connect(func(on: Node3D) -> void: heard.append(on))
	_seat.global_position = from + Vector3(0, 0.7, 0)
	player.sit_down(_seat)
	hold(&"move_forward")
	await wait_physics(10)
	check(player.global_position.distance_to(from + Vector3.UP * (0.7 - PlayerBody.SEAT_HEIGHT)) < 0.01, "sits where the seat is, whatever the feet want")
	for i in 60:
		_seat.global_position += Vector3(0.2, 0, 0)
		await get_tree().physics_frame
	check_near(player.global_position.x, _seat.global_position.x, 0.25, "goes along with it")
	check_near(player.get_ground_speed(), 12.0, 1.5, "and everybody can ask how fast")
	check(player.get_detectability() > 0.8, "who drives is seen")
	check(player.shape.disabled, "nothing touches somebody who sits")
	check(player.reach.prompt.is_empty(), "nor is anything within reach")
	hold(&"move_forward", false)
	var out := _seat.global_position + Vector3(0, -0.6, 2.0)
	player.stand_up(out, 1.2)
	await wait_physics(3)
	check(player.seat == null and not player.shape.disabled, "on the own feet again")
	check(player.global_position.distance_to(out) < 0.5, "beside it")
	check_near(player.view.yaw, 1.2, 0.01, "looking where they were told to")
	check_eq(heard, [_seat, null] as Array[Node3D], "said both times")


func test_being_taken_ends_the_ride() -> void:
	player.sit_down(_seat)
	_seat.global_position = player.global_position + Vector3.UP
	await wait_physics(5)
	player.place(Vector3(5, Game.world.get_floor_height(5, 5) + 0.1, 5), 0.0)
	check(player.seat == null, "wherever the player is put, no car comes along")
	player.sit_down(_seat)
	_seat.queue_free()
	await wait_physics(5)
	check(player.seat == null, "nor does anybody sit on nothing")
	_seat = Node3D.new()
	add_child(_seat)


func test_the_camera_is_behind_or_in_the_eyes() -> void:
	var view := player.view
	check_eq(view.get_mode(), &"behind", "from outside at first")
	await wait_physics(60)
	var back := view.global_position.distance_to(view.camera.global_position)
	check(back > 1.0 and view.shows_player(), "a few steps back: %.2f" % back)
	check(view.global_position.distance_to(player.get_eye_position()) < 0.3, "the view itself stays at the eyes")
	tap(&"camera_mode")
	await wait_physics(60)
	check_eq(view.get_mode(), &"eyes", "one button changes it")
	check(view.camera.global_position.distance_to(view.global_position) < 0.001 and not view.shows_player(), "now in the eyes")
	tap(&"camera_mode")
	await wait_physics(60)
	check(view.camera.global_position.distance_to(view.global_position) > 1.0, "and back")
	hold(&"binoculars")
	await wait_physics(60)
	check(view.camera.global_position.distance_to(view.global_position) < 0.001, "through field glasses one sees with the eyes")
	hold(&"binoculars", false)
