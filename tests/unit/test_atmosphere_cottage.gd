extends InteriorsCase
## The camera behind the person on a way through a real house: hall, living room, stairs, bedroom.

const COTTAGE := 6099

var _watch: CameraWatch


func before_each() -> void:
	await start(&"free_roam")


func after_each() -> void:
	if _watch:
		_watch.stop()
		_watch = null
	await stop()


func test_the_camera_finds_its_way_through_a_cottage() -> void:
	check(await visit(COTTAGE), "the house opens")
	_watch = CameraWatch.new(player)
	for to: Vector3 in [Vector3(-0.6, 0.0, -4.0), Vector3(-0.6, 0.0, -2.2), Vector3(-0.65, 0.0, -0.3), Vector3(-1.9, 0.0, -0.3)]:
		check(await walk(to), "on the way to %s, at %s" % [to, local()])
	# Look round in the living room, not far from its wall.
	for i in 420:
		player.view.yaw = wrapf(player.view.yaw + 0.022, -PI, PI)
		player.view.pitch = sin(i * 0.03) * 0.6
		await get_tree().process_frame
	player.view.pitch = 0.0
	var follow: PlayerFollow = player.view.get(&"_follow")
	var began := Time.get_ticks_usec()
	for i in 200:
		follow.place(player.view.global_transform, Vector3.ZERO, true, 0.0001)
	print("        %.3f ms for one place of the camera" % ((Time.get_ticks_usec() - began) / 200000.0))
	for to: Vector3 in [Vector3(-0.65, 0.0, -0.3), Vector3(-0.5, 0.0, -2.42), Vector3(0.45, 0.0, -2.42), Vector3(0.42, 0.2, -1.6), Vector3(0.42, 2.75, 1.25), Vector3(-0.6, 2.75, 1.2), Vector3(-0.62, 2.75, 0.05), Vector3(-2.0, 2.75, 0.05)]:
		check(await walk(to), "on the way to %s, at %s" % [to, local()])
	for i in 300:
		player.view.yaw = wrapf(player.view.yaw + 0.022, -PI, PI)
		await get_tree().process_frame
	check(_watch.found.is_empty(), "it never looks through a wall: %s" % "; ".join(_watch.found))
	for room: StringName in _watch.rooms:
		var line := _watch.sum(room)
		print("        %s: %d pictures, %.0f %% from behind, %.2f m away" % ["outside" if room.is_empty() else String(room), line[0], line[1] * 100.0, line[2]])
	print("        %d changes between behind and eyes" % _watch.changes)
	check(_watch.sum(&"living")[1] > 0.45, "one sees oneself in the living room")
	check(_watch.changes < 20, "without flickering")
