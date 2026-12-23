extends HumansCase
## Close to the player people go round houses, walls and fences, also when they run for their lives.

const PLACE := Vector2(-6.3, 665.6)
const MOST := 8

var _space: PhysicsDirectSpaceState3D
var _body := PhysicsShapeQueryParameters3D.new()


func test_who_flees_goes_round() -> void:
	await _start(false)
	people.set_process(false)
	await _stand_at(PLACE)
	var starts := _barred_places()
	check(starts.size() >= 5, "places behind something: %d" % starts.size())
	var crowd := people.crowd
	var led := _flee(starts)
	print("with agents: ", led)
	var guides := crowd.guides
	crowd.guides = null
	var straight := _flee(starts)
	print("without:     ", straight)
	crowd.guides = guides
	check(straight.touched > straight.steps / 4, "straight on they would run through things: %d of %d steps" % [straight.touched, straight.steps])
	# A shoulder may brush a corner.
	check(led.touched <= led.steps / 50, "%d of %d steps touch something solid" % [led.touched, led.steps])
	check(led.arrived >= starts.size() - 1, "%d of %d reached the pavement" % [led.arrived, starts.size()])
	check(led.searches >= starts.size() / 2, "ways looked for: %d" % led.searches)
	check(led.most <= 1, "%d ways looked for in one picture" % led.most)
	check(led.together <= people.tuning.guides, "%d agents at once" % led.together)


## Everybody at once from the given places, a machine behind them.
func _flee(starts: Array[Vector3]) -> Dictionary:
	var crowd := people.crowd
	var out := {"steps": 0, "touched": 0, "arrived": 0, "searches": 0, "most": 0, "together": 0}
	var graph := crowd.places[0].graph
	crowd.rng.seed = 5
	var runners := PackedInt32Array()
	var there := PackedByteArray()
	there.resize(starts.size())
	for i in crowd.count:
		if crowd.home[i] == 0 and crowd.mode[i] > CrowdState.Mode.INSIDE and runners.size() < starts.size():
			var at := starts[runners.size()]
			var way := (graph.points[graph.nearest_point(at)] - at) * Vector3(1.0, 0.0, 1.0)
			crowd.put_down(i, at, 0.0)
			crowd.temper[i] = CrowdFear.Temper.STEADY
			crowd.fear[i] = 0.5
			crowd.scare[i] = at - way.normalized() * 70.0
			crowd.safe[i] = 400.0
			crowd._start_running(i, at)
			runners.append(i)
	for step in 360:
		var before := people.guides.searches
		crowd.advance(1.0 / 30.0, 30)
		out.searches += people.guides.searches - before
		out.most = maxi(out.most, people.guides.searches - before)
		out.together = maxi(out.together, people.guides.count_led())
		for k in runners.size():
			var i := runners[k]
			if crowd.mode[i] != CrowdState.Mode.FLEE or crowd.legs[i] == CrowdDaily.THROUGH or there[k] == 1:
				continue
			var at := crowd.where(i)
			out.steps += 1
			out.touched += 1 if _touches(at) else 0
			var goal := graph.points[graph.nearest_point(starts[k])]
			if Vector2(goal.x - at.x, goal.z - at.z).length() < 3.5:
				there[k] = 1
				out.arrived += 1
	return out


## Behind the houses round the player, where something stands between a person and the nearest pavement.
func _barred_places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var graph := people.crowd.places[0].graph
	var map := people.get_world_3d().navigation_map
	var walls := Game.world.get_blockers(people.crowd.eye, 30.0)
	for k in range(0, walls.size(), 6):
		for side: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
			var out_by := Vector2(side.x * (walls[k + 2] + 1.4), side.y * (walls[k + 3] + 1.4)).rotated(-walls[k + 4])
			var at := Vector3(walls[k] + out_by.x, 0.0, walls[k + 1] + out_by.y)
			at.y = Game.world.get_floor_height(at.x, at.z)
			var goal := graph.points[graph.nearest_point(at)]
			var on_map := NavigationServer3D.map_get_closest_point(map, at)
			if Vector2(on_map.x - at.x, on_map.z - at.z).length() > 0.3 or _touches(at) or at.distance_to(people.crowd.eye) > 36.0:
				continue
			if people.guides._is_clear(at, goal) or NavigationServer3D.map_get_path(map, at, goal, true, 1).size() < 3:
				continue
			out.append(at)
			break
		if out.size() == MOST:
			break
	return out


func _touches(at: Vector3) -> bool:
	_body.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.05)
	return not _space.intersect_shape(_body, 1).is_empty()


## The world and its walking map come to where somebody stands.
func _stand_at(place: Vector2) -> void:
	var node := Node3D.new()
	add_child(node)
	var at := Vector3(place.x, Game.world.get_floor_height(place.x, place.y) + 1.7, place.y)
	node.global_position = at
	Game.world.set_focus(node)
	people.crowd.eye = at
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.2
	capsule.height = 1.1
	_body.shape = capsule
	_body.collision_mask = CrowdGuides.SOLID
	_space = people.get_world_3d().direct_space_state
	var map := people.get_world_3d().navigation_map
	var until := Time.get_ticks_msec() + 60000
	var missing := true
	while missing and Time.get_ticks_msec() < until:
		await wait_physics(10)
		missing = not Game.world.is_ready_at(at)
		for n in 8:
			var p := at + Vector3(sin(n * TAU / 8.0), 0.0, cos(n * TAU / 8.0)) * 45.0
			p.y = Game.world.get_floor_height(p.x, p.z)
			missing = missing or NavigationServer3D.map_get_closest_point(map, p).distance_to(p) > 14.0
	check(not missing, "the walking map is there")
