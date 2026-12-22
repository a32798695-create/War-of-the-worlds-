class_name WalkGraph
extends RefCounted
## Undirected graph of walkable points (pavements, paths, road shoulders).
## Built once by the world, shared read-only by crowd simulation.

var points := PackedVector3Array()
## Flat pairs: edges[2i], edges[2i+1] are indices into points.
var edges := PackedInt32Array()

var _adjacency: Array[PackedInt32Array] = []
var _astar: AStar3D
var _cell := 24.0
var _buckets: Dictionary[Vector2i, PackedInt32Array] = {}


## Call after filling points and edges.
func build() -> void:
	_adjacency.clear()
	_adjacency.resize(points.size())
	for i in points.size():
		_adjacency[i] = PackedInt32Array()
	_astar = AStar3D.new()
	_astar.reserve_space(maxi(points.size(), 1))
	for i in points.size():
		_astar.add_point(i, points[i])
	for e in range(0, edges.size() - 1, 2):
		var a := edges[e]
		var b := edges[e + 1]
		if a == b or a < 0 or b < 0 or a >= points.size() or b >= points.size():
			continue
		_adjacency[a].append(b)
		_adjacency[b].append(a)
		_astar.connect_points(a, b)
	_buckets.clear()
	for i in points.size():
		var key := _key(points[i])
		if not _buckets.has(key):
			_buckets[key] = PackedInt32Array()
		_buckets[key].append(i)


func neighbors(index: int) -> PackedInt32Array:
	return _adjacency[index] if index >= 0 and index < _adjacency.size() else PackedInt32Array()


## Index of the closest point, or -1 when the graph is empty.
func nearest_point(position: Vector3, max_rings := 12) -> int:
	if points.is_empty():
		return -1
	var origin := _key(position)
	var best := -1
	var best_d := INF
	for ring in max_rings + 1:
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var bucket: PackedInt32Array = _buckets.get(origin + Vector2i(dx, dz), PackedInt32Array())
				for i in bucket:
					var d := Vector2(points[i].x - position.x, points[i].z - position.z).length_squared()
					if d < best_d:
						best_d = d
						best = i
		# One extra ring guarantees nothing closer was missed at a bucket edge.
		if best >= 0 and ring * _cell > sqrt(best_d):
			return best
	if best >= 0:
		return best
	return _astar.get_closest_point(position)


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := nearest_point(from)
	var b := nearest_point(to)
	if a < 0 or b < 0:
		return PackedVector3Array()
	return _astar.get_point_path(a, b, true)


func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / _cell), floori(p.z / _cell))
