class_name CrowdTraffic
extends RefCounted
## People and cars: nobody is ever run over. Whoever stands in the way of a car jumps aside in
## time, and whoever sat in one that has been left by the road steps out of it.

## They look up so many seconds before the car is there.
const AHEAD := 2.4
## A person's half width and a little more.
const BODY := 0.45
## m/s: a quick step aside, and a leap.
const SPEED := Vector2(2.6, 6.2)
## Someone who gets out of a car comes from a settlement within this distance when there is one.
const NEAR := 700.0

var _crowd: CrowdFear


func _init(crowd: CrowdFear) -> void:
	_crowd = crowd


## Returns how many are in the way at this moment.
func make_way(from: Vector3, to: Vector3, width: float, seconds: float) -> int:
	var line := Vector2(to.x - from.x, to.z - from.z)
	var length := line.length()
	if length < 0.5:
		return 0
	line /= length
	var right := Vector2(-line.y, line.x)
	var reach := width + BODY
	var in_way := 0
	for i in _crowd.people_in((from + to) * 0.5, length * 0.5 + reach):
		if _crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		var at := _crowd.where(i)
		var along := Vector2(at.x - from.x, at.z - from.z).dot(line)
		var beside := Vector2(at.x - from.x, at.z - from.z).dot(right)
		if along < -1.0 or along > length or absf(beside) >= reach or absf(at.y - from.y) > 4.0:
			continue
		in_way += 1
		var left := seconds * maxf(along, 0.0) / length
		if left > AHEAD:
			continue
		# Already on the way out, and fast enough.
		var goal := _crowd.target_of(i)
		var ends := Vector2(goal.x - from.x, goal.z - from.z).dot(right)
		if absf(ends) >= reach and signf(ends) == signf(beside) and _crowd.left_of(i) < left:
			continue
		_jump(i, at, right, beside, reach + 0.5, left, from)
	return in_way


func _jump(i: int, at: Vector3, right: Vector2, beside: float, clear: float, left: float, from: Vector3) -> void:
	var side := signf(beside) if absf(beside) > 0.05 else (1.0 if i % 2 == 0 else -1.0)
	for way: float in [side * clear - beside, -side * clear - beside, side * (clear + 1.6) - beside]:
		var to := Vector3(at.x + right.x * way, at.y, at.z + right.y * way)
		if not CrowdFear.is_free(to):
			continue
		to.y = Game.world.get_floor_height(to.x, to.z) if absf(Game.world.get_height(to.x, to.z) - at.y) > 1.0 else Game.world.get_height(to.x, to.z)
		var speed := clampf(absf(way) / maxf(left * 0.7, 0.1), SPEED.x, SPEED.y)
		if _crowd.mode[i] != CrowdState.Mode.LEAVE and _crowd.mode[i] != CrowdState.Mode.FLEE:
			_crowd.startle(i, from, 3.0)
		_crowd.wake_in(i, _crowd.go(i, to, speed, _crowd.run_clip(i, speed)) + 0.05)
		return


## Somebody who was indoors anywhere near stands here now. Returns who, or -1.
func step_out(at: Vector3, yaw: float, fright: float) -> int:
	var best := -1
	var nearest := INF
	var first := _crowd.rng.randi() % maxi(_crowd.count, 1)
	for n in _crowd.count:
		var i := (first + n) % _crowd.count
		if _crowd.mode[i] != CrowdState.Mode.INSIDE:
			continue
		var far := _crowd.places[_crowd.home[i]].info.center.distance_squared_to(at)
		if far < nearest:
			nearest = far
			best = i
			if far < NEAR * NEAR:
				break
	if best < 0:
		return -1
	_crowd.put_down(best, at, yaw)
	if fright > 0.4:
		_crowd.fear[best] = maxf(_crowd.fear[best], fright)
		_crowd.wake_in(best, 0.05)
	return best
