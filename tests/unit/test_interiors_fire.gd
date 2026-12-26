extends InteriorsCase
## Houses on fire can be left but not entered, and doors that stay shut say why.

const COTTAGE := 6099

var _said: Array[String] = []


func before_each() -> void:
	_said.clear()
	Events.caption.connect(_hear)
	await start(&"free_roam")


func after_each() -> void:
	Events.caption.disconnect(_hear)
	await stop()


func _hear(text: String, _seconds: float) -> void:
	_said.append(text)


func _hit(times: int) -> void:
	var object := Game.world.get_object(COTTAGE)
	for i in times:
		Game.world.apply_impact(object.place.origin + Vector3.UP * 3.0, 2.0, 1.0, &"strike")


func test_out_of_a_burning_house() -> void:
	check(await visit(COTTAGE), "open")
	player.place(house.to_global(Vector3(-2.6, 0.02, -1.0)), 0.0)
	await wait_physics(20)
	_hit(1)
	check(house.burns(), "the fire is in the rooms")
	check(house.is_open(), "and the doors still open")
	await seconds(6.0)
	check(house._blaze.smoke.a > 0.02, "smoke under the ceiling: %.3f" % house._blaze.smoke.a)
	check(await walk(Vector3(-1.9, 0.0, -0.3)) and await walk(Vector3(-0.65, 0.0, -0.3)), "to the hall, at %s" % local())
	check(await walk(Vector3(-0.6, 0.0, -2.2)) and await walk(Vector3(-0.6, 0.0, -4.2)), "through the front door, at %s" % local())
	var out := house.to_global(Vector3(-0.6, 0.0, -5.4))
	check(await walk(Vector3(-0.6, 0.0, -5.4)), "into the garden")
	player.place(Vector3(out.x, Game.world.get_height(out.x, out.z) + 0.05, out.z) - house.global_basis.z * 2.0, 0.0)
	await seconds(1.0)
	check_eq((Game.interiors as Interiors).house_of(COTTAGE), null, "nobody is let in again")
	var object := Game.world.get_object(COTTAGE)
	var door := object.place * Vector3(-0.6, 0.0, -object.size.z * 0.5 - 0.7)
	player.place(Vector3(door.x, Game.world.get_height(door.x, door.z) + 0.05, door.z), object.place.basis.get_euler().y + PI)
	await seconds(1.0)
	check_eq(player.reach.prompt, "Too hot", "the handle")
	tap(&"interact")
	await wait_physics(3)
	check(_said.has("The handle is too hot to touch."), "is too hot to touch: %s" % [_said])


func test_who_stays_is_outside_before_the_roof_falls() -> void:
	check(await visit(COTTAGE), "open")
	player.place(house.to_global(Vector3(-2.6, 2.77, -1.0)), 0.0)
	await wait_physics(20)
	check(Game.interiors.is_inside(player.global_position), "upstairs")
	_hit(3)
	var object := Game.world.get_object(COTTAGE)
	for i in 60 * 30:
		await get_tree().physics_frame
		if Game.world.get_object(COTTAGE).wrecked:
			break
	await wait_physics(5)
	check(Game.world.get_object(COTTAGE).wrecked, "it has fallen")
	var at := object.place.affine_inverse() * player.global_position
	check(absf(at.x) > object.size.x * 0.5 or absf(at.z) > object.size.z * 0.5, "the player stands outside its walls: %s" % at)
	check_near(player.global_position.y, Game.world.get_height(player.global_position.x, player.global_position.z), 0.6, "on the ground")
	check(not Game.interiors.is_inside(player.global_position), "and the rooms are gone")


func test_doors_that_stay_shut_say_so() -> void:
	var shop := _nearest([&"shop_a", &"shop_b", &"shop_d"], func(_o: WorldObject) -> bool: return true)
	check(await _try_door(shop), "a door of the shop is in reach")
	check_eq(player.reach.prompt, "Closed", "a shop after hours")
	tap(&"interact")
	await wait_physics(3)
	check(_said.has("Closed. The door is locked."), "says so: %s" % [_said])


func test_a_house_in_the_slope_is_locked() -> void:
	var interiors := Game.interiors as Interiors
	var home := _nearest([&"terrace_a", &"terrace_b", &"cottage_a", &"cottage_b"], func(o: WorldObject) -> bool: return interiors.lift_of(o) > Interiors.HIGHEST_LIFT)
	check(home != null, "there is one")
	if home and await _try_door(home):
		check_eq(player.reach.prompt, "Locked", "its door")


func _nearest(kinds: Array[StringName], fits: Callable) -> WorldObject:
	var best: WorldObject = null
	var from := player.global_position
	for object in Game.world.find_objects(kinds, from, 1500.0):
		if object.is_sound() and fits.call(object) and (best == null or object.place.origin.distance_to(from) < best.place.origin.distance_to(from)):
			best = object
	return best


## Stands in front of the doors of a building, one after the other, until one of them answers.
func _try_door(object: WorldObject) -> bool:
	var table := (load(InteriorDoorsteps.TABLE) as WorldTables).data
	var span: Array = table["models"][String(object.kind)]
	var doors := InteriorStore.floats(table, "doors")
	for i in range(int(span[0]), int(span[0]) + int(span[1])):
		var foot := Vector3(doors[i * 7], doors[i * 7 + 1], doors[i * 7 + 2])
		var out := Vector3(doors[i * 7 + 3], 0.0, doors[i * 7 + 4])
		var at := object.place * (foot + out * 1.1)
		var ahead := object.place.basis * -out
		player.place(Vector3(at.x, Game.world.get_height(at.x, at.z) + 0.1, at.z), atan2(-ahead.x, -ahead.z))
		await seconds(1.0)
		if player.reach.prompt != "":
			return true
	return false
