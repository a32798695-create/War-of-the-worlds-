extends WorldCase
## Single things of the world: cars that are taken and put down, houses that are opened,
## fences and posts a car runs into, and the roads it drives on.

const STREET := Vector3(2300, 0, 2360)
const CARS: Array[StringName] = [&"car", &"van", &"pickup"]
const HOMES: Array[StringName] = [&"terrace_a", &"terrace_b", &"semi_a", &"cottage_a", &"cottage_b", &"bungalow_a"]
const POSTS := BodyLayer.LAYER_POSTS


func _inside(point: Vector3) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = point
	query.collision_mask = 1
	return not world.get_world_3d().direct_space_state.intersect_point(query, 1).is_empty()


func _nearest(kinds: Array[StringName], at: Vector3, radius := 160.0) -> WorldObject:
	for it in world.find_objects(kinds, at, radius):
		if it.is_sound() and not it.moved:
			return it
	return null


func test_things_are_found_by_kind_and_distance() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var cars := world.find_objects(CARS, STREET, 150.0)
	check(cars.size() > 5, "a street with cars: %d" % cars.size())
	var last := 0.0
	for car in cars:
		var far := Vector2(car.place.origin.x - STREET.x, car.place.origin.z - STREET.z).length()
		check(far <= 150.0 and far >= last - 0.001, "nearest first, none beyond the circle")
		last = far
		check(CARS.has(car.kind) and car.is_sound() and car.size.x > 1.5 and car.size.z > 3.5, "%s has a size: %s" % [car.kind, car.size])
		check(world.get_object(car.id).place == car.place, "the same thing under its number")
	check(world.find_objects([], STREET, 40.0).size() >= world.find_objects(CARS, STREET, 40.0).size(), "no kind asks for all")
	check(world.get_object(-1) == null and world.get_object(1 << 20) == null, "nobody has such a number")


func test_a_car_is_taken_and_put_down_somewhere_else() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var car := _nearest(CARS, STREET)
	var middle := car.place.origin + Vector3.UP * 0.7
	check(_inside(middle), "a parked car is solid")
	check(world.take_object(car.id), "taken")
	await wait_physics(2)
	check(not _inside(middle), "nothing is left to run into")
	check(world.get_object(car.id) == null, "it stands nowhere")
	check(not world.find_objects(CARS, STREET, 150.0).any(func(it: WorldObject) -> bool: return it.id == car.id), "nobody finds it")
	check(not world.take_object(car.id), "and nobody takes it twice")
	var blockers := world.get_blockers(car.place.origin, 1.0)
	for o in range(0, blockers.size(), 6):
		check(Vector2(blockers[o] - car.place.origin.x, blockers[o + 1] - car.place.origin.z).length() > 0.1 or blockers[o + 5] < middle.y, "it is in nobody's way")
	var to := Transform3D(Basis(Vector3.UP, 0.7), Vector3(0, world.get_height(0, 600), 600))
	check(await go(0, 600), "the green is there")
	check(world.place_object(car.id, to), "put down on the green")
	await wait_physics(2)
	var there := world.get_object(car.id)
	check(there != null and there.moved and there.place == to and there.kind == car.kind and there.look == car.look, "the same car stands there")
	check(_inside(to.origin + Vector3.UP * 0.7), "and is solid there")
	check(world.find_objects([car.kind], to.origin, 5.0).any(func(it: WorldObject) -> bool: return it.id == car.id), "and is found there")
	var side := to.basis.x * 4.0
	check(not world.has_line_of_sight(to.origin + side + Vector3.UP * 0.6, to.origin - side + Vector3.UP * 0.6), "it hides what is behind it")
	check(world.has_line_of_sight(to.origin + side + Vector3.UP * 4.0, to.origin - side + Vector3.UP * 4.0), "but not what is above it")
	check(not CrowdFear.is_free(to.origin) if Game.world == world else true, "people walk round it")
	world.take_object(car.id)
	await wait_physics(2)
	check(not _inside(to.origin + Vector3.UP * 0.7), "taken up again")
	check(world.has_line_of_sight(to.origin + side + Vector3.UP * 0.6, to.origin - side + Vector3.UP * 0.6), "one sees through again")


func test_houses_and_strange_numbers_cannot_be_taken() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var home := _nearest(HOMES, STREET)
	check(not world.take_object(home.id) and not world.place_object(home.id, home.place), "a house stays where it is")
	check(not world.take_object(-5) and not world.place_object(1 << 20, Transform3D.IDENTITY), "nor what does not exist")
	check(not world.open_building(_nearest(CARS, STREET).id, BoxMesh.new()), "and a car is not opened like a house")


