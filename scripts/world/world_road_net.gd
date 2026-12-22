class_name WorldRoadNet
extends RefCounted
## Route finding along the regional roads: one graph over every road of the map, weighted
## by how fast a road is.

var _astar := AStar3D.new()
var _points := PackedFloat32Array()
var _lock := Mutex.new()


func setup(data: WorldData) -> void:
	_points = data.tables["road_points"]
	var edges: PackedInt32Array = data.tables["road_edges"]
	var cost: PackedFloat32Array = data.tables["road_cost"]
	var n := _points.size() / 3
	_astar.reserve_space(n)
	for i in n:
		_astar.add_point(i, _at(i), maxf(cost[i], 0.05))
	for e in range(0, edges.size(), 2):
		_astar.connect_points(edges[e], edges[e + 1])


func point_count() -> int:
	return _points.size() / 3


## Points from `from` along the roads to `to`; both ends are included.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	_lock.lock()
	var a := _astar.get_closest_point(from)
	var b := _astar.get_closest_point(to)
	var ids := _astar.get_id_path(a, b) if a >= 0 and b >= 0 else PackedInt64Array()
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
	return Vector3(_points[i * 3], _points[i * 3 + 1], _points[i * 3 + 2])


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
