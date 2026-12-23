class_name CrowdLeaving
extends CrowdTogether
## Walking out of the valley for good: along the roads to an evacuation site, in loose company, and in a wide
## circle round any machine that stands in the way.

signal left_valley(person: int, site: SiteInfo)

## How much faster than on a stroll people walk who leave for good.
const HASTE := 1.3
## Mark in `legs`: has found a place to stand at the meeting point.
const WAITING := -7
## Metres nearer to or farther from the machine to try when something stands in the way round it.
const ELSEWHERE: Array[float] = [0.0, 7.0, -7.0, 14.0, 0.0, 9.0]


func start_leaving(i: int) -> void:
	_release_spot(i)
	node[i] = -1
	var here := places[home[i]]
	here.find_exit()
	if here.exit_site == null:
		mode[i] = Mode.STAND
		_stroll(i, 6)
		return
	mode[i] = Mode.LEAVE
	var at := where(i)
	var join := here.exit_from(at)
	var way := here.graph.find_path(at, here.exit_road[join])
	way.append_array(here.exit_road.slice(join))
	path[i] = way
	path_at[i] = 0
	_leave_on(i, at, Vector3.INF)


func _leave_on(i: int, at: Vector3, threat: Vector3) -> void:
	var way := path[i]
	var k := path_at[i]
	while k < way.size() and Vector2(way[k].x - at.x, way[k].z - at.z).length_squared() < 9.0:
		k += 1
	path_at[i] = k
	if k >= way.size():
		_wait_for_ride(i, at, threat)
		return
	if threat != Vector3.INF and _mind_machine(i, at, threat):
		return
	k = path_at[i]
	# People who walk together keep the pace of the slower one ahead.
	var speed := pace[i] * HASTE
	for other in people_in(at, 6.0):
		if other < i and mode[other] == Mode.LEAVE and home[other] == home[i]:
			speed = pace[other] * HASTE
			break
	speed += maxf(fear[i] - 0.15, 0.0) * 2.6
	walk_to(i, at, way[k], true, speed, clip_brisk if speed < 2.3 else run_clip(i, speed))


## At the meeting point: as long as somebody looks on they stand together there, then they are on their way.
func _wait_for_ride(i: int, at: Vector3, threat: Vector3) -> void:
	if threat != Vector3.INF and Vector2(at.x - threat.x, at.z - threat.z).length() < tuning.danger:
		legs[i] = 0
		_run_over_land(i, at, threat)
		return
	if not is_seen(at, 110.0):
		left_valley.emit(i, places[home[i]].exit_site)
		return
	if legs[i] != WAITING:
		legs[i] = WAITING
		var angle := i * 2.399
		var stand := at + Vector3(sin(angle), 0.0, cos(angle)) * (2.0 + fmod(i * 1.37, 9.0))
		if is_free(stand) and is_free(at.lerp(stand, 0.5)):
			walk_to(i, at, stand, false, pace[i], gait[i])
			return
	var middle := places[home[i]].exit_site.position
	stay(i, _facing(at, middle) + rng.randf_range(-0.8, 0.8), clip_talk[i % clip_talk.size()] if rng.randf() < 0.3 else clip_idle[rng.randi() % clip_idle.size()])
	wake_in(i, rng.randf_range(3.0, 7.0))


## Never into a machine. Returns true when that decided the next step.
func _mind_machine(i: int, at: Vector3, threat: Vector3) -> bool:
	var way := path[i]
	var k := path_at[i]
	var away := Vector2(at.x - threat.x, at.z - threat.z)
	if away.length() < tuning.danger * 0.8:
		_run_over_land(i, at, threat)
		return true
	# Each keeps a distance of their own, or they would walk in single file.
	var wide := tuning.danger * 1.4 + (i % 9) * 7.0
	# From this point of the way on the machine is far enough.
	var clear := way.size()
	while clear > k and Vector2(way[clear - 1].x - threat.x, way[clear - 1].z - threat.z).length_squared() > wide * wide:
		clear -= 1
	if clear == k:
		return false
	if clear >= way.size():
		# It stands where they want to go: wait and watch.
		stay(i, _facing(at, threat), clip_cower if i % 3 == 0 else clip_idle[i % clip_idle.size()])
		wake_in(i, rng.randf_range(2.0, 6.0))
		return true
	var turn := away.angle_to(Vector2(way[clear].x - threat.x, way[clear].z - threat.z))
	if absf(turn) < 0.35:
		# Past it: straight back to the road.
		path_at[i] = clear
		return false
	var radius := clampf(away.length(), wide, wide * 1.5)
	var step := 9.0 / radius
	for n in 6:
		var angle := (step if n < 4 else -step) * signf(turn)
		var to := away.normalized().rotated(angle) * (radius + ELSEWHERE[n])
		var stand := Vector3(threat.x + to.x, at.y, threat.z + to.y)
		if is_free(stand) and is_free(at.lerp(stand, 0.5)):
			var speed := 2.3 + fear[i] * 1.6
			walk_to(i, at, stand, false, speed, run_clip(i, speed))
			return true
	_run_over_land(i, at, threat)
	return true