func test_a_machine_crushes_and_burns_what_was_put_down() -> void:
	check(await go(0, 600), "the green is there")
	var hurt: Array[Array] = []
	var note := func(id: int, burnt: float, wrecked: bool) -> void: hurt.append([id, burnt, wrecked])
	Events.object_hurt.connect(note)
	var cars := world.find_objects(CARS, STREET, 400.0).filter(func(it: WorldObject) -> bool: return it.is_sound() and not it.moved)
	var first: WorldObject = cars[0]
	var second: WorldObject = cars[1]
	for pair: Array in [[first, Vector3(-20, 0, 590)], [second, Vector3(20, 0, 610)]]:
		var at: Vector3 = pair[1]
		at.y = world.get_height(at.x, at.z)
		check(world.place_object((pair[0] as WorldObject).id, Transform3D(Basis.IDENTITY, at)), "put down")
	world.apply_impact(world.get_object(first.id).place.origin, 2.4, 1.0, &"foot")
	var flat := world.get_object(first.id)
	check(flat.wrecked and not flat.is_sound() and flat.place.basis.get_scale().y < 0.6, "stepped on, it is flat")
	check(hurt.any(func(e: Array) -> bool: return e[0] == first.id and e[2]), "and everybody hears of it")
	world.apply_impact(world.get_object(second.id).place.origin, 1.5, 1.0, &"beam")
	check_near(world.get_object(second.id).burnt, 1.0, 0.01, "the other one burns")
	check(hurt.any(func(e: Array) -> bool: return e[0] == second.id and e[1] > 0.9), "and that is heard of too")
	Events.object_hurt.disconnect(note)
	world.take_object(first.id)
	world.take_object(second.id)


## A car that somebody has taken out of the world is not there to be hit; whoever has it hears of the blow
## first and puts it back, and then the blow finds it.
func test_a_blow_is_announced_before_it_lands() -> void:
	check(await go(STREET.x, STREET.z), "the street is ready")
	var car: WorldObject = world.find_objects(CARS, STREET, 400.0).filter(func(it: WorldObject) -> bool: return it.is_sound() and not it.moved)[0]
	var place := car.place
	check(world.take_object(car.id), "somebody has it")
	var heard: Array[StringName] = []
	var give_back := func(at: Vector3, radius: float, kind: StringName) -> void:
		heard.append(kind)
		check(radius > 0.0 and at.distance_to(place.origin) < 3.0, "told where")
		if heard.size() == 1:
			world.place_object(car.id, place)
	Events.blow_coming.connect(give_back)
	world.apply_impact(place.origin, 2.2, 1.0, &"foot")
	Events.blow_coming.disconnect(give_back)
	check_eq(heard, [&"foot"] as Array[StringName], "announced once")
	check(world.get_object(car.id).wrecked, "and the car that was put back is flat")


func test_a_house_is_opened_and_closed() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var home := _nearest(HOMES, STREET, 80.0)
	check(home != null, "there is a house")
	var middle := home.place.origin + Vector3.UP * 1.2
	check(_inside(middle), "a closed house is solid")
	check(not world.is_sheltered(middle), "and nobody is in it")
	var across := home.place.basis.x.normalized() * (home.size.x * 0.5 + 6.0)
	var shell := world.kit.mesh_for((world.data.tables["object_kind"] as PackedInt32Array)[home.id], home.look[4])
	check(world.open_building(home.id, shell), "opened")
	check(world.open_building(home.id, shell), "twice does no harm")
	await wait_physics(2)
	check(not _inside(middle), "one walks in")
	check(world.is_sheltered(middle), "and is under a roof")
	check(not world.is_sheltered(middle + across * 1.5), "but not beside it")
	check(not world.has_line_of_sight(middle - across, middle + across), "it still hides what is behind it")
	# Far away and back again: the cell is dropped and built anew, the house still stands open.
	check(await go(0, 600), "away")
	check(await go(STREET.x, STREET.z), "and back")
	check(not _inside(middle), "still open")
	world.close_building(home.id)
	await wait_physics(2)
	check(_inside(middle) and not world.is_sheltered(middle), "closed again")
	world.close_building(home.id)


