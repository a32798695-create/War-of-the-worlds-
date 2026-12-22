class_name CrowdFear
extends CrowdDaily
## What frightens people and what they do about it: run from the nearest machine along the ways, hide in a
## house, and once it is clear that the valley is lost walk out over the roads to an evacuation site.

signal left_valley(person: int, site: SiteInfo)

enum Temper { STEADY, FROZEN, HELPER, LEADER, FAST, SLOW, CURIOUS }

## Per person 0..1, and what kind of person it is.
var fear := PackedFloat32Array()
var temper := PackedByteArray()
var clip_run := PackedInt32Array()
var clip_jog := -1
var clip_cower := -1
var clip_look_up := -1
## Machines now, as x, z pairs; filled a few times a second.
var threats := PackedVector3Array()
## Where fear is in the air: coarse cells, 0..1, fades by itself.
var dread := PackedFloat32Array()
## 0 calm, 1 everybody has seen enough and leaves.
var exodus := false


func setup_fear(cast: CivCast) -> void:
	fear.resize(count)
	temper.resize(count)
	dread.resize(COARSE_SIDE * COARSE_SIDE)
	for clip_name: StringName in [&"run", &"run_b", &"run_back"]:
		if cast.clip(clip_name) >= 0:
			clip_run.append(cast.clip(clip_name))
	clip_jog = cast.clip(&"jog")
	clip_cower = cast.clip(&"cower")
	clip_look_up = cast.clip(&"look_up")


static func coarse_at(x: float, z: float) -> int:
	return clampi(int((x - ORIGIN) / (CELL * COARSE)), 0, COARSE_SIDE - 1) * COARSE_SIDE + clampi(int((z - ORIGIN) / (CELL * COARSE)), 0, COARSE_SIDE - 1)


## Fear fades: called about once a second.
func fade_dread(seconds: float) -> void:
	for c in dread.size():
		if dread[c] > 0.0:
			dread[c] = maxf(dread[c] - seconds * 0.05, 0.0)


func decide(i: int) -> void:
	var at := where(i)
	var threat := nearest_threat(at)
	if threat != Vector3.INF or fear[i] > 0.0 or exodus:
		_feel(i, at, threat)
	if mode[i] == Mode.LEAVE:
		_leave_on(i, at, threat)
	elif fear[i] > 0.45 and mode[i] != Mode.INSIDE:
		_run_away(i, at, threat)
	elif mode[i] == Mode.FLEE or mode[i] == Mode.COWER or mode[i] == Mode.HIDE:
		_calm_again(i)
	elif exodus and mode[i] != Mode.INSIDE:
		_start_leaving(i)
	elif exodus and rng.randf() < 0.5:
		_leave_house(i)
		_start_leaving(i)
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
	var level := dread[cell] * 0.75
	if threat != Vector3.INF:
		var d := Vector2(threat.x - at.x, threat.z - at.z).length()
		level = maxf(level, 1.0 - smoothstep(tuning.danger, tuning.sight, d))
	if level > fear[i]:
		fear[i] = lerpf(fear[i], level, 0.6)
	else:
		fear[i] = maxf(fear[i] - tuning.calm_down * 2.0, 0.0)
	if fear[i] > dread[cell]:
		dread[cell] = lerpf(dread[cell], fear[i], 0.12)


## Everybody within the circle hears or sees something bad. They decide at once, not all in the same moment.
func alarm(at: Vector3, radius: float, level: float) -> void:
	for i in people_in(at, radius):
		if mode[i] == Mode.GONE:
			continue
		var d := where(i).distance_to(at) / maxf(radius, 1.0)
		var felt := level * (1.0 - 0.6 * d * d)
		if felt > fear[i]:
			fear[i] = felt
			if mode[i] != Mode.INSIDE:
				wake_in(i, 0.1 + rng.randf() * 0.7 + d * 0.5)
	dread[coarse_at(at.x, at.z)] = maxf(dread[coarse_at(at.x, at.z)], level * 0.8)


