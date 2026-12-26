extends InteriorsCase
## A real house on fire in the real valley, heard from its rooms and then from the street: one voice each time.

const COTTAGE := 6099


func before_each() -> void:
	await start(&"free_roam")


func after_each() -> void:
	await stop()


## Voices of fire near the house: x those that belong to its rooms, y those AudioHouse has given to its flames.
func _voices(place: Vector3) -> Vector2i:
	var own: AudioHouse = Sfx.director.house
	var count := Vector2i.ZERO
	for node: Node in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		var voice := node as AudioStreamPlayer3D
		if voice.get_meta(&"entry", null) != Sfx.get_entry(&"house_burning") or voice.is_queued_for_deletion():
			continue
		if Vector2(voice.global_position.x - place.x, voice.global_position.z - place.z).length() < AudioHouse.VOICED:
			count += Vector2i(0, 1) if voice.get_parent() == own else Vector2i(1, 0)
	return count


func test_a_burning_house_has_one_voice_inside_and_outside() -> void:
	check(await visit(COTTAGE), "open")
	player.place(house.to_global(Vector3(-2.6, 0.02, -1.0)), 0.0)
	await wait_physics(20)
	var place := Game.world.get_object(COTTAGE).place.origin
	Game.world.apply_impact(place + Vector3.UP * 3.0, 2.0, 1.0, &"strike")
	check(house.burns(), "the fire is in the rooms")
	await seconds(5.0)
	check(not Game.world.get_fires(place, 14.0).is_empty(), "and on the roof")
	check_eq(_voices(place), Vector2i(1, 0), "in the rooms one hears theirs, and it alone")
	var yard := place + Vector3(24.0, 0.0, 24.0)
	player.place(Vector3(yard.x, Game.world.get_height(yard.x, yard.z) + 0.05, yard.z), 0.0)
	await seconds(6.0)
	check_eq((Game.interiors as Interiors).house_of(COTTAGE), null, "the rooms are gone")
	check(not Game.world.get_fires(place, 14.0).is_empty(), "the roof still burns")
	check_eq(_voices(place), Vector2i(0, 1), "from the garden one hears the roof, once")