func test_a_burning_house_is_not_opened_and_a_falling_one_closes() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var homes := world.find_objects(HOMES, STREET, 150.0).filter(func(it: WorldObject) -> bool: return it.is_sound())
	var home: WorldObject = homes[homes.size() - 1]
	var shell := world.kit.mesh_for((world.data.tables["object_kind"] as PackedInt32Array)[home.id], home.look[4])
	check(world.open_building(home.id, shell), "opened while it is whole")
	var ended: Array[bool] = []
	var note := func(id: int, _burnt: float, wrecked: bool) -> void:
		if id == home.id:
			ended.append(wrecked)
	Events.object_hurt.connect(note)
	for i in 6:
		world.apply_impact(home.place.origin + Vector3.UP * 2.0, 2.0, 1.0, &"beam")
	check(world.get_object(home.id).burnt >= 1.0 and ended.has(false), "it burns, and whoever is inside hears of it")
	world.impacts.bring_down(home.id)
	check(ended.has(true), "and of its end")
	check(world.objects.opened_in(StructureBuilder.cell_of(home.place.origin.x, home.place.origin.z)).is_empty(), "it no longer stands open")
	check(not world.open_building(home.id, shell), "nobody enters a ruin")
	Events.object_hurt.disconnect(note)


func test_only_a_heavy_foot_treads_down_a_house() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var homes := world.find_objects(HOMES, STREET, 150.0).filter(func(it: WorldObject) -> bool: return it.is_sound())
	var home: WorldObject = homes[homes.size() / 2]
	var fell: Array[float] = []
	var note := func(_place: Transform3D, _size: Vector3, burnt: float) -> void: fell.append(burnt)
	Events.building_fell.connect(note)
	world.apply_impact(home.place.origin, 4.2, 1.0, &"foot")
	check(world.get_object(home.id).is_sound() and fell.is_empty(), "machines of their own accord step round it")
	check(world.can_be_trodden(home.place.origin), "but it would give way")
	check(not world.can_be_trodden(home.place.origin + home.place.basis.x * (home.size.x * 0.5 + 1.5)), "the garden is not the house")
	world.apply_impact(home.place.origin, 4.2, 2.0, &"foot")
	check(world.get_object(home.id).wrecked, "the player's need not")
	check(not world.can_be_trodden(home.place.origin), "a ruin cannot fall again")
	check_eq(fell, [0.0] as Array[float], "and it falls without having burnt")
	Events.building_fell.disconnect(note)
	await wait_physics(2)
	check(felt(home.place.origin.x, home.place.origin.z) < home.place.origin.y + 3.2, "one can climb the heap")


func test_a_car_breaks_light_things_only() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var bin := _nearest([&"bin_wheeled", &"litter_bin"], STREET)
	var query := PhysicsRayQueryParameters3D.create(bin.place.origin + Vector3.UP * 3.0, bin.place.origin + Vector3.UP * 0.2, POSTS)
	var space := world.get_world_3d().direct_space_state
	check(not space.intersect_ray(query).is_empty(), "a bin is something one runs into")
	world.apply_impact(bin.place.origin, 0.4, 0.5, &"bump")
	await wait_physics(2)
	check(world.get_object(bin.id).wrecked and space.intersect_ray(query).is_empty(), "a car knocks it over")
	var lamp := _nearest([&"lamp_street", &"lamp_old"], STREET)
	world.apply_impact(lamp.place.origin, 0.4, 0.2, &"bump")
	check(not world.get_object(lamp.id).wrecked, "a slow car does not fell a lamp post")
	world.apply_impact(lamp.place.origin, 0.4, 1.0, &"bump")
	check(world.get_object(lamp.id).wrecked, "a fast one does")
	var car := _nearest(CARS, STREET)
	var home := _nearest(HOMES, STREET)
	world.apply_impact(car.place.origin, 2.0, 1.0, &"bump")
	world.apply_impact(home.place.origin, 2.0, 1.0, &"bump")
	check(world.get_object(car.id).is_sound() and world.get_object(home.id).is_sound(), "cars and houses stop it")


func test_soft_fences_give_way_at_once() -> void:
	var rows: PackedFloat32Array = world.data.tables["run_data"]
	var soft := world.kit.run_names.find("panel")
	var hard := world.kit.run_names.find("wall_brick")
	for case: Array in [[soft, true], [hard, false]]:
		var o := 0
		while int(rows[o]) != case[0]:
			o += 5
		var length := world.run_length(case[0]) * rows[o + 4]
		var at := Vector3(rows[o + 1] + cos(rows[o + 3]) * length * 0.5, 0, rows[o + 2] - sin(rows[o + 3]) * length * 0.5)
		at.y = world.get_height(at.x, at.z)
		check(await go(at.x + 4.0, at.z + 4.0), "the fence is there")
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.UP * 0.3, BodyLayer.LAYER_PROPS)
		var space := world.get_world_3d().direct_space_state
		check(not space.intersect_ray(ray).is_empty(), "it stands")
		world.apply_impact(at, 0.3, 0.9, &"bump")
		await wait_physics(1)
		check(space.intersect_ray(ray).is_empty() == case[1], "%s: a car goes through: %s" % [world.kit.run_names[case[0]], case[1]])


