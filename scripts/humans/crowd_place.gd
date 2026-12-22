class_name CrowdPlace
extends RefCounted
## One settlement as its people know it: the ways between houses, where one stands about, doors to go through.

const DOOR_CELL := 16.0

var info: SettlementInfo
var graph: WalkGraph
var spots: Array[SocialSpot] = []
## Spots worth an errand, by index into `spots`, more than once when they are popular.
var errands := PackedInt32Array()
var benches := PackedInt32Array()
var jobs := PackedInt32Array()
var doors := PackedVector3Array()
## Nearest point of the ways, per spot and per door.
var spot_node := PackedInt32Array()
var door_node := PackedInt32Array()
## Doors by map cell of DOOR_CELL metres, for people who need one quickly.
var door_cells: Dictionary[Vector2i, PackedInt32Array] = {}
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
	out.spots = Game.world.get_social_spots(settlement.index)
	out.doors = Game.world.get_doors(settlement.index)
	out.spot_used.resize(out.spots.size())
	return out


## The slow part: which way passes which door. Returns false while there is more to do.
func link(budget: int) -> bool:
	while budget > 0:
		if spot_node.size() < spots.size():
			var k := spot_node.size()
			var spot := spots[k]
			spot_node.append(graph.nearest_point(spot.position))
			match spot.kind:
				&"bench":
					benches.append(k)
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
			return true
		budget -= 1
	return false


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
