class_name CrowdFear
extends CrowdStorm
## What frightens people and what they do about it: run from the nearest machine along the ways, hide behind a
## door, freeze, help somebody up, follow whoever seems to know the way; and once it is clear that a place is
## lost, walk out over the roads to an evacuation site.

signal left_valley(person: int, site: SiteInfo)

enum Temper { STEADY, FROZEN, HELPER, LEADER, FAST, SLOW, CURIOUS }

## A door is worth running to up to this far.
const DOOR_REACH := 28.0

## Per person 0..1.
var fear := PackedFloat32Array()
## What somebody runs from, and how far away they feel safe again.
var scare := PackedVector3Array()
var safe := PackedFloat32Array()
var clip_run := PackedInt32Array()
var clip_cower := -1
var clip_run_back := -1
## Machines now; filled a few times a second.
var threats := PackedVector3Array()
## Where fear is in the air: coarse cells, 0..1, fades by itself.
var dread := PackedFloat32Array()
## When the people of a settlement give it up, seconds on the crowd's clock; INF: not yet.
var given_up := PackedFloat64Array()


func setup_fear(cast: CivCast) -> void:
	fear.resize(count)
	scare.resize(count)
	scare.fill(Vector3.INF)
	safe.resize(count)
	dread.resize(COARSE_SIDE * COARSE_SIDE)
	given_up.resize(places.size())
	given_up.fill(INF)
	for clip_name: StringName in [&"run", &"run_b"]:
		if cast.clip(clip_name) >= 0:
			clip_run.append(cast.clip(clip_name))
	clip_cower = cast.clip(&"cower")
	clip_run_back = cast.clip(&"run_back")


static func coarse_at(x: float, z: float) -> int:
	return clampi(int((x - ORIGIN) / (CELL * COARSE)), 0, COARSE_SIDE - 1) * COARSE_SIDE + clampi(int((z - ORIGIN) / (CELL * COARSE)), 0, COARSE_SIDE - 1)


## Fear in the air fades: called about once a second. A machine in the valley makes one settlement after the
## other give up, the near ones first; far away the news needs time.
func pass_second(seconds: float) -> void:
	for c in dread.size():
		if dread[c] > 0.0:
			dread[c] = maxf(dread[c] - seconds * 0.05, 0.0)
	if threats.is_empty():
		return
	for p in places.size():
		if given_up[p] == INF:
			var middle := places[p].info.center
			var nearest := INF
			for t in threats:
				nearest = minf(nearest, Vector2(t.x - middle.x, t.z - middle.z).length() - places[p].info.radius)
			given_up[p] = now + 12.0 + maxf(nearest, 0.0) / 14.0 + rng.randf_range(0.0, 45.0)


func gives_up(i: int) -> bool:
	return now > given_up[home[i]]


func decide(i: int) -> void:
	var at := where(i)
	var threat := nearest_threat(at)
	_feel(i, at, threat)
	if threat != Vector3.INF and mode[i] != Mode.INSIDE:
		scare[i] = threat
		safe[i] = tuning.sight * 0.8
	match mode[i]:
		Mode.INSIDE:
			_wait_inside(i, at, threat)
		Mode.LEAVE:
			_leave_on(i, at, threat)
		Mode.FLEE:
			if _is_safe(i, at):
				_calm_again(i)
			else:
				_run_on(i, at)
		Mode.COWER, Mode.HIDE, Mode.FALL:
			if fear[i] > 0.45 and rng.randf() < 0.75:
				_start_running(i, at)
			elif fear[i] > 0.3:
				wake_in(i, rng.randf_range(1.5, 4.0))
			else:
				_calm_again(i)
		_:
			if fear[i] > 0.45:
				_first_fright(i, at)
			elif gives_up(i) and rng.randf() < 0.45:
				start_leaving(i)
			else:
				super.decide(i)


func nearest_threat(at: Vector3) -> Vector3:
	var best := Vector3.INF
	var nearest := tuning.sight * tuning.sight
	for t in threats:
		var d := Vector2(t.x - at.x, t.z - at.z).length_squared()
		if d < nearest:
			nearest = d
			best = t
	return best


func _feel(i: int, at: Vector3, threat: Vector3) -> void:
	var cell := coarse_at(at.x, at.z)
	var level := dread[cell] * 0.7
	if threat != Vector3.INF:
		var d := Vector2(threat.x - at.x, threat.z - at.z).length()
		level = maxf(level, 1.0 - 0.75 * smoothstep(tuning.danger, tuning.sight, d))
	if level > fear[i]:
		fear[i] = lerpf(fear[i], level, 0.6)
	else:
		fear[i] = maxf(fear[i] - tuning.calm_down * 2.0, 0.0)
	if fear[i] > dread[cell] + 0.05:
		dread[cell] = lerpf(dread[cell], fear[i], 0.10)