func test_what_has_been_moved_is_kept() -> void:
	check(await go(STREET.x, STREET.z), "the street is there")
	var cars := world.find_objects(CARS, STREET, 300.0).filter(func(it: WorldObject) -> bool: return it.is_sound() and not it.moved)
	var parked: WorldObject = cars[0]
	var lost: WorldObject = cars[1]
	var wreck: WorldObject = cars[2]
	var to := Transform3D(Basis(Vector3.UP, 1.1), Vector3(10, world.get_height(10, 640), 640))
	world.place_object(parked.id, to)
	world.take_object(lost.id)
	world.place_object(wreck.id, to.translated(Vector3(9, 0, 0)), true)
	var state: Dictionary = bytes_to_var(var_to_bytes(world.save_state()))
	await let_go()
	world = await load_world()
	_shared = world
	world.set_focus(walker)
	check(world.get_object(parked.id).place.is_equal_approx(parked.place), "a new day begins with everything in its place")
	world.load_state(state)
	var again := world.get_object(parked.id)
	check(again.moved and again.place.is_equal_approx(to) and again.is_sound(), "the car stands where it was left")
	check(world.get_object(lost.id) == null, "what was taken stays away")
	check(world.get_object(wreck.id).wrecked, "a wreck stays one")
	check(await go(10, 650), "there")
	check(_inside(to.origin + Vector3.UP * 0.7), "and it is solid")
	world.take_object(parked.id)
	world.take_object(wreck.id)


func test_only_so_many_things_stand_somewhere_else() -> void:
	check(await go(0, 600), "the green is there")
	var cars := world.find_objects(CARS, STREET, 2500.0).filter(func(it: WorldObject) -> bool: return it.is_sound() and not it.moved)
	check(cars.size() > WorldObjects.MOST + 4, "enough cars: %d" % cars.size())
	for i in WorldObjects.MOST + 4:
		var at := Vector3(-60.0 + (i % 12) * 10.0, 0, 500.0 + (i / 12) * 12.0)
		at.y = world.get_height(at.x, at.z)
		world.place_object((cars[i] as WorldObject).id, Transform3D(Basis.IDENTITY, at))
	var left := 0
	for i in WorldObjects.MOST + 4:
		left += int(world.get_object((cars[i] as WorldObject).id) != null)
	check_eq(left, WorldObjects.MOST, "the farthest have made room")
	for i in WorldObjects.MOST + 4:
		world.take_object((cars[i] as WorldObject).id)


func test_one_drives_on_the_right_everywhere() -> void:
	var roads := world.get_road_graph()
	check(roads.points.size() > 5000, "all roads: %d points" % roads.points.size())
	check_eq(roads.half.size(), roads.points.size(), "a width for each")
	var narrow := INF
	var one_way := 0
	for i in roads.points.size():
		narrow = minf(narrow, roads.half[i])
		if roads.way[i] == 0:
			continue
		one_way += 1
		# The other carriageway lies to the left of whoever drives here.
		for n in roads.neighbors(i):
			if roads.may_drive(i, n) and roads.way[n] == roads.way[i] and one_way % 9 == 0:
				var ahead := (roads.points[n] - roads.points[i]).normalized()
				var left := roads.points[i] + Vector3.UP.cross(ahead) * 18.4
				var twin := INF
				for k in range(roads.points.size()):
					if roads.way[k] == -roads.way[i]:
						twin = minf(twin, Vector2(roads.points[k].x - left.x, roads.points[k].z - left.z).length())
				check(twin < 8.0, "opposite traffic is on the left at %s" % roads.points[i])
				break
	check(narrow > 1.4 and one_way > 100, "narrowest %.2f m, %d points of a highway" % [narrow * 2.0, one_way])
	var from := roads.closest(Vector3(0, 0, 600))
	var way := roads.find_way(from, roads.closest(STREET))
	check(way.size() > 100, "there is a way to town")
	var lane := roads.lane_at(from, Vector3.FORWARD)
	check(lane.x > roads.points[from].x and absf(lane.z - roads.points[from].z) < 0.01, "driving north the lane is on the east side")


func test_zz_let_go() -> void:
	await let_go()
	check(true, "the world is gone")
