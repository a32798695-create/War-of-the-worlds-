extends TestCase
## Every layout of every house model, read from its file: complete homes, people only where there is room for them,
## chairs to sit on, doors that open.

const MODELS: Array[String] = ["cottage_a", "cottage_b", "cottage_c", "terrace_a", "terrace_b", "semi_a", "semi_b", "villa_a", "villa_b",
	"bungalow_a", "bungalow_b", "estate_a", "estate_b", "clapboard_a", "clapboard_b", "farmhouse_a", "farmhouse_b"]
const SHOULDERS := 0.26            ## Radius of somebody who stands.
const TALL := 1.7
const DUCKED := 1.1

var _library := InteriorLibrary.new()


## Calls what for the plan of every layout with its name.
func _each(what: Callable) -> void:
	for model in MODELS:
		for layout in _library.layouts_of(model):
			what.call(InteriorPlan.new(load(_library.plan_path(model, layout)) as WorldTables), "%s %d" % [model, layout])


func test_every_model_has_two_complete_homes() -> void:
	for model in MODELS:
		check(_library.layouts_of(model) >= 2, "%s has %d layouts" % [model, _library.layouts_of(model)])
	_each(func(plan: InteriorPlan, name_: String) -> void:
		var kinds: Array[String] = []
		for room: Dictionary in plan.rooms:
			kinds.append(str(room["kind"]))
		for kind: String in ["living", "kitchen", "bedroom", "bathroom"]:
			check(kinds.has(kind), "%s has a %s among %s" % [name_, kind, kinds]))


func test_people_stand_where_there_is_room() -> void:
	_each(func(plan: InteriorPlan, name_: String) -> void:
		var standing := 0
		for s: Array in plan.data["spots"]:
			var kind := str(s[0])
			if kind == "sit":
				continue
			standing += 1
			var at := Vector3(s[1], s[2], s[3])
			var room := plan.room_at(at + Vector3.UP * 0.4)
			check_eq(room, int(s[5]), "%s: %s at %s is in its room" % [name_, kind, at])
			check_near(plan.floor_at(at + Vector3.UP * 0.05), at.y, 0.03, "%s: %s at %s has its feet on the floor" % [name_, kind, at])
			var hit := _solid_at(plan, at, SHOULDERS, DUCKED if kind == "hide" else TALL)
			check(hit < 0, "%s: %s at %s stands in solid %d" % [name_, kind, at, hit])
		check(standing >= 4, "%s: %d places to stand" % [name_, standing]))


func test_nobody_looks_out_of_a_bathroom_and_all_others_look_out() -> void:
	_each(func(plan: InteriorPlan, name_: String) -> void:
		for s: Array in plan.data["spots"]:
			if s[0] != "window":
				continue
			check(not str(plan.rooms[int(s[5])]["kind"]) in ["bathroom", "toilet"], "%s: nobody at the window of a bathroom" % name_)
			var at := Vector3(s[1], 0.0, s[3])
			var ahead := Vector3(sin(float(s[4])), 0.0, cos(float(s[4])))
			var best := -1.0
			for p: Dictionary in plan.data["panes"]:
				if p["kind"] == "pane" and int(p["room"]) == int(s[5]):
					var way := (InteriorPlan.vector(p["pts"][0]) + InteriorPlan.vector(p["pts"][1])) * 0.5 - at
					way.y = 0.0
					if way.length() < 2.2:
						best = maxf(best, ahead.dot(way.normalized()))
			check(best > 0.8, "%s: looks out of the window at %s (%.2f)" % [name_, at, best]))


func test_seats_are_under_those_who_sit() -> void:
	_each(func(plan: InteriorPlan, name_: String) -> void:
		var seats := 0
		for s: Array in plan.data["spots"]:
			if s[0] != "sit":
				continue
			seats += 1
			var feet := Vector3(s[1], s[2], s[3])
			var hips := feet - Vector3(sin(float(s[4])), 0.0, cos(float(s[4]))) * InteriorHouse.LAP
			var top := _top_under(plan, hips, feet.y)
			check(top > 0.33 and top < 0.68, "%s: the seat at %s is %.2f high" % [name_, feet, top])
		check(seats >= 4, "%s: %d seats" % [name_, seats]))


func test_every_door_opens_to_one_side_at_least() -> void:
	_each(func(plan: InteriorPlan, name_: String) -> void:
		for d: Dictionary in plan.doors:
			var turns: Array = d["turns"]
			var way := int(d["way"])
			var most := maxf(turns[0], turns[1]) if way == 0 else float(turns[0 if way > 0 else 1])
			check(most >= InteriorDoor.LEAST, "%s: %s at %s opens %.2f" % [name_, d["name"], d["middle"], most]))


## The first solid an upright person touches, or -1.
func _solid_at(plan: InteriorPlan, at: Vector3, radius: float, tall: float) -> int:
	var b := plan.solids
	for i in b.size() / 8:
		var o := i * 8
		if b[o + 1] + b[o + 4] < at.y + 0.03 or b[o + 1] - b[o + 4] > at.y + tall:
			continue
		var p := Vector3(at.x - b[o], 0.0, at.z - b[o + 2]).rotated(Vector3.UP, -b[o + 6])
		if Vector2(maxf(absf(p.x) - b[o + 3], 0.0), maxf(absf(p.z) - b[o + 5], 0.0)).length() < radius:
			return i
	return -1


## Height above the floor of the highest thing one can sit on at a place.
func _top_under(plan: InteriorPlan, at: Vector3, floor_: float) -> float:
	var b := plan.solids
	var top := 0.0
	for i in b.size() / 8:
		var o := i * 8
		var high := b[o + 1] + b[o + 4] - floor_
		var p := Vector3(at.x - b[o], 0.0, at.z - b[o + 2]).rotated(Vector3.UP, -b[o + 6])
		if high < 0.75 and high > 0.0 and absf(p.x) < b[o + 3] + 0.05 and absf(p.z) < b[o + 5] + 0.05:
			top = maxf(top, high)
	return top
