class_name TrafficWay
extends RefCounted
## The piece of road a car of the traffic has before it: a smooth curve along the middle of its lane,
## how fast it can be driven at each place, and where the car has to swing out because something
## stands there.

## What a driver takes in a bend, sideways, and how he brakes before it, m/s².
const BEND := 2.8
const EASY := 1.8
## Metres over which a car swings out and back again.
const RAMP := 13.0

## One place where the lane is not free.
class Narrow:
	extends RefCounted
	## Metres along the way where it begins and ends.
	var from := 0.0
	var to := 0.0
	## How far the car has to go to the right there; to the left below 0.
	var shift := 0.0
	## Nothing fits past it.
	var shut := false


## Points of the lane from behind the car to well ahead of it, and what one drives there.
var points := PackedVector3Array()
var paces := PackedFloat32Array()
var narrows: Array[Narrow] = []
## Where the car stood at the kerb: metres to the right of the lane, and the place up to which it is there.
var kerb := Vector2.ZERO

## Metres to each point, and to the middle after it; the most one can drive at a point.
var _long := PackedFloat32Array()
var _mids := PackedFloat32Array()
var _tops := PackedFloat32Array()


func _init(along: PackedVector3Array, fast: PackedFloat32Array) -> void:
	points = along
	paces = fast
	_measure()


func length() -> float:
	return _long[_long.size() - 1]


## More road at its end; what lies farther back than `behind` is forgotten. Returns by how much every
## place on the way has become less.
func extend(along: PackedVector3Array, fast: PackedFloat32Array, behind: float) -> float:
	var drop := 0
	while drop < points.size() - 3 and _long[drop + 1] < behind:
		drop += 1
	var less := _long[drop]
	points = points.slice(drop)
	paces = paces.slice(drop)
	points.append_array(along)
	paces.append_array(fast)
	_measure()
	for one in narrows:
		one.from -= less
		one.to -= less
	kerb.y -= less
	return less


## The place at s, with the swing round whatever stands there.
func at(s: float) -> Vector3:
	var shift := shift_at(s)
	return on(s) if shift == 0.0 else on(s) + heading(s).cross(Vector3.UP) * shift


## The middle of the lane at s.
func on(s: float) -> Vector3:
	var i := _piece(s)
	var t := (s - _mids[i]) / maxf(_mids[i + 1] - _mids[i], 0.01)
	var from := (points[i] + points[i + 1]) * 0.5
	if t <= 0.0:
		return from + (points[i + 1] - points[i]).normalized() * (s - _mids[i])
	var to := (points[i + 1] + points[i + 2]) * 0.5
	return from.lerp(points[i + 1], t).lerp(points[i + 1].lerp(to, t), t)


func heading(s: float) -> Vector3:
	var i := _piece(s)
	var t := clampf((s - _mids[i]) / maxf(_mids[i + 1] - _mids[i], 0.01), 0.0, 1.0)
	var ahead := (points[i + 1] - points[i]).lerp(points[i + 2] - points[i + 1], t)
	ahead.y = 0.0
	return ahead.normalized() if ahead.length_squared() > 0.0001 else Vector3.FORWARD


## How fast one may be at s.
func top_at(s: float) -> float:
	var i := clampi(_long.bsearch(s, false) - 1, 0, points.size() - 2)
	var top := lerpf(_tops[i], _tops[i + 1], clampf((s - _long[i]) / maxf(_long[i + 1] - _long[i], 0.01), 0.0, 1.0))
	for one in narrows:
		# Past something that stands there one goes gently.
		if s > one.from - 25.0 and s < one.to:
			top = minf(top, 8.0 + maxf(one.from - s, 0.0) * 0.3)
	return maxf(top, 2.0)


func shift_at(s: float) -> float:
	var most := 0.0
	for one in narrows:
		if s > one.from - RAMP and s < one.to + RAMP:
			var share := smoothstep(one.from - RAMP, one.from, s) * (1.0 - smoothstep(one.to, one.to + RAMP, s))
			if absf(one.shift) * share > absf(most):
				most = one.shift * share
	return most + kerb.x * (1.0 - smoothstep(kerb.y, kerb.y + RAMP, s)) if kerb.x != 0.0 else most


## Where on the way something is: metres along it, and beside it to the right. INF when it is not
## within `reach` of the piece between two places.
func locate(place: Vector3, from: float, to: float, reach: float) -> Vector2:
	var best := INF
	var where := 0.0
	var s := from
	while s <= to:
		var far := on(s).distance_squared_to(place)
		if far < best:
			best = far
			where = s
		s += 6.0
	if best > pow(reach + 5.0, 2.0):
		return Vector2(INF, INF)
	for i in 2:
		where = clampf(where + (place - on(where)).dot(heading(where)), from - 6.0, to + 6.0)
	return Vector2(where, (place - on(where)).dot(heading(where).cross(Vector3.UP)))


## Which piece of the curve is at s: it bends round the point after the middle that lies behind.
func _piece(s: float) -> int:
	return clampi(_mids.bsearch(s, false) - 1, 0, points.size() - 3)


## Lengths, and how fast one may be at each point so that all bends after it can still be taken.
func _measure() -> void:
	var count := points.size()
	_long.resize(count)
	_mids.resize(count - 1)
	_tops = paces.duplicate()
	_long[0] = 0.0
	for i in range(1, count):
		_long[i] = _long[i - 1] + Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z).length()
		_mids[i - 1] = (_long[i - 1] + _long[i]) * 0.5
	for i in range(1, count - 1):
		var into := Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z) * 0.5
		var out := Vector2(points[i + 1].x - points[i].x, points[i + 1].z - points[i].z) * 0.5
		var bend := 4.0 * absf(into.cross(out)) / maxf(pow((into + out).length(), 3.0), 0.01)
		_tops[i] = minf(_tops[i], sqrt(BEND / maxf(bend, 0.001)))
	for i in range(count - 2, -1, -1):
		_tops[i] = minf(_tops[i], sqrt(_tops[i + 1] * _tops[i + 1] + 2.0 * EASY * (_long[i + 1] - _long[i])))
