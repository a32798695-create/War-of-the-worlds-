extends AtmosphereCase
## The camera behind the person: in rooms, along walls, through doors, on stairs. It never sees
## through a wall, never sits in one, and never jumps about.

## Far above the valley, where nothing else is.
const AT := Vector3(60, 900, 92)


## Rooms that only say that they have a roof.
class Rooms:
	extends InteriorProvider
	var roofed := false

	func is_inside(_position: Vector3) -> bool:
		return roofed


var rooms: Rooms
var _house: Node3D
var _before: InteriorProvider


func before_each() -> void:
	rooms = Rooms.new()
	_house = Node3D.new()
	add_child(_house)
	_house.add_child(rooms)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint"]:
		Input.action_release(action)
	if _before:
		Game.interiors = _before
		_before = null
	_house.queue_free()
	await stop()
	for key: StringName in [&"human_view", &"human_distance", &"swing_behind"]:
		Settings.set_value(&"gameplay", key, Settings.DEFAULTS[&"gameplay"][key])


func _wall(middle: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = AT + middle
	_house.add_child(body)


## A floor and a room round the origin, with a door in the wall towards -Z.
func _room(wide: float, deep: float, door := 0.0) -> void:
	_wall(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	_wall(Vector3(0, 2.6, 0), Vector3(wide + 1.0, 0.2, deep + 1.0))
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(side * (wide * 0.5 + 0.1), 1.25, 0), Vector3(0.2, 2.5, deep + 0.4))
	_wall(Vector3(0, 1.25, deep * 0.5 + 0.1), Vector3(wide, 2.5, 0.2))
	var rest := (wide - door) * 0.5
	if door <= 0.0:
		_wall(Vector3(0, 1.25, -deep * 0.5 - 0.1), Vector3(wide, 2.5, 0.2))
		return
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(side * (door + rest) * 0.5, 1.25, -deep * 0.5 - 0.1), Vector3(rest, 2.5, 0.2))
	_wall(Vector3(0, 2.28, -deep * 0.5 - 0.1), Vector3(door, 0.44, 0.2))


func _enter(at: Vector3, yaw := 0.0) -> PlayerView:
	await start(&"free_roam")
	_before = Game.interiors
	Game.interiors = rooms
	player.place(AT + at + Vector3.UP * 0.05, yaw)
	await seconds(0.4)
	return player.view


## The first thing between the eyes and the lens, or an empty text.
func _between(view: PlayerView) -> String:
	var space := player.get_world_3d().direct_space_state
	var eye := view.global_position
	var lens := view.camera.global_position
	if eye.distance_to(lens) < 0.02:
		return ""
	var query := PhysicsRayQueryParameters3D.create(eye, lens, 1, [player.get_rid()])
	return "" if space.intersect_ray(query).is_empty() else "eye %s lens %s" % [eye - AT, lens - AT]


## The corners of what the lens cuts off in front of it lie on this side of every wall.
func _corner_through(view: PlayerView) -> String:
	var space := player.get_world_3d().direct_space_state
	var camera := view.camera
	var glass := camera.get_viewport().get_visible_rect().size
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
		var at := camera.project_position(corner * glass, camera.near + 0.001)
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, at, 1, [player.get_rid()])
		query.hit_from_inside = true
		if not space.intersect_ray(query).is_empty():
			return "corner %s of a lens at %s" % [corner, camera.global_position - AT]
	return ""


func test_no_wall_between_in_a_small_room() -> void:
	_room(3.4, 4.0, 0.9)
	rooms.roofed = true
	var view: PlayerView = await _enter(Vector3.ZERO)
	var seen := 0
	var through := PackedStringArray()
	var ways: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right"]
	for i in 480:
		if i % 60 == 0:
			for way in ways:
				Input.action_release(way)
			Input.action_press(ways[(i / 60) % 4])
		view.yaw = wrapf(view.yaw + sin(i * 0.021) * 0.06, -PI, PI)
		view.pitch = sin(i * 0.037) * 0.9
		await get_tree().process_frame
		var what := _between(view) + _corner_through(view)
		if not what.is_empty() and through.size() < 4:
			through.append("%d: %s" % [i, what])
		seen += int(view.shows_player())
	check(through.is_empty(), "nothing comes between the head and the camera %s" % "; ".join(through))
	check(seen > 60, "and the person is still seen from behind most of the time (%d of 480)" % seen)


## Under a roof and crouching it comes closer by itself; the player's own distance counts.
func test_it_comes_closer_by_itself() -> void:
	_wall(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	var view: PlayerView = await _enter(Vector3.ZERO)
	await seconds(1.0)
	var away := func() -> float: return view.camera.global_position.distance_to(view.global_position)
	var outside: float = away.call()
	check(outside > 2.4 and outside < 3.2, "a few steps behind in the open (%.2f)" % outside)
	rooms.roofed = true
	await seconds(2.0)
	var inside: float = away.call()
	check(inside < outside * 0.72, "closer under a roof (%.2f)" % inside)
	rooms.roofed = false
	Settings.set_value(&"gameplay", &"human_distance", 1.6)
	await seconds(2.0)
	check((away.call() as float) > outside * 1.4, "and as far as the player likes (%.2f)" % away.call())


## In a passage as wide as the shoulders the view goes into the eyes, and does not flicker.
func test_a_narrow_passage_is_seen_through_the_eyes() -> void:
	_room(0.9, 6.0)
	rooms.roofed = true
	var view: PlayerView = await _enter(Vector3.ZERO)
	check(view.shows_player(), "along the passage there is room behind")
	view.yaw = PI * 0.5
	var turns := 0
	var shown := view.shows_player()
	for i in 90:
		await get_tree().process_frame
		if view.shows_player() != shown:
			shown = not shown
			turns += 1
		check(_between(view).is_empty(), "no wall between")
	check(not view.shows_player(), "across it there is none")
	check(turns == 1, "it goes into the eyes once (%d changes)" % turns)
	check(view.camera.global_position.distance_to(view.global_position) < 0.05, "all the way")
	view.yaw = 0.0
	await seconds(1.6)
	check(view.shows_player(), "and comes out again when there is room")


## Out in the open the camera moves as evenly as the walk itself.
func test_it_follows_softly() -> void:
	_wall(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	var view: PlayerView = await _enter(Vector3(0, 0, 14))
	await seconds(1.0)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var last := view.camera.global_position
	var speed := Vector3.ZERO
	var worst := 0.0
	var delta := 1.0 / 60.0
	for i in 150:
		await get_tree().process_frame
		var now := view.camera.global_position
		var fast := (now - last) / delta
		if i > 1:
			worst = maxf(worst, (fast - speed).length())
		speed = fast
		last = now
	check(speed.length() > 3.0, "somebody runs (%.1f m/s)" % speed.length())
	check(worst < 1.2, "and the camera gains speed without a jolt (%.2f m/s from one picture to the next)" % worst)


## With one thumb: whoever walks to the side is soon looked at from behind.
func test_the_view_turns_after_who_walks_to_the_side() -> void:
	_wall(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	var view: PlayerView = await _enter(Vector3.ZERO)
	await seconds(1.0)
	var before := view.yaw
	Input.action_press(&"move_right")
	await seconds(2.5)
	check(angle_difference(before, view.yaw) < -0.3, "it turns to the right with him (%.2f)" % angle_difference(before, view.yaw))
	Settings.set_value(&"gameplay", &"swing_behind", false)
	before = view.yaw
	await seconds(1.0)
	check_near(view.yaw, before, 0.001, "unless the player does not want it")