## Everybody within the circle hears or sees something bad. They decide soon, not all in the same moment.
func alarm(at: Vector3, radius: float, level: float) -> void:
	for i in people_in(at, radius):
		if mode[i] == Mode.GONE:
			continue
		var d := where(i).distance_to(at) / maxf(radius, 1.0)
		var felt := level * (1.0 - 0.6 * d * d)
		if felt > fear[i]:
			fear[i] = felt
			scare[i] = at
			safe[i] = radius * rng.randf_range(0.8, 1.3)
			if mode[i] != Mode.INSIDE:
				wake_in(i, 0.1 + rng.randf() * 0.7 + d * 0.5)
	var cell := coarse_at(at.x, at.z)
	dread[cell] = maxf(dread[cell], level * 0.8)


# -- running --------------------------------------------------------------------------------

## The first moment: some freeze, some duck, most run at once.
func _first_fright(i: int, at: Vector3) -> void:
	_release_spot(i)
	node[i] = -1
	before[i] = -1
	var dice := rng.randf()
	if temper[i] == Temper.FROZEN and dice < 0.7:
		mode[i] = Mode.COWER
		var stare := dice < 0.4
		stay(i, _facing(at, scare[i]) if scare[i] != Vector3.INF else yaw_of(i), clip_idle[0] if stare else clip_cower)
		wake_in(i, rng.randf_range(1.5, 5.0))
	elif dice < 0.25:
		mode[i] = Mode.HIDE
		stay(i, yaw_of(i), clip_flinch)
		wake_in(i, clip_seconds[clip_flinch] * 0.8)
	else:
		_start_running(i, at)


func _start_running(i: int, at: Vector3) -> void:
	mode[i] = Mode.FLEE
	node[i] = -1
	before[i] = -1
	path[i] = PackedVector3Array()
	_run_on(i, at)


func _away_from(i: int, from: Vector3, speed: float, until: float) -> void:
	scare[i] = from
	safe[i] = until
	fear[i] = maxf(fear[i], clampf((speed - 2.4) / 2.2, 0.35, 0.8))
	_start_running(i, where(i))


func _is_safe(i: int, at: Vector3) -> bool:
	if scare[i] == Vector3.INF:
		return fear[i] < 0.4
	return Vector2(at.x - scare[i].x, at.z - scare[i].z).length() > safe[i]


func _run_on(i: int, at: Vector3) -> void:
	var from := scare[i]
	var hard := fear[i]
	# A door close by is worth it when the machine is not on top of it.
	if rng.randf() < 0.12 and inside_count < int(count * tuning.hiding) and (from == Vector3.INF or at.distance_squared_to(from) > 45.0 * 45.0) and _run_inside(i, at):
		return
	var graph := places[home[i]].graph
	if graph.points.is_empty():
		_run_over_land(i, at, from)
		return
	if node[i] < 0:
		node[i] = graph.nearest_point(at)
		if at.distance_squared_to(graph.points[node[i]]) > 45.0 * 45.0:
			node[i] = -1
			_run_over_land(i, at, from)
			return
	var here := graph.points[node[i]]
	if Vector2(here.x - at.x, here.z - at.z).length_squared() < 10.0 or before[i] < 0 and _is_towards(at, here, from):
		var leader := _leader_near(i, at)
		var best := node[i]
		var value := -INF
		for n in graph.neighbors(node[i]):
			var p := graph.points[n]
			var score := rng.randf_range(0.0, 7.0) - (7.0 if n == before[i] else 0.0) + (6.0 if leader >= 0 and node[leader] == n else 0.0)
			if from != Vector3.INF:
				score += Vector2(p.x - from.x, p.z - from.z).length() - Vector2(here.x - from.x, here.z - from.z).length()
			if score > value:
				value = score
				best = n
		before[i] = node[i]
		node[i] = best
	var pace_now := (2.7 + 2.0 * hard) * (0.78 if temper[i] == Temper.SLOW else (1.14 if temper[i] == Temper.FAST else 1.0)) * clampf(pace[i] / 1.3, 0.75, 1.12)
	walk_to(i, at, graph.points[node[i]], true, pace_now, run_clip(i, pace_now))


## Would the way to `to` lead towards what somebody runs from?
static func _is_towards(at: Vector3, to: Vector3, from: Vector3) -> bool:
	return from != Vector3.INF and Vector2(to.x - at.x, to.z - at.z).dot(Vector2(from.x - at.x, from.z - at.z)) > 0.0


func _leader_near(i: int, at: Vector3) -> int:
	if temper[i] == Temper.LEADER or i % 2 == 0:
		return -1
	for other in people_in(at, 9.0):
		if temper[other] == Temper.LEADER and mode[other] == Mode.FLEE and node[other] >= 0 and home[other] == home[i]:
			return other
	return -1


func run_clip(i: int, speed: float) -> int:
	if speed < 3.0 or clip_run.is_empty():
		return clip_jog if clip_jog >= 0 else gait[i]
	if clip_run_back >= 0 and rng.randf() < 0.14:
		return clip_run_back
	return clip_run[i % clip_run.size()]


