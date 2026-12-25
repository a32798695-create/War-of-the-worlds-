extends TestCase
## A day that was left at the wheel goes on at the wheel, and a car that was just parked stands there.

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


## Into the nearest car that offers itself. Its number, or -1.
func _get_in() -> int:
	var player := Game.player as PlayerBody
	for one in Game.world.find_objects([&"car"], player.global_position, 400.0):
		var at := one.place * Vector3(-one.size.x * 0.5 - 0.8, 0.0, 0.0)
		at.y = Game.world.get_floor_height(at.x, at.z) + 0.1
		player.place(at)
		await wait_physics(30)
		var offer := Game.vehicles.get_offer()
		if offer == null:
			continue
		Game.vehicles.toggle_ride()
		for n in 400:
			await get_tree().physics_frame
			if Game.vehicles.get_driven() != null:
				return offer.id
	return -1


## Where a car is, driven or parked.
func _place_of(id: int) -> Vector3:
	for car in Game.vehicles.get_vehicles():
		if int(car.get("id")) == id:
			return car.global_position
	var object := Game.world.get_object(id)
	return object.place.origin if object else Vector3.INF


func _go_on(state: Dictionary) -> void:
	await _leave()
	Game.resume_state = state
	await _begin()
	await wait_physics(40)


func test_a_day_goes_on_with_its_car() -> void:
	await _begin()
	var id := await _get_in()
	check(id >= 0, "somebody sits at the wheel of a car")
	if id < 0:
		return
	Input.action_press(&"drive_accelerate")
	await wait_physics(120)
	Input.action_release(&"drive_accelerate")
	Input.action_press(&"handbrake")
	await wait_physics(120)
	Input.action_release(&"handbrake")
	var stood := _place_of(id)
	await _go_on(bytes_to_var(var_to_bytes(session.save_state())))
	check(Game.vehicles.get_driven() != null, "one sits at the wheel again")
	check((Game.player as PlayerBody).seat != null, "in the seat")
	check(_place_of(id).distance_to(stood) < 1.0, "where the car was: %s, was %s" % [_place_of(id), stood])
	Game.vehicles.toggle_ride()
	for n in 400:
		await get_tree().physics_frame
		if Game.vehicles.get_driven() == null and (Game.player as PlayerBody).seat == null:
			break
	check(Game.vehicles.get_driven() == null, "one can get out")
	stood = _place_of(id)
	await _go_on(bytes_to_var(var_to_bytes(session.save_state())))
	check(_place_of(id).distance_to(stood) < 1.0, "the car stands where one left it: %s, was %s" % [_place_of(id), stood])
	check((Game.player as PlayerBody).seat == null, "and one stands beside it")
	# Far away it belongs to the world again, and stays there.
	var player := Game.player as PlayerBody
	player.place(stood + Vector3(60.0, 40.0, 0.0))
	await wait_physics(30)
	var object := Game.world.get_object(id)
	check(object != null and object.place.origin.distance_to(stood) < 1.0, "seen from afar it is a parked car of the valley")
	await _go_on(bytes_to_var(var_to_bytes(session.save_state())))
	check(_place_of(id).distance_to(stood) < 1.0, "and stays one on the next day: %s" % _place_of(id))
