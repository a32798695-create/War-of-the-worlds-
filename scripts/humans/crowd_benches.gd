class_name CrowdBenches
extends CrowdStalls
## Sitting down, sitting for a while and getting up again. A bench has two places; its spot is its middle, and
## it faces -Z. To the bench of a picnic table one comes from behind, because the table stands before it.

## Marks in `legs`: on the way to the front of a seat, and turning round there.
const TO_SEAT := -10
const TURNING := -11
## Where the two places are, seen from the middle of the bench, and where one stands before sitting down.
const SEAT := Vector3(0.36, 0.0, 0.06)
const BEFORE := Vector3(0.36, 0.0, -0.42)
const BEHIND := Vector3(0.36, 0.0, 0.52)
## Nobody walks farther for a rest.
const FAR := 150.0


## Whoever wants to do something else than sit gets up first and takes a step forward.
func rises(i: int, wants_to_stay: bool) -> bool:
	if mode[i] != Mode.SIT:
		return false
	if wants_to_stay and rng.randf() < 0.6:
		wake_in(i, rng.randf_range(15.0, 45.0))
		return true
	var out := Vector3.BACK if goal[i] >= 0 and places[home[i]].spots[goal[i]].kind == &"table" else Vector3.FORWARD
	var front := where(i) + out.rotated(Vector3.UP, yaw_of(i)) * 0.6
	front.y = Game.world.get_floor_height(front.x, front.z)
	_release_spot(i)
	mode[i] = Mode.STAND
	wake_in(i, go(i, front, 1.1, gait[i]))
	return true


func _find_bench(i: int) -> bool:
	var here := places[home[i]]
	var from := where(i)
	var best := -1
	var nearest := FAR * FAR
	for spot in here.benches:
		var d := here.spots[spot].position.distance_squared_to(from)
		if d < nearest and here.spot_used[spot] < mini(here.spots[spot].capacity, 2) and here.spot_node[spot] >= 0:
			nearest = d
			best = spot
	if best < 0:
		return false
	here.book(best, 1)
	plan[i] = Plan.SIT
	goal[i] = best
	legs[i] = 0
	var bench := here.spots[best]
	_set_path(i, bench.position + Vector3(0.0, 0.0, 0.9 if bench.kind == &"table" else -0.8).rotated(Vector3.UP, bench.yaw))
	return true


## Arrived at the bench: to the free seat, round, and down.
func _sit_down(i: int) -> void:
	var bench := places[home[i]].spots[goal[i]]
	var side := _side_of(i, bench)
	if legs[i] == TURNING:
		legs[i] = 0
		mode[i] = Mode.SIT
		stay(i, bench.yaw, clip_sit if clip_sit >= 0 else clip_idle[0], rng.randf_range(0.9, 1.1))
		# Back onto the seat while the knees bend.
		var seat := _beside(bench, SEAT, side)
		var k := i * REC
		record[k + X1] = seat.x
		record[k + X1 + 1] = seat.y
		record[k + X1 + 2] = seat.z
		record[k + SPAN] = 0.4
		wake_in(i, rng.randf_range(18.0, 50.0))
	elif legs[i] == TO_SEAT:
		legs[i] = TURNING
		stay(i, bench.yaw, clip_idle[i % clip_idle.size()])
		wake_in(i, 0.6)
	else:
		legs[i] = TO_SEAT
		wake_in(i, go(i, _beside(bench, BEHIND if bench.kind == &"table" else BEFORE, side), 0.9, gait[i]))


static func _beside(bench: SocialSpot, place: Vector3, side: float) -> Vector3:
	var at := bench.position + Vector3(place.x * side, 0.0, place.z).rotated(Vector3.UP, bench.yaw)
	at.y = Game.world.get_floor_height(bench.position.x, bench.position.z)
	return at


## 1 or -1: the half of the bench that is free, or the nearer one.
func _side_of(i: int, bench: SocialSpot) -> float:
	var along := Vector3.RIGHT.rotated(Vector3.UP, bench.yaw)
	for other in people_in(bench.position, 1.6):
		if other != i and home[other] == home[i] and goal[other] == goal[i] and (mode[other] == Mode.SIT or legs[other] <= TO_SEAT):
			return -1.0 if (target_of(other) - bench.position).dot(along) > 0.0 else 1.0
	return 1.0 if (where(i) - bench.position).dot(along) > 0.0 else -1.0
