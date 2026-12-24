class_name WorldRoadNet
extends RefCounted
## Route finding along the regional roads: one graph over every road of the map, weighted
## by how fast a road is.

var graph := RoadGraph.new()
var _lock := Mutex.new()


## Any thread, once.
func setup(data: WorldData) -> void:
	var at: PackedFloat32Array = data.tables["road_points"]
	graph.points.resize(at.size() / 3)
	for i in graph.points.size():
		graph.points[i] = Vector3(at[i * 3], at[i * 3 + 1], at[i * 3 + 2])
	graph.edges = data.tables["road_edges"]
	graph.cost = data.tables["road_cost"]
	graph.half = data.tables["road_half"]
	graph.pace = data.tables["road_pace"]
	graph.way = data.tables["road_way"]
	graph.build()


func point_count() -> int:
	return graph.points.size()


## Points from `from` along the roads to `to`; both ends are included.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	_lock.lock()
	var ids := graph.find_way(graph.closest(from), graph.closest(to))
	_lock.unlock()
	var out := PackedVector3Array()
	if ids.is_empty():
		return out
	# Join the road where the walk to it is shortest instead of at a sample behind us.
	var first := 0
	var last := ids.size() - 1
	while last - first > 1 and _flat(_at(ids[first + 1]), from) < _flat(_at(ids[first]), from):
		first += 1
	while last - first > 1 and _flat(_at(ids[last - 1]), to) < _flat(_at(ids[last]), to):
		last -= 1
	if _flat(from, _at(ids[first])) > 1.0:
		out.append(from)
	for i in range(first, last + 1):
		out.append(_at(ids[i]))
	if _flat(to, _at(ids[last])) > 1.0:
		out.append(to)
	return out


func _at(i: int) -> Vector3:
	return graph.points[i]


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
