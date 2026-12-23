extends WorldCase
## Every road of the valley as somebody on foot meets it.

## Decks with another road underneath: the two overpasses over the trunk road and the trunk road
## itself over Tarrow Road. get_floor_height knows only one height for a point and answers with
## the deck, so the lower roads would seem to jump up there. Whoever comes along below stays on
## the ground if there is room to walk upright.
const PASSED_BELOW: Array[String] = ["Works Link", "South Road", "Corrow Trunk Road"]
const HEADROOM := 2.2
## People on foot turn back this far from the edge of the valley (see player_body.gd).
const EDGE := 30.0
## As far as the approaches of a bridge are walked.
const APPROACH := 40.0
const STEP := 0.35
const STEEPEST := 0.577

static var _untouched := false


## Other tests open the ground and burn streets: the roads are walked in a valley of their own.
func before_each() -> void:
	if not _untouched:
		await let_go()
		_untouched = true
	await super()


## Along the middle of every road: no step, no wall, no water, no house in the way.
func test_every_road_can_be_walked() -> void:
	var points: PackedFloat32Array = world.data.tables["road_points"]
	var edges: PackedInt32Array = world.data.tables["road_edges"]
	var faults: Array[Dictionary] = []
	var metres := 0.0
	for e in range(0, edges.size(), 2):
		var a := Vector2(points[edges[e] * 3], points[edges[e] * 3 + 2])
		var b := Vector2(points[edges[e + 1] * 3], points[edges[e + 1] * 3 + 2])
		var length := a.distance_to(b)
		metres += length
		var before := INF
		# The graph knows on which level a road runs.
		var level := points[edges[e] * 3 + 1]
		for k in int(length / 0.5) + 1:
			var p := a.lerp(b, minf(k * 0.5 / maxf(length, 0.01), 1.0))
			if maxf(absf(p.x), absf(p.y)) > world.get_half_extent() - EDGE:
				break
			var here := floor_beside(p, level)
			level = here
			if before < INF and absf(here - before) > STEP:
				faults.append({"what": "step", "size": absf(here - before), "at": p})
			before = here
			var deep := world.get_water_height(p.x, p.y) - here
			if deep > 0.12:
				faults.append({"what": "water", "size": deep, "at": p})
		var middle := (a + b) * 0.5
		var near := world.get_blockers(Vector3(middle.x, 0, middle.y), length * 0.5 + 40.0)
		for i in range(0, near.size(), 6):
			var home := Vector2(near[i], near[i + 1])
			var half := Vector2(near[i + 2], near[i + 3])
			for k in int(length / 1.0) + 1:
				var p := a.lerp(b, minf(k / maxf(length, 0.01), 1.0))
				var off := (p - home).rotated(near[i + 4])
				if absf(off.x) < half.x + 0.4 and absf(off.y) < half.y + 0.4 and near[i + 5] > world.get_floor_height(p.x, p.y) + 0.5:
					faults.append({"what": "house", "size": near[i + 5] - world.get_floor_height(p.x, p.y), "at": p})
	# One line a place, not one a sample.
	var places: Array[Dictionary] = []
	for fault in faults:
		var known := false
		for place in places:
			if place["what"] == fault["what"] and (place["at"] as Vector2).distance_to(fault["at"]) < 25.0:
				place["count"] += 1
				place["size"] = maxf(place["size"], fault["size"])
				known = true
				break
		if not known:
			fault["count"] = 1
			places.append(fault)
	for place in places:
		print("ROAD %-6s %5.2f m  x%-3d at %7.0f %7.0f" % [place["what"], place["size"], place["count"], (place["at"] as Vector2).x, (place["at"] as Vector2).y])
	print("ROAD %.0f km, %d places" % [metres / 1000.0, places.size()])
	check(places.is_empty(), "%d places where a road cannot be walked" % places.size())


## The same for the ways people take inside the villages and towns.
func test_every_footpath_can_be_walked() -> void:
	var faults := 0
	var metres := 0.0
	for info in world.get_settlements():
		var graph := world.get_walk_graph(info.index)
		var worst: Array[String] = []
		var last := Vector2.INF
		for e in range(0, graph.edges.size() - 1, 2):
			var a := Vector2(graph.points[graph.edges[e]].x, graph.points[graph.edges[e]].z)
			var b := Vector2(graph.points[graph.edges[e + 1]].x, graph.points[graph.edges[e + 1]].z)
			var length := a.distance_to(b)
			metres += length
			var before := INF
			for k in int(length / 0.5) + 1:
				var p := a.lerp(b, minf(k * 0.5 / maxf(length, 0.01), 1.0))
				var here := world.get_floor_height(p.x, p.y)
				var step := absf(here - before) if before < INF else 0.0
				var deep := world.get_water_height(p.x, p.y) - here
				before = here
				if step <= 0.45 and deep <= 0.12:
					continue
				faults += 1
				if last == Vector2.INF or last.distance_to(p) > 15.0:
					worst.append("%s %.2f m at (%.0f, %.0f)" % ["step" if step > 0.45 else "water", step if step > 0.45 else deep, p.x, p.y])
				last = p
		if not worst.is_empty():
			print("ROAD path %s: %d places: %s" % [info.name, worst.size(), ", ".join(worst.slice(0, 14))])
		check(worst.is_empty(), "%s: %d places where a footpath cannot be walked" % [info.name, worst.size()])
	print("ROAD paths %.0f km, %d samples" % [metres / 1000.0, faults])