func _run_away(i: int, at: Vector3, threat: Vector3) -> void:
	if mode[i] != Mode.FLEE:
		_release_spot(i)
		mode[i] = Mode.FLEE
		node[i] = -1
		before[i] = -1
	var hard := fear[i]
	if temper[i] == Temper.FROZEN and rng.randf() < 0.4:
		stay(i, _facing(at, threat) if threat != Vector3.INF else yaw_of(i), clip_cower if clip_cower >= 0 else clip_idle[0], 1.0)
		mode[i] = Mode.COWER
		wake_in(i, rng.randf_range(1.0, 3.0))
		return
	var graph := places[home[i]].graph
	if graph.points.is_empty():
		_run_over_land(i, at, threat)
		return
	if node[i] < 0:
		node[i] = graph.nearest_point(at)
	var here := graph.points[node[i]]
	if Vector2(here.x - at.x, here.z - at.z).length_squared() < 9.0:
		var next := graph.neighbors(node[i])
		var best := node[i]
		var value := -INF
		for n in next:
			var p := graph.points[n]
			var score := rng.randf_range(0.0, 7.0) - (6.0 if n == before[i] else 0.0)
			if threat != Vector3.INF:
				score += Vector2(p.x - threat.x, p.z - threat.z).length() - Vector2(here.x - threat.x, here.z - threat.z).length()
			if score > value:
				value = score
				best = n
		before[i] = node[i]
		node[i] = best
		# A door close by is worth it when the machine is not on top of it.
		if rng.randf() < 0.06 and hard < 0.85 and places[home[i]].doors.size() > 0:
			_go_home(i)
			return
	var speed := (2.6 + 2.2 * hard) * (0.8 if temper[i] == Temper.SLOW else (1.15 if temper[i] == Temper.FAST else 1.0)) * clampf(pace[i] / 1.3, 0.75, 1.15)
	walk_to(i, at, graph.points[node[i]], true, speed, run_clip(i, speed))


func run_clip(i: int, speed: float) -> int:
	if speed < 3.0 or clip_run.is_empty():
		return clip_jog if clip_jog >= 0 else gait[i]
	return clip_run[i % clip_run.size()]


## Away from the ways: straight away from the threat, round walls and water.
func _run_over_land(i: int, at: Vector3, threat: Vector3) -> void:
	var away := Vector3(sin(i * 2.4), 0.0, cos(i * 2.4)) if threat == Vector3.INF else (at - threat) * Vector3(1.0, 0.0, 1.0)
	away = away.normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
	for n in 5:
		var to := at + away * 8.0
		if is_free(to):
			walk_to(i, at, to, false, 3.4 + fear[i], run_clip(i, 3.6))
			return
		away = away.rotated(Vector3.UP, 0.9 if i % 2 else -0.9)
	stay(i, yaw_of(i), clip_idle[0], 1.0)
	wake_in(i, 1.0)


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


func _facing(at: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - at.x), -(to.z - at.z))


func _calm_again(i: int) -> void:
	node[i] = -1
	if exodus:
		_start_leaving(i)
	else:
		mode[i] = Mode.STAND
		make_plan(i)


# -- leaving --------------------------------------------------------------------------------

func _start_leaving(i: int) -> void:
	_release_spot(i)
	var here := places[home[i]]
	here.find_exit()
	if here.exit_site == null:
		mode[i] = Mode.STAND
		super.decide(i)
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
	# Do not walk into a machine: wait, or run back from it.
	if threat != Vector3.INF and fear[i] > 0.6:
		var ahead := way[k]
		var nearer := Vector2(ahead.x - threat.x, ahead.z - threat.z).length() < Vector2(at.x - threat.x, at.z - threat.z).length()
		if nearer:
			_run_over_land(i, at, threat)
			return
	var speed := pace[i] * 1.15 + fear[i] * 2.4
	var clip := gait[i] if speed < 2.1 else run_clip(i, speed)
	walk_to(i, at, way[k], true, speed, clip)


## Somebody shouted to come along.
func call_out(i: int) -> void:
	fear[i] = maxf(fear[i], 0.3)
	_start_leaving(i)
