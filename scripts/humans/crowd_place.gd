class_name CrowdPlace
extends RefCounted
## One settlement as its people know it: the ways between houses, where one stands about, doors to go through.

const DOOR_CELL := 16.0
## One place to stop for a talk on the pavement for so many inhabitants.
const PEOPLE_PER_CORNER := 14.0
const MEETING_CELL := 32.0
## Where people do not stand in a circle and talk.
const NO_CIRCLE: Array[StringName] = [&"bench", &"table", &"work", &"field", &"stall", &"counter", &"viewpoint"]
## A shelter so large keeps a whole crowd dry, metres.
const ROOF := 10.0

var info: SettlementInfo
var graph: WalkGraph
var spots: Array[SocialSpot] = []
## Spots worth an errand, by index into `spots`, more than once when they are popular.
var errands := PackedInt32Array()
var benches := PackedInt32Array()
var jobs := PackedInt32Array()
## Places behind a counter, and what there is to buy or to look at.
var stalls := PackedInt32Array()
var sights := PackedInt32Array()
## Points of the ways under a big roof.
var roofed := PackedInt32Array()
## Chance that a new plan is to sit down, or to go and look at something; and how much room the houses have for
## the people of the place, 1: for all.
var rest := 0.06
var draw := 0.0
var room := 1.0
## Spots with room for several people who talk, by map cell of MEETING_CELL metres; and those where somebody
## already is, or is on the way to, with room left.
var meeting_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var company: Dictionary[int, bool] = {}
var doors := PackedVector3Array()
## Nearest point of the ways, per spot and per door.
var spot_node := PackedInt32Array()
var door_node := PackedInt32Array()
## Doors by map cell of DOOR_CELL metres, for people who need one quickly.
var door_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _inner: Dictionary[int, Vector3] = {}
## People at a spot right now.
var spot_used := PackedInt32Array()
## Way out over the roads, found when somebody first needs it, and the site it leads to.
var exit_road := PackedVector3Array()
var exit_site: SiteInfo


static func make(settlement: SettlementInfo) -> CrowdPlace:
	var out := CrowdPlace.new()
	out.info = settlement
	out.graph = Game.world.get_walk_graph(settlement.index)
	if out.graph == null:
		out.graph = WalkGraph.new()
	out.spots = Game.world.get_social_spots(settlement.index).duplicate()
	for k in range(out.spots.size() - 1, -1, -1):
		if out.spots[k].capacity > 1 and not (is_off_road(out.spots[k].position) and CrowdFear.is_free(out.spots[k].position)):
			out.spots.remove_at(k)
	out._add_corners()
	out.doors = Game.world.get_doors(settlement.index)
	out.spot_used.resize(out.spots.size())
	out.room = minf(out.doors.size() * 2.0 / maxf(settlement.population, 1.0), 1.0)
	return out


## The slow part: which way passes which door. Returns false while there is more to do.
func link(budget: int) -> bool:
	while budget > 0:
		if spot_node.size() < spots.size():
			var k := spot_node.size()
			var spot := spots[k]
			spot_node.append(graph.nearest_point(spot.position))
			if spot.capacity > 1 and not NO_CIRCLE.has(spot.kind):
				var here := Vector2i(floori(spot.position.x / MEETING_CELL), floori(spot.position.z / MEETING_CELL))
				var there: PackedInt32Array = meeting_cells.get(here, PackedInt32Array())
				there.append(k)
				meeting_cells[here] = there
			match spot.kind:
				&"bench", &"table":
					benches.append(k)
				&"stall":
					stalls.append(k)
				&"counter", &"viewpoint":
					sights.append(k)
				&"work", &"field":
					jobs.append(k)
				&"plaza":
					for n in 6:
						errands.append(k)
				&"shopfront", &"church", &"bus_stop":
					for n in 2:
						errands.append(k)
				&"yard":
					errands.append(k)
		elif door_node.size() < doors.size():
			var d := door_node.size()
			door_node.append(graph.nearest_point(doors[d]))
			var cell := Vector2i(floori(doors[d].x / DOOR_CELL), floori(doors[d].z / DOOR_CELL))
			var list: PackedInt32Array = door_cells.get(cell, PackedInt32Array())
			list.append(d)
			door_cells[cell] = list
		else:
			_weigh()
			return true
		budget -= 1
	return false


## What there is to do here, for so many people.
func _weigh() -> void:
	var people := maxf(info.population, 1.0)
	rest = clampf(benches.size() / people, 0.06, 0.25)
	if not sights.is_empty():
		var together := 0
		for k in sights:
			together += spots[k].capacity
		draw = clampf(together * 1.3 / people, 0.05, 0.6)
	if room < 1.0:
		for roof in Game.world.get_sites(&"shelter"):
			if roof.radius >= ROOF and roof.position.distance_to(info.center) < info.radius:
				for p in graph.points.size():
					if graph.points[p].distance_to(roof.position) < roof.radius * 0.8:
						roofed.append(p)


