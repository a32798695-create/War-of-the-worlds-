extends WorldCase
## Whatever can stand somewhere else than the tables have it is drawn from afar as well.


## The poles are drawn together with their wires (WorldSpans), however far they are.
func test_every_model_has_a_plain_one() -> void:
	var bare: Array[String] = []
	for kind in world.kit.names.size():
		for model: String in world.kit.variants[kind]:
			if not world.kit.part(model).has("mid") and not world.kit.resident[kind] and world.kit.names[kind] != WorldSpans.POLE:
				bare.append(model)
	check(bare.is_empty(), "models that vanish at a distance: %s" % [bare])


func test_cars_put_down_are_drawn_near_and_far() -> void:
	await go(0.0, 600.0)
	var seen: Dictionary[StringName, bool] = {}
	for car in world.find_objects([&"car", &"pickup", &"van", &"utility"], Vector3(0, 0, 600), 900.0):
		if seen.has(car.model):
			continue
		seen[car.model] = true
		for far: float in [12.0, 90.0, 190.0]:
			var at := car.place
			at.origin = walker.global_position + Vector3(far, 0.0, 0.0)
			check(world.place_object(car.id, at), "%s stands %d m away" % [car.model, far])
			await wait_physics(3)
			var put := world.objects._placed[car.id]
			check(put.show != WorldObjects.Show.NOTHING and put.rid.is_valid(), "and is drawn there")
	check(seen.size() >= 6, "all kinds of cars: %s" % [seen.keys()])
