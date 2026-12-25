extends InteriorsCase
## The houses of the valley and the people of the valley: whoever comes in finds somebody at home.


func test_somebody_is_at_home() -> void:
	await start(&"free_roam")
	var crowd := (Game.population as CrowdPopulation).crowd
	var met := 0
	var kinds: Array[StringName] = [&"cottage_a", &"terrace_b", &"villa_b"]
	for kind in kinds:
		var one: Array[StringName] = [kind]
		for object in Game.world.find_objects(one, Vector3(-150, 0, 420), 420.0):
			if CrowdRooms.wanted_in(object.id) == 0:
				continue
			check(await visit(object.id), "%s %d has rooms" % [kind, object.id])
			await seconds(0.3)
			var who := crowd.rooms.get_guests(object.id)
			check(who.size() > 0, "somebody is at home in %s %d" % [kind, object.id])
			for i in who:
				met += 1
				var at := crowd.where(i)
				check(Game.interiors.get_building_at(at + Vector3.UP) == object.id, "%d is in the house, at %s" % [i, object.place.affine_inverse() * at])
				var floor_height := Game.interiors.get_floor_height(at + Vector3.UP * 0.9)
				check(absf(at.y - floor_height) < 0.08, "%d has the floor under the feet (%.2f)" % [i, at.y - floor_height])
				var dim := crowd.record[i * CrowdState.REC + CrowdState.DIM]
				check(absf(dim - Game.interiors.get_dimness(at + Vector3.UP)) < 0.1, "%d stands in the light of the room (%.2f)" % [i, dim])
			if not who.is_empty():
				Game.weather.set_time_of_day(21.5)
				await seconds(14.0)
				var darker := crowd.record[who[0] * CrowdState.REC + CrowdState.DIM]
				check(absf(darker - Game.interiors.get_dimness(crowd.where(who[0]) + Vector3.UP)) < 0.12, "and by night in that of the night (%.2f)" % darker)
				Game.weather.set_time_of_day(15.0)
			break
	check(met >= 3, "%d people met in three houses" % met)
	await stop()
