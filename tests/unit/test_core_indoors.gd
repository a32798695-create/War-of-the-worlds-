extends TestCase
## A day that was left inside a house goes on inside that house.

var session: GameSession


func after_each() -> void:
	await _leave()
	Game.resume_state = {}
	Game.set_phase(Game.Phase.MENU)
	Game.chapter = &"prologue"


func _leave() -> void:
	if is_instance_valid(session):
		session.queue_free()
		await wait_physics(3)
	session = null
	Emergence.reset()


func _begin() -> void:
	Game.mode = Game.Mode.HUMAN
	Game.chapter = &"free_roam"
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	await wait_physics(5)


func _open(house: WorldObject) -> bool:
	var player := Game.player as PlayerBody
	var at := house.place * Vector3(0.0, 0.0, -house.size.z * 0.5 - 3.0)
	at.y = Game.world.get_floor_height(at.x, at.z) + 0.1
	player.place(at)
	for n in 900:
		if not Game.interiors.get_rooms(house.id).is_empty() and Game.interiors.is_inside(Game.interiors.get_rooms(house.id)[0]["place"] + GameSession.CHEST):
			return true
		await get_tree().physics_frame
	return false


func test_a_saved_day_goes_on_upstairs() -> void:
	await _begin()
	var player := Game.player as PlayerBody
	var house: WorldObject = null
	for one in Game.world.find_objects([&"cottage_a"], player.global_position, 400.0):
		if one.is_sound() and await _open(one):
			house = one
			break
	check(house != null, "a cottage one can enter")
	if house == null:
		return
	var room := Vector3.INF
	for one: Dictionary in Game.interiors.get_rooms(house.id):
		if one["kind"] == &"bedroom":
			room = one["place"]
	check(room != Vector3.INF and room.y > house.place.origin.y + 2.0, "with a bedroom upstairs")
	player.place(room + Vector3.UP * 0.05, 1.0)
	await wait_physics(30)
	var stood := player.global_position
	check(absf(stood.y - room.y) < 0.2, "somebody stands there: %.2f and %.2f" % [stood.y, room.y])
	check_eq(Game.interiors.get_building_at(stood + GameSession.CHEST), house.id, "in this house")
	Game.interiors.pass_door(stood)
	var state: Dictionary = bytes_to_var(var_to_bytes(session.save_state()))
	check_eq(int(state["indoors"]), house.id, "the day knows where")
	await _leave()
	Game.resume_state = state
	await _begin()
	await wait_physics(40)
	player = Game.player as PlayerBody
	check(player.global_position.distance_to(stood) < 0.1, "still at the same place: %s, was %s" % [player.global_position, stood])
	check_eq(Game.interiors.get_building_at(player.global_position + GameSession.CHEST), house.id, "in the same house")
	check(player.is_physics_processing(), "and free to go")


func test_a_house_that_is_gone_is_left_by_its_door() -> void:
	await _begin()
	var player := Game.player as PlayerBody
	var house: WorldObject = null
	for one in Game.world.find_objects([&"cottage_a"], player.global_position, 400.0):
		if one.is_sound() and await _open(one):
			house = one
			break
	check(house != null, "a cottage one can enter")
	if house == null:
		return
	var state: Dictionary = bytes_to_var(var_to_bytes(session.save_state()))
	# As if it were a house nobody can set up: a number that belongs to a car.
	var car := Game.world.find_objects([&"car"], player.global_position, 600.0)[0]
	state["indoors"] = car.id
	state["player_at"] = car.place.origin + Vector3.UP * 0.5
	await _leave()
	Game.resume_state = state
	await _begin()
	await wait_physics(20)
	player = Game.player as PlayerBody
	check(player.is_physics_processing(), "free to go")
	check(player.global_position.distance_to(car.place.origin) > 1.5, "beside it, not in it")