## Every deck and its approaches, in both directions, in the middle, along both edges of the road
## and on the pavements: what a body feels, what the crowd is told, and that both agree.
func test_every_bridge_can_be_crossed() -> void:
	var points: PackedFloat32Array = world.data.tables["deck_points"]
	for deck: Dictionary in world.data.tables["decks"]:
		var start := int(deck["start"])
		var last := start + int(deck["count"]) - 1
		var middle := PackedVector2Array()
		for k in range(start, last + 1):
			middle.append(Vector2(points[k * 3], points[k * 3 + 2]))
		var name := "%s over %s" % [deck["road"], deck["over"]]
		var edge := maxf(absf(middle[0].x), maxf(absf(middle[0].y), maxf(absf(middle[-1].x), absf(middle[-1].y))))
		if edge > world.get_half_extent() - EDGE - APPROACH:
			continue
		var wide := float(deck["half"])
		var foot := float(deck["foot"])
		var lines := PackedFloat32Array([0.0, 0.4 - wide, wide - 0.4])
		if foot > 0.0:
			lines.append_array([-wide - foot * 0.5, wide + foot * 0.5])
		if str(deck["kind"]) == "highway":
			lines.append_array([-9.2, 9.2])
		var centre := middle.duplicate()
		for p in _onward(middle[-1], (middle[-1] - middle[-2]).normalized()):
			centre.append(p)
		centre.reverse()
		for p in _onward(middle[0], (middle[0] - middle[1]).normalized()):
			centre.append(p)
		var place := middle[middle.size() / 2]
		check(await go(place.x, place.y), "%s gets ready" % name)
		var worst := {"step": 0.0, "felt step": 0.0, "slope": 0.0, "difference": 0.0, "water": 0.0, "blocked": 0.0}
		var where: Dictionary[String, Vector2] = {}
		for off in lines:
			for back: bool in [false, true]:
				var way := centre.duplicate()
				if back:
					way.reverse()
				_cross(way, -off if back else off, points[start * 3 + 1], worst, where)
		check(worst["step"] <= STEP, "%s: the crowd meets a step of %.2f m at %s" % [name, worst["step"], where.get("step")])
		check(worst["felt step"] <= STEP, "%s: a body meets a step of %.2f m at %s" % [name, worst["felt step"], where.get("felt step")])
		check(worst["slope"] <= STEEPEST, "%s: %.0f degrees steep at %s" % [name, rad_to_deg(atan(worst["slope"])), where.get("slope")])
		check(worst["difference"] <= 0.2, "%s: crowd and body stand %.2f m apart at %s" % [name, worst["difference"], where.get("difference")])
		check(worst["water"] <= 0.12, "%s: %.2f m of water at %s" % [name, worst["water"], where.get("water")])
		check(worst["blocked"] == 0.0, "%s: something stands in the middle of the road at %s" % [name, where.get("blocked")])


## Lamps, bins, boxes and cars of a street stand on it, not on the river bed below its bridge.
func test_nothing_of_a_street_stands_below_its_bridge() -> void:
	var points: PackedFloat32Array = world.data.tables["deck_points"]
	var rows: PackedFloat32Array = world.data.tables["object_xform"]
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	var stands := PackedVector3Array()
	for row in kinds.size():
		stands.append(WorldImpacts.transform_at(rows, row * 12).origin)
	for deck: Dictionary in world.data.tables["decks"]:
		if PASSED_BELOW.has(str(deck["road"])):
			continue
		var start := int(deck["start"])
		var middle := Curve3D.new()
		for k in range(start, start + int(deck["count"])):
			middle.add_point(Vector3(points[k * 3], points[k * 3 + 1], points[k * 3 + 2]))
		var ends := middle.get_baked_length()
		var centre := middle.sample_baked(ends * 0.5)
		var wide := float(deck["half"]) + float(deck["foot"]) + 1.0
		var low := PackedStringArray()
		for row in stands.size():
			var at := stands[row]
			if Vector2(at.x - centre.x, at.z - centre.z).length() > ends * 0.5 + wide:
				continue
			var along := middle.get_closest_offset(Vector3(at.x, centre.y, at.z))
			var top := middle.sample_baked(along)
			if along > 0.5 and along < ends - 0.5 and Vector2(at.x - top.x, at.z - top.z).length() < wide and at.y < top.y - 0.6:
				low.append("%s at %s" % [world.kit.names[kinds[row]], at.round()])
		check(low.is_empty(), "%s over %s: %s" % [deck["road"], deck["over"], ", ".join(low)])


