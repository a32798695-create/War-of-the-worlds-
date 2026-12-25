extends InteriorsCase
## From the street to the bedroom and back, on foot.

const COTTAGE := 6099


func before_each() -> void:
	await start(&"free_roam")


func after_each() -> void:
	await stop()


func test_a_cottage_from_the_street_to_the_bedroom() -> void:
	check(await visit(COTTAGE), "the house opens for somebody at its door")
	check(not Game.interiors.is_inside(player.global_position), "still outside")
	check(await walk(Vector3(-0.6, 0.0, -4.0)), "up to the door")
	check(await walk(Vector3(-0.6, 0.0, -2.2)), "through the front door, at %s" % local())
	check(Game.interiors.is_inside(player.global_position), "inside")
	check_eq(Game.interiors.get_room(player.global_position), &"hall", "in the hall")
	check_eq(Game.interiors.get_building_at(player.global_position), COTTAGE, "of this house")
	check(await walk(Vector3(-0.65, 0.0, -0.3)) and await walk(Vector3(-1.9, 0.0, -0.3)), "into the living room, at %s" % local())
	check_eq(Game.interiors.get_room(player.global_position), &"living", "living room")
	check(await walk(Vector3(-0.65, 0.0, -0.3)), "back to the hall, at %s" % local())
	check(await walk(Vector3(-0.5, 0.0, -2.42)) and await walk(Vector3(1.7, 0.0, -2.42 + 0.35)), "into the kitchen, at %s" % local())
	check_eq(Game.interiors.get_room(player.global_position), &"kitchen", "kitchen")
	check(await walk(Vector3(0.45, 0.0, -2.42)) and await walk(Vector3(0.42, 0.2, -1.6)), "to the foot of the stairs, at %s" % local())
	check(await walk(Vector3(0.42, 2.75, 1.25)), "up the stairs, at %s" % local())
	check_near(local().y, 2.75, 0.1, "on the upper floor")
	check_near(Game.interiors.get_floor_height(player.global_position), house.to_global(Vector3(0, 2.75, 0)).y, 0.02, "whose height everybody can ask")
	check(await walk(Vector3(-0.6, 2.75, 1.2)) and await walk(Vector3(-0.62, 2.75, 0.05)) and await walk(Vector3(-2.0, 2.75, 0.05)), "into the bedroom, at %s" % local())
	check_eq(Game.interiors.get_room(player.global_position), &"bedroom", "bedroom")


func test_walls_hold() -> void:
	check(await visit(COTTAGE), "open")
	player.place(house.to_global(Vector3(-2.6, 0.02, -1.0)), 0.0)
	for turn in 8:
		player.place(house.to_global(Vector3(-2.6, 0.02, -1.0)), 0.0)
		player.view.set_heading(TAU * turn / 8.0)
		hold(&"sprint")
		hold(&"move_forward")
		await wait_physics(90)
		hold(&"move_forward", false)
		hold(&"sprint", false)
		check_eq(Game.interiors.get_room(player.global_position), &"living", "a wall in every direction (%d), at %s" % [turn, local()])