## People meet anywhere along the pavement, not only where the map has a spot for it.
func _add_corners() -> void:
	if graph.points.size() < 4:
		return
	var wanted := mini(ceili(info.population / PEOPLE_PER_CORNER), graph.points.size())
	var skip := float(graph.points.size()) / wanted
	for n in wanted:
		var p := int(n * skip)
		var near := graph.neighbors(p)
		if near.is_empty():
			continue
		var along := graph.points[near[0]] - graph.points[p]
		var side := Vector3(-along.z, 0.0, along.x).normalized() * (1.0 if n % 2 else -1.0)
		for out: float in [2.3, -2.3, 3.6, -3.6, 5.2, -5.2]:
			var at := graph.points[p] + along * 0.3 + side * out
			if CrowdFear.is_free(at) and is_off_road(at, 1.1):
				var spot := SocialSpot.new()
				spot.kind = &"corner"
				spot.position = Vector3(at.x, Game.world.get_floor_height(at.x, at.z), at.z)
				spot.capacity = 3 + n % 3
				spots.append(spot)
				break


## Nobody stops for a talk where cars go.
static func is_off_road(at: Vector3, room := 0.0) -> bool:
	if Game.world.get_surface(at.x, at.z) == WorldProvider.Surface.ASPHALT:
		return false
	if room > 0.0:
		for way: Vector2 in [Vector2(room, 0.0), Vector2(-room, 0.0), Vector2(0.0, room), Vector2(0.0, -room)]:
			if Game.world.get_surface(at.x + way.x, at.z + way.y) == WorldProvider.Surface.ASPHALT:
				return false
	return true


## Somebody heads for a spot (+1) or gives it up (-1).
func book(spot: int, change: int) -> void:
	spot_used[spot] = maxi(spot_used[spot] + change, 0)
	if spot_used[spot] > 0 and spot_used[spot] < spots[spot].capacity and spots[spot].capacity > 1:
		company[spot] = true
	else:
		company.erase(spot)


## Where to go for a talk: with company in reach there, otherwise the nearest free spot, or -1.
func meeting_near(at: Vector3, reach: float) -> int:
	var best := -1
	var nearest := reach * reach
	for spot: int in company:
		var d := spots[spot].position.distance_squared_to(at)
		if d < nearest and not NO_CIRCLE.has(spots[spot].kind):
			nearest = d
			best = spot
	if best >= 0:
		return best
	var cx := floori(at.x / MEETING_CELL)
	var cz := floori(at.z / MEETING_CELL)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			for spot: int in meeting_cells.get(Vector2i(x, z), PackedInt32Array()):
				var d := spots[spot].position.distance_squared_to(at)
				if spot_used[spot] == 0 and d < nearest and d > 9.0:
					nearest = d
					best = spot
	return best


## Something to do, mostly close by: a few looked at, the nearest with room taken.
func errand_near(from: Vector3, rng: RandomNumberGenerator) -> int:
	var best := -1
	var value := INF
	for n in 6:
		var spot := errands[rng.randi() % errands.size()]
		var cost := spots[spot].position.distance_to(from) * (5.0 if spot_used[spot] >= spots[spot].capacity else 1.0)
		if cost < value:
			value = cost
			best = spot
	return best


## Just behind a door, where the wall hides who comes or goes; INF if no house is known there.
func behind(door: int) -> Vector3:
	if _inner.has(door):
		return _inner[door]
	var at := doors[door]
	var walls := Game.world.get_blockers(at, 3.0)
	var best := Vector3.INF
	var nearest := 2.5
	for k in range(0, walls.size(), 6):
		var dx := at.x - walls[k]
		var dz := at.z - walls[k + 1]
		var c := cos(walls[k + 4])
		var s := sin(walls[k + 4])
		var u := dx * c - dz * s
		var v := dx * s + dz * c
		# How far outside each pair of walls the door point lies.
		var a := absf(u) - walls[k + 2]
		var b := absf(v) - walls[k + 3]
		if maxf(a, b) < nearest and minf(walls[k + 2], walls[k + 3]) > 1.0:
			nearest = maxf(a, b)
			if a > b:
				u -= signf(u) * (a + 0.9)
			else:
				v -= signf(v) * (b + 0.9)
			best = Vector3(walls[k] + u * c + v * s, at.y, walls[k + 1] - u * s + v * c)
	_inner[door] = best
	return best


## Nearest door within `reach`, or -1.
func door_near(at: Vector3, reach: float) -> int:
	var best := -1
	var nearest := reach * reach
	var n := ceili(reach / DOOR_CELL)
	var cx := floori(at.x / DOOR_CELL)
	var cz := floori(at.z / DOOR_CELL)
	for x in range(cx - n, cx + n + 1):
		for z in range(cz - n, cz + n + 1):
			for d: int in door_cells.get(Vector2i(x, z), PackedInt32Array()):
				var far := Vector2(doors[d].x - at.x, doors[d].z - at.z).length_squared()
				if far < nearest:
					nearest = far
					best = d
	return best


## Road to the best way out of the valley for the people of this place.
func find_exit() -> void:
	if exit_site != null:
		return
	var best := INF
	for site in Game.world.get_sites(&"evacuation"):
		var d := site.position.distance_to(info.center)
		if d < best:
			best = d
			exit_site = site
	if exit_site == null:
		return
	var from := info.plaza if info.plaza != Vector3.ZERO else info.center
	exit_road = Game.world.find_road_path(from, exit_site.position)
	if exit_road.is_empty():
		exit_road = PackedVector3Array([from, exit_site.position])


## Index of the road point where a walker from `at` joins the way out.
func exit_from(at: Vector3) -> int:
	var best := 0
	var nearest := INF
	for i in exit_road.size():
		# A little farther along the road is worth a little longer walk to it.
		var d := Vector2(exit_road[i].x - at.x, exit_road[i].z - at.z).length() - i * 1.5
		if d < nearest:
			nearest = d
			best = i
	return best
