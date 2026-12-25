class_name MachineWay
extends RefCounted
## Where the player's machine can go. It walks through streams, over fences and houses; deep water,
## cliffs, whatever is taller than the bell hangs and the rim of the valley it goes round, along
## the side that is closest to where the player wants to go, or stops in front of it.

enum Stop { NONE, TALL, DEEP, STEEP, EDGE }

## Free room between the middle of the machine and something tall, metres.
const ROOM := 13.0
## Roofs higher over the ground than this do not fit under the bell.
const TALL := 13.5
const DEEPEST := 6.5
const STEEPEST := 0.85
## The machine turns back this far from the edge of the map.
const BORDER := 120.0
## How far ahead it looks, metres.
const PROBES: PackedFloat32Array = [7.0, 15.0, 24.0, 34.0, 46.0, 60.0]
## Other directions it tries, in this order, radians to the side.
const TURNS: PackedFloat32Array = [0.28, -0.28, 0.56, -0.56, 0.88, -0.88, 1.2, -1.2]
const EVERY := 0.2

## What it stands in front of when it cannot go on, or NONE.
var stopped_by := Stop.NONE

var _tall := PackedFloat32Array()
var _tall_of := Vector2.INF
var _due := 0.0
var _side := 1.0
## The answer of the last look: how far to turn aside, and how much of the speed is left.
var _turn := 0.0
var _most := INF


## The velocity to ask for instead of `wanted`, from a machine whose middle is at `at`.
func round_things(at: Vector2, wanted: Vector2, brakes: float, footing: HarrowFooting, dt: float) -> Vector2:
	var speed := wanted.length()
	if speed < 0.1:
		stopped_by = Stop.NONE
		_turn = 0.0
		_due = 0.0
		return wanted
	_due -= dt
	if _due <= 0.0:
		_due = EVERY
		_look(at, wanted / speed, speed, brakes, footing)
	return wanted.rotated(_turn) / speed * minf(speed * cos(_turn * 0.8), _most)


func _look(at: Vector2, way: Vector2, speed: float, brakes: float, footing: HarrowFooting) -> void:
	_gather(at, footing)
	var need := speed * speed / (2.0 * brakes) + 9.0
	stopped_by = Stop.NONE
	var straight := _free(at, way)
	_turn = 0.0
	_most = INF
	if straight >= need:
		return
	var why := stopped_by
	var best := straight
	# Nothing leads round the edge of the valley: there it just stops.
	for turn in TURNS if why != Stop.EDGE else []:
		var free := _free(at, way.rotated(turn * _side))
		if free >= need * cos(turn * 0.8):
			_turn = turn * _side
			_side = signf(_turn)
			stopped_by = Stop.NONE
			return
		if free > best + 12.0:
			best = free
			_turn = turn * _side
	stopped_by = why
	_most = sqrt(2.0 * brakes * maxf(best - 5.0, 0.0))


## Metres one gets along a direction. Whoever stands in a bad place already may leave it, but
## not go deeper into it.
func _free(at: Vector2, way: Vector2) -> float:
	var inside := what_stops(at) != Stop.NONE
	var last := 0.0
	for far in PROBES:
		var there := at + way * far
		var why := what_stops(there)
		if why == Stop.NONE:
			inside = false
		elif not inside or far > 30.0 or _is_worse(why, at, there):
			stopped_by = why
			return last
		last = far
	return 1e6


## Whether the second of two bad places is worse than the first.
func _is_worse(why: Stop, first: Vector2, second: Vector2) -> bool:
	match why:
		Stop.EDGE:
			return maxf(absf(second.x), absf(second.y)) >= maxf(absf(first.x), absf(first.y))
		Stop.TALL:
			return _to_tall(second) <= _to_tall(first)
		Stop.DEEP:
			return Game.world.get_water_depth(second.x, second.y) > Game.world.get_water_depth(first.x, first.y)
	return false


## Metres to the nearest tall building around.
func _to_tall(at: Vector2) -> float:
	var nearest := INF
	for i in range(0, _tall.size(), 6):
		nearest = minf(nearest, HarrowFooting.distance_to_box(at.x, at.y, _tall, i))
	return nearest


## What keeps the middle of a machine away from a point, or NONE.
func what_stops(at: Vector2) -> Stop:
	var world := Game.world
	if maxf(absf(at.x), absf(at.y)) > world.get_half_extent() - BORDER:
		return Stop.EDGE
	if _to_tall(at) < ROOM:
		return Stop.TALL
	if world.get_water_depth(at.x, at.y) > DEEPEST:
		return Stop.DEEP
	const REACH := 11.0
	var slope := Vector2(world.get_height(at.x + REACH, at.y) - world.get_height(at.x - REACH, at.y), world.get_height(at.x, at.y + REACH) - world.get_height(at.x, at.y - REACH)) / (2.0 * REACH)
	return Stop.STEEP if slope.length() > STEEPEST else Stop.NONE


## The tall ones among the buildings around, looked up again after some way.
func _gather(at: Vector2, footing: HarrowFooting) -> void:
	if _tall_of.distance_squared_to(at) < 144.0:
		return
	_tall_of = at
	_tall.clear()
	var all := footing.get_blockers()
	for i in range(0, all.size(), 6):
		if all[i + 5] - Game.world.get_height(all[i], all[i + 1]) > TALL:
			_tall.append_array(all.slice(i, i + 6))