## Into the nearest house, if there is one close enough. Also people from elsewhere may come in.
func _run_inside(i: int, at: Vector3) -> bool:
	var door := places[home[i]].door_near(at, DOOR_REACH)
	if door < 0:
		return false
	plan[i] = Plan.HOME
	goal[i] = door
	var to := places[home[i]].doors[door]
	if Vector2(to.x - at.x, to.z - at.z).length_squared() < 2.5:
		_go_inside(i, door)
		wake_in(i, rng.randf_range(20.0, 48.0))
	else:
		mode[i] = Mode.FLEE
		walk_to(i, at, to, false, 3.6, run_clip(i, 3.6))
	return true


## Away from the ways: straight away from the threat, round walls and water.
func _run_over_land(i: int, at: Vector3, threat: Vector3) -> void:
	var away := Vector3(sin(i * 2.4), 0.0, cos(i * 2.4)) if threat == Vector3.INF else (at - threat) * Vector3(1.0, 0.0, 1.0)
	away = away.normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
	for n in 6:
		var to := at + away * 8.0
		if is_free(to) and is_free(at + away * 4.0):
			walk_to(i, at, to, false, 3.2 + fear[i], run_clip(i, 3.6))
			return
		away = away.rotated(Vector3.UP, 1.0 if i % 2 else -1.0)
	stay(i, yaw_of(i), clip_cower)
	wake_in(i, 1.5)


## Nobody walks into water or through walls.
static func is_free(at: Vector3) -> bool:
	if Game.world.get_water_depth(at.x, at.z) > 0.4:
		return false
	var walls := Game.world.get_blockers(at, 1.5)
	for k in range(0, walls.size(), 6):
		var dx := at.x - walls[k]
		var dz := at.z - walls[k + 1]
		var c := cos(walls[k + 4])
		var s := sin(walls[k + 4])
		if absf(dx * c - dz * s) < walls[k + 2] + 0.35 and absf(dx * s + dz * c) < walls[k + 3] + 0.35:
			return false
	return true


static func _facing(at: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - at.x), -(to.z - at.z))


func _calm_again(i: int) -> void:
	node[i] = -1
	goal[i] = -1
	if gives_up(i):
		start_leaving(i)
	elif scare[i] != Vector3.INF:
		# Out of breath, looking back at it.
		var to := scare[i] - where(i)
		scare[i] = Vector3.INF
		fear[i] = minf(fear[i], 0.4)
		watch(i, to, clip_idle[i % clip_idle.size()])
	else:
		mode[i] = Mode.STAND
		make_plan(i)


## Behind a door: listen, and go on once nothing is heard any more.
func _wait_inside(i: int, at: Vector3, threat: Vector3) -> void:
	if threat != Vector3.INF and fear[i] > 0.35:
		var d := Vector2(at.x - threat.x, at.z - threat.z).length()
		# The house shakes when it walks past: some cannot bear it. When it is farther off, some use the moment.
		if d < 55.0 and rng.randf() < 0.3 or d > 130.0 and rng.randf() < 0.4:
			_leave_house(i)
			_release_spot(i)
			_start_running(i, at)
		else:
			wake_in(i, rng.randf_range(5.0, 18.0))
	elif gives_up(i):
		if rng.randf() < 0.5:
			_leave_house(i)
			start_leaving(i)
		else:
			wake_in(i, rng.randf_range(4.0, 25.0))
	else:
		super.decide(i)


# -- leaving --------------------------------------------------------------------------------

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
		left_valley.emit(i, places[home[i]].exit_site)
		return
	# Never into a machine: get away from it first, or wait until it has passed.
	if threat != Vector3.INF:
		var ahead := way[mini(k + 3, way.size() - 1)]
		var d := Vector2(at.x - threat.x, at.z - threat.z).length()
		if d < tuning.danger * 1.3:
			_run_over_land(i, at, threat)
			return
		if Vector2(ahead.x - threat.x, ahead.z - threat.z).length() < tuning.danger * 1.6:
			stay(i, _facing(at, threat), clip_cower if i % 3 == 0 else clip_idle[i % clip_idle.size()])
			wake_in(i, rng.randf_range(2.0, 6.0))
			return
	# People who walk together keep the pace of the slower one ahead.
	var speed := pace[i] * 1.12
	for other in people_in(at, 6.0):
		if other < i and mode[other] == Mode.LEAVE and home[other] == home[i]:
			speed = pace[other] * 1.12
			break
	speed += maxf(fear[i] - 0.15, 0.0) * 2.6
	walk_to(i, at, way[k], true, speed, gait[i] if speed < 2.1 else run_clip(i, speed))


## Somebody shouted to come along.
func call_out(i: int) -> void:
	fear[i] = maxf(fear[i], 0.3)
	start_leaving(i)
