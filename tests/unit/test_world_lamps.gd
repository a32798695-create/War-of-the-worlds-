extends WorldCase
## Light under the lamps: in the streets and at the fair.


class Night:
	extends WeatherProvider
	var power := 1.0

	func get_darkness() -> float:
		return 1.0

	func get_power() -> float:
		return power


var _night: Night
var _day: WeatherProvider


func before_each() -> void:
	await super()
	_day = Game.weather
	_night = Night.new()
	add_child(_night)
	Game.weather = _night


func after_each() -> void:
	Game.weather = _day


func burning() -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	for light: OmniLight3D in world.lamps.find_children("*", "OmniLight3D", false, false):
		if light.visible and light.light_energy > 0.5:
			out.append(light)
	return out


## Lets the lamps come on, go out or move on around the focus.
func settle(seconds := 6.0) -> void:
	for i in int(seconds * 10.0):
		world.lamps.follow(walker.global_position, 0.1)


func test_every_kind_of_lamp_is_there() -> void:
	var t := world.data.tables
	var heads := WorldLamps.heads(world.kit.names, t["object_kind"], t["object_xform"])
	var count: Dictionary[int, int] = {}
	for head in heads:
		count[int(head.w)] = int(count.get(int(head.w), 0)) + 1
		var above := head.y - world.get_height(head.x, head.z)
		check(above > 2.6 and above < 8.0, "a lamp hangs %.1f m above the ground at (%.0f, %.0f)" % [above, head.x, head.z])
	for i in WorldLamps.KINDS.size():
		check(count.get(i, 0) > 0, "%s: %d" % [WorldLamps.KINDS.keys()[i], count.get(i, 0)])


func test_the_fair_is_lit_at_night() -> void:
	walker.global_position = Vector3(4.0, world.get_height(4.0, 1318.0) + 1.7, 1318.0)
	settle()
	var lights := burning()
	check(lights.size() >= 8, "%d lamps burn at the fair" % lights.size())
	for light in lights:
		check(light.position.distance_to(walker.global_position) < world.lamps.reach + 5.0, "lamps burn where the player is")
	# The mains fail: everything goes dark, and comes back with the current.
	_night.power = 0.0
	settle()
	check_eq(burning().size(), 0, "no light without current")
	_night.power = 1.0
	settle()
	check_eq(burning().size(), lights.size(), "the light is back")


func test_a_broken_lamp_stays_dark() -> void:
	var row := (world.data.tables["object_kind"] as PackedInt32Array).find(world.kit.names.find("light_string"))
	var place := WorldImpacts.transform_at(world.data.tables["object_xform"], row * 12)
	walker.global_position = place.origin + Vector3.UP * 1.7
	settle()
	var near := func() -> int:
		return burning().filter(func(light: OmniLight3D) -> bool: return Vector2(light.position.x - place.origin.x, light.position.z - place.origin.z).length() < 1.0).size()
	check_eq(near.call(), 1, "the string of lamps gives light")
	world.lamps.knock_out(place.origin)
	settle()
	check_eq(near.call(), 0, "torn down it gives none")


## Lamps do not jump from one post to the next: where the light goes it fades first.
func test_light_does_not_jump() -> void:
	walker.global_position = Vector3(4.0, world.get_height(4.0, 1318.0) + 1.7, 1318.0)
	settle()
	var before: Dictionary[OmniLight3D, Vector3] = {}
	for light in burning():
		before[light] = light.position
	walker.global_position = Vector3(20.0, world.get_height(20.0, 940.0) + 1.7, 940.0)
	for i in 80:
		world.lamps.follow(walker.global_position, 0.05)
		for light: OmniLight3D in before:
			if light.position != before[light]:
				check(light.light_energy < 0.6, "a light that burns with %.1f has jumped" % light.light_energy)
				before[light] = light.position
	check(burning().size() > 0, "the street has light")

