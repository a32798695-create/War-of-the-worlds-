class_name InteriorsCase
extends AtmosphereCase
## Walks into a house of the valley with the keys a player would use.

var house: InteriorHouse


## A running session in the real valley.
func start(chapter: StringName) -> void:
	Game.chapter = chapter
	Game.outcome = &""
	Game.stats = {}
	Settings.path = "user://test_settings.cfg"
	Game.on_test_ground = false
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	player = Game.player as PlayerBody
	await wait_physics(2)


## Puts the player in front of the front door of a house and waits until its rooms are there.
func visit(row: int, before := 4.0) -> bool:
	var object := Game.world.get_object(row)
	var at := object.place * Vector3(0.0, 0.0, -object.size.z * 0.5 - before)
	at.y = Game.world.get_height(at.x, at.z) + 0.05
	player.place(at, object.place.basis.get_euler().y + PI)
	for i in 900:
		await get_tree().physics_frame
		house = (Game.interiors as Interiors).house_of(row)
		if house and house.is_open():
			return true
	return false


func local() -> Vector3:
	return house.to_local(player.global_position)


## Walks to a place in the frame of the house, opening the doors in the way. False when stuck.
func walk(to: Vector3, patience := 12.0) -> bool:
	var still := 0.0
	var last := player.global_position
	hold(&"move_forward")
	while patience > 0.0:
		await get_tree().physics_frame
		patience -= 1.0 / 60.0
		var way := house.to_global(to) - player.global_position
		var flat := Vector2(way.x, way.z)
		if flat.length() < 0.18 and absf(way.y) < 0.6:
			hold(&"move_forward", false)
			return true
		player.view.set_heading(atan2(-way.x, -way.z))
		still = still + 1.0 / 60.0 if player.global_position.distance_to(last) < 0.004 else 0.0
		last = player.global_position
		if still > 0.25 and player.reach.prompt == "Open door":
			tap(&"interact")
			still = 0.0
	hold(&"move_forward", false)
	return false
