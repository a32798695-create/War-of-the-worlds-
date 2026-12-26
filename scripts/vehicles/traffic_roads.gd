class_name TrafficRoads
extends RefCounted
## Where the traffic goes: the road graph, a map to find roads near a place quickly, and which way a
## driver takes where roads meet.

## Side of a square of the map, metres.
const CELL := 128.0
## How much more a road is wanted that leads away from what one flees.
const FLEES := 1.4

var graph: RoadGraph
var rng := RandomNumberGenerator.new()
## What everybody drives away from where roads meet, or INF.
var dread := Vector3.INF

var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(of: RoadGraph) -> void:
	graph = of
	rng.seed = 4711


## Writes the map; tree: some of it in every picture, so that nothing stands still meanwhile.
func survey(tree: SceneTree) -> void:
	for i in graph.points.size():
		var cell := _cell(graph.points[i])
		if not _cells.has(cell):
			_cells[cell] = PackedInt32Array()
		_cells[cell].append(i)
		if i % 1500 == 1499:
			await tree.process_frame


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## Any point of a road between two distances from a place, or -1.
func somewhere(here: Vector3, inner: float, outer: float) -> int:
	var a := rng.randf() * TAU
	var cell: PackedInt32Array = _cells.get(_cell(here + Vector3(sin(a), 0.0, cos(a)) * rng.randf_range(inner, outer)), PackedInt32Array())
	return -1 if cell.is_empty() else cell[rng.randi() % cell.size()]


## Half the width of the road at a place.
func half_at(at: Vector3) -> float:
	var i := graph.nearest_point(at, 2)
	return graph.half[i] if i >= 0 else 3.0


## The middle of the lane at a point, for who comes from `before` and goes to `after`.
func lane(before: int, at: int, after: int) -> Vector3:
	var way := graph.points[after] - graph.points[before]
	way.y = 0.0
	return graph.lane_at(at, way.normalized())


## The road from its last two points on: adds as many points as it finds, with the speed at each, and
## returns the last two.
func go_on(ends: Vector2i, count: int, points: PackedVector3Array, fast: PackedFloat32Array) -> Vector2i:
	for n in count:
		var next := _choose(ends.x, ends.y)
		if next < 0:
			break
		points.append(lane(ends.x, ends.y, next))
		fast.append(graph.pace[ends.y] * 0.94)
		ends = Vector2i(ends.y, next)
	return ends


## Mostly straight on, sometimes round a corner.
func _choose(before: int, at: int) -> int:
	var came := (graph.points[at] - graph.points[before]).normalized()
	var best := -1
	var most := -INF
	for next in graph.neighbors(at):
		if next == before or not graph.may_drive(at, next):
			continue
		var way := (graph.points[next] - graph.points[at]).normalized()
		var straight := came.dot(way)
		if straight < -0.1:
			continue
		var wish := straight + graph.half[next] * 0.04 + rng.randf() * 0.75
		if dread.is_finite():
			wish += FLEES * way.dot((graph.points[at] - dread).normalized())
		if wish > most:
			most = wish
			best = next
	return best
