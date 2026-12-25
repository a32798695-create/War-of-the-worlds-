class_name CrowdCatchUp
extends RefCounted
## A chapter that begins in the middle of it. The valley always wakes to an ordinary afternoon; this
## brings everybody near the machine to where they would be by now, had they seen the ground open:
## behind a door, far down the street, or still rooted to the spot.

## So far round the machine nobody walks about any more once it stands, metres, and so far people run.
const CLEAR := 105.0
const REACH := 640.0
## Those who had to leave the empty circle come out so much farther away.
const BEYOND := 210.0
## Share of them that has found a door, and that could not get away at all.
const HOUSED := 0.45
const ROOTED := 0.05

var _crowd: CrowdFear
var _from: Vector3
var _clear := 0.0
## Points of the ways and doors just outside the empty circle, per settlement.
var _ways: Dictionary[int, PackedInt32Array] = {}
var _doors: Dictionary[int, PackedInt32Array] = {}


## share: how far it has come out of the ground, 1 when it stands.
func _init(crowd: CrowdFear, from: Vector3, share: float) -> void:
	_crowd = crowd
	_from = from
	_clear = lerpf(30.0, CLEAR, share)
	var reach := lerpf(40.0, REACH, share)
	for i in crowd.people_in(from, reach):
		if crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		if _away(crowd.where(i)) < _clear and crowd.rng.randf() > ROOTED:
			_bring_out(i)
		if crowd.mode[i] > CrowdState.Mode.INSIDE:
			crowd.frighten(i, from, 0.5 + 0.35 * crowd.rng.randf(), (90.0 + 460.0 * share) * crowd.rng.randf_range(0.8, 1.2))


func _bring_out(i: int) -> void:
	var crowd := _crowd
	var rng := crowd.rng
	var home := crowd.home[i]
	var here := crowd.places[home]
	if not _ways.has(home):
		_look_round(home)
	var doors := _doors[home]
	if not doors.is_empty() and rng.randf() < HOUSED and crowd.inside_count < int(crowd.count * crowd.tuning.hiding):
		crowd.shut_in(i, doors[rng.randi() % doors.size()])
		return
	var ways := _ways[home]
	if ways.is_empty():
		return
	# Out on their own side of it, as far as a few tries tell.
	var side := (crowd.where(i) - _from) * Vector3(1.0, 0.0, 1.0)
	var best := -1
	var fits := -INF
	for n in 5:
		var p := ways[rng.randi() % ways.size()]
		var fit := side.normalized().dot((here.graph.points[p] - _from).normalized())
		if fit > fits:
			fits = fit
			best = p
	var out := here.graph.points[best] - _from
	crowd.put_down(i, here.graph.points[best] + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2)), atan2(-out.x, -out.z))


func _look_round(home: int) -> void:
	var here := _crowd.places[home]
	var ways := PackedInt32Array()
	for p in here.graph.points.size():
		if _is_outside(here.graph.points[p]):
			ways.append(p)
	var doors := PackedInt32Array()
	for d in here.doors.size():
		if _is_outside(here.doors[d]):
			doors.append(d)
	_ways[home] = ways
	_doors[home] = doors


func _is_outside(at: Vector3) -> bool:
	var far := _away(at)
	return far > _clear and far < _clear + BEYOND


func _away(at: Vector3) -> float:
	return Vector2(at.x - _from.x, at.z - _from.z).length()