## Walks along `way`, `off` metres to its right, and notes the worst of everything.
func _cross(way: PackedVector2Array, off: float, level: float, worst: Dictionary, where: Dictionary[String, Vector2]) -> void:
	var told := PackedFloat32Array()
	var feels := level
	var before := Vector2.INF
	var first := true
	var walked := 0.0
	for i in way.size() - 1:
		var a := way[i]
		var b := way[i + 1]
		var length := a.distance_to(b)
		while walked < length:
			var at := a.lerp(b, walked / length)
			var side := (b - a).normalized().orthogonal() * -off
			var p := at + side
			walked += 0.5
			if first:
				# The end of an approach may lie far below or above the deck.
				level = world.get_height(p.x, p.y)
			var floor_ := floor_beside(p, level)
			if _occupied(p):
				# A car parked at the kerb: people walk round it. None may stand in the middle.
				if off == 0.0:
					_note(worst, where, "blocked", 1.0, p)
				before = Vector2.INF
				level = floor_
				feels = floor_
				continue
			var feel := _felt_from(p, floor_ + 1.4)
			_note(worst, where, "difference", absf(feel - floor_), p)
			_note(worst, where, "water", world.get_water_height(p.x, p.y) - floor_, p)
			# Beside a corner of the road two samples lie further apart: no step, only a longer stride.
			if p.distance_to(before) > 0.75:
				told.clear()
			elif not first:
				_note(worst, where, "step", absf(floor_ - level), p)
				_note(worst, where, "felt step", absf(feel - feels), p)
			before = p
			told.append(floor_)
			if told.size() > 8:
				_note(worst, where, "slope", absf(told[-1] - told[-9]) / 4.0, p)
			level = floor_
			feels = feel
			first = false
		walked -= length


func _occupied(p: Vector2) -> bool:
	var list := world.get_blockers(Vector3(p.x, 0, p.y), 0.6)
	for o in range(0, list.size(), 6):
		var inside := (p - Vector2(list[o], list[o + 1])).rotated(list[o + 4])
		if absf(inside.x) < list[o + 2] + 0.1 and absf(inside.y) < list[o + 3] + 0.1:
			return true
	return false


func _note(worst: Dictionary, where: Dictionary[String, Vector2], what: String, size: float, at: Vector2) -> void:
	if size > worst[what]:
		worst[what] = size
		where[what] = at.round()


## The next 40 m of road beyond the end of a deck: from point to point of the road graph,
## straight on where there is none (the railway).
func _onward(from: Vector2, toward: Vector2) -> PackedVector2Array:
	var points: PackedFloat32Array = world.data.tables["road_points"]
	var near := PackedVector2Array()
	for i in range(0, points.size(), 3):
		var p := Vector2(points[i], points[i + 2])
		if p.distance_squared_to(from) < 60.0 * 60.0:
			near.append(p)
	var out := PackedVector2Array()
	var at := from
	var walked := 0.0
	while walked < APPROACH:
		var next := at + toward * 5.0
		var best := 16.0
		for p in near:
			var ahead := (p - at).dot(toward)
			if ahead > 3.0 and ahead < best and absf((p - at).cross(toward)) < 0.6 + ahead * 0.25:
				best = ahead
				next = p
		walked += at.distance_to(next)
		toward = (next - at).normalized()
		at = next
		out.append(at)
	return out


## The floor of somebody who comes from `level`: on the bridge or below it.
func floor_beside(p: Vector2, level: float) -> float:
	var top := world.get_floor_height(p.x, p.y)
	var ground := world.get_height(p.x, p.y)
	if top - ground < HEADROOM or absf(top - level) < absf(ground - level):
		return top
	for deck: Dictionary in world.data.tables["decks"]:
		if PASSED_BELOW.has(str(deck["road"])) and Vector2(deck["mid"][0], deck["mid"][1]).distance_to(p) < 60.0:
			return ground
	return top


## Height of the collision below a point, seen from just above it.
func _felt_from(p: Vector2, y: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, y, p.y), Vector3(p.x, y - 12.0, p.y), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF
