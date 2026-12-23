class_name NavPieces
extends RefCounted
## Puts the triangles of a baked walking map together to convex pieces, as large as they get.
##
## A search walks from piece to piece: with 5,500 of them in a town instead of 13,000 it has fewer
## to look at, and its way half as many corners. Corners stay where they are: neighbours still
## share them.

## How far a corner may lie off a piece, seen from the side and from above. Metres.
const BUMP := 0.15
const DENT := 0.02


static func join(mesh: NavigationMesh) -> void:
	var points := mesh.get_vertices()
	var rings: Array[PackedInt32Array] = []
	# Directed edge -> the piece that has it on its rim.
	var owner: Dictionary[int, int] = {}
	for i in mesh.get_polygon_count():
		var ring := mesh.get_polygon(i)
		rings.append(ring)
		for k in ring.size():
			owner[ring[k - 1] << 32 | ring[k]] = i
	var turn := _turn(rings, points)
	# The longest edges go first: what is left are compact pieces, not slivers.
	var edges := PackedInt64Array()
	for edge: int in owner:
		var a := edge >> 32
		var b := edge & 0xffffffff
		if a < b and owner.has(b << 32 | a):
			edges.append(int(points[a].distance_squared_to(points[b]) * 100.0) << 40 | a << 20 | b)
	edges.sort()
	for e in range(edges.size() - 1, -1, -1):
		var a := edges[e] >> 20 & 0xfffff
		var b := edges[e] & 0xfffff
		var one: int = owner[a << 32 | b]
		var two: int = owner[b << 32 | a]
		if one == two:
			continue
		# The only corners that change are the two ends of the edge.
		var p := rings[one]
		var q := rings[two]
		var i := p.find(b)
		var j := q.find(a)
		if _dent(points[p[i - 2]], points[a], points[q[(j + 1) % q.size()]], turn) or _dent(points[q[j - 2]], points[b], points[p[(i + 1) % p.size()]], turn):
			continue
		var ring := _merged(p, q, i, j)
		if not _is_flat(ring, points):
			continue
		for k in rings[two].size():
			owner[rings[two][k - 1] << 32 | rings[two][k]] = one
		rings[one] = ring
		rings[two] = PackedInt32Array()
	_thin(rings, points)
	mesh.clear_polygons()
	for ring in rings:
		if ring.size() > 2:
			mesh.add_polygon(ring)


## Which way round the pieces run, seen from above: 1 or -1.
static func _turn(rings: Array[PackedInt32Array], points: PackedVector3Array) -> float:
	var sum := 0.0
	for ring in rings:
		sum += (points[ring[1]] - points[ring[0]]).cross(points[ring[2]] - points[ring[0]]).y
	return signf(sum)


## The common edge ends in corner i of `one` and in corner j of `two`.
static func _merged(one: PackedInt32Array, two: PackedInt32Array, i: int, j: int) -> PackedInt32Array:
	var out := one.slice(i)
	out.append_array(one.slice(0, i))
	var rest := two.slice(j)
	rest.append_array(two.slice(0, j))
	out.append_array(rest.slice(1, rest.size() - 1))
	# They may touch along more than one edge: there and back again is no rim.
	var k := 0
	while k < out.size() and out.size() > 3:
		if out[k - 1] == out[(k + 1) % out.size()]:
			var next := (k + 1) % out.size()
			out.remove_at(maxi(k, next))
			out.remove_at(mini(k, next))
			k = 0
		else:
			k += 1
	return out


## Does the rim bend inward at q?
static func _dent(p: Vector3, q: Vector3, r: Vector3, turn: float) -> bool:
	var chord := Vector2(r.x - p.x, r.z - p.z)
	return (chord.x * (q.z - p.z) - chord.y * (q.x - p.x)) * turn < -DENT * chord.length()


static func _is_flat(ring: PackedInt32Array, points: PackedVector3Array) -> bool:
	# Seen from a corner: far from the middle of the map the products lose every digit that counts.
	var from := points[ring[0]]
	var normal := Vector3.ZERO
	var middle := Vector3.ZERO
	for k in ring.size():
		normal += (points[ring[k - 1]] - from).cross(points[ring[k]] - from)
		middle += points[ring[k]] - from
	middle = from + middle / ring.size()
	normal = normal.normalized()
	for i in ring:
		if absf((points[i] - middle).dot(normal)) > BUMP:
			return false
	return true


## Corners in the middle of a straight rim that no third piece needs.
static func _thin(rings: Array[PackedInt32Array], points: PackedVector3Array) -> void:
	var uses := PackedInt32Array()
	uses.resize(points.size())
	var straight := PackedInt32Array()
	straight.resize(points.size())
	for ring in rings:
		var n := ring.size()
		for k in n:
			var p := points[ring[k - 1]]
			var q := points[ring[k]]
			var r := points[ring[(k + 1) % n]]
			uses[ring[k]] += 1
			var chord := r - p
			if chord.cross(q - p).length() < DENT * chord.length():
				straight[ring[k]] += 1
	for i in rings.size():
		var ring := rings[i]
		var out := PackedInt32Array()
		for k in ring.size():
			if uses[ring[k]] > 2 or straight[ring[k]] < uses[ring[k]]:
				out.append(ring[k])
		rings[i] = out if out.size() > 2 else ring
