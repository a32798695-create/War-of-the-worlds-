class_name RoadGraph
extends WalkGraph
## Every road of the map that can be driven, as points about every 9 m in the middle of the
## carriageway. In this valley one drives on the right.

## Half the width of the carriageway at each point, metres.
var half := PackedFloat32Array()
## How fast one usually drives there, m/s.
var pace := PackedFloat32Array()
## 0: both ways. 1: only towards the neighbour with the higher number, -1: with the lower one.
## A highway has two rows of points, one for each direction.
var way := PackedInt32Array()
## How much slower than the fastest road, for find_path.
var cost := PackedFloat32Array()


func build() -> void:
	super()
	for i in cost.size():
		_astar.set_point_weight_scale(i, maxf(cost[i], 0.05))


## Whether one may drive from a point to its neighbour.
func may_drive(from: int, to: int) -> bool:
	return way[from] == 0 or (to - from) * way[from] > 0


## The point closest to a place, however far away.
func closest(at: Vector3) -> int:
	return _astar.get_closest_point(at)


## Numbers of the points along the best way between two of them, both included.
func find_way(from: int, to: int) -> PackedInt64Array:
	return _astar.get_id_path(from, to) if from >= 0 and to >= 0 else PackedInt64Array()


## Where a car goes at a point when it drives in this (flat) direction: the middle of its lane.
func lane_at(point: int, direction: Vector3) -> Vector3:
	var right := direction.cross(Vector3.UP).normalized()
	return points[point] + right * half[point] * 0.5
