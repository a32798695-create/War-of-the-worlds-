class_name CrowdDaily
extends CrowdState
## An ordinary afternoon: strolls, errands, benches, talks in a circle, work, and time indoors.

## LOOK and SELL: see CrowdStalls; SHELTER: see CrowdStorm.
enum Plan { STROLL, STAND, CHAT, SIT, HOME, WORK, WATCH, LOOK, SELL, SHELTER }

## Longest straight stretch; the ground between its ends is taken as even.
const STEP := 11.0
## Mark in `legs`: on the way through a door.
const THROUGH := -9
## Radians between two neighbours in a circle of talkers, by how many stand there already.
const ELBOW_ROOM: Array[float] = [0.0, 2.2, 1.45, 1.05, 0.95, 0.85]
## Streets near the player are busier: within so many metres hardly anybody stays in on a dry day.
const LIVELY_REACH := 170.0
## People this near to the camera walk past each other, not through each other: the distance they keep, the first
## seconds nobody can change any more, how long somebody is taken to walk on after the present stretch, and the
## steps aside they try. Their own side of the way comes first.
const PASSING_REACH := 48.0
const PASSING_GAP := 0.65
const PASSING_SOON := 0.5
const PASSING_ON := 2.5
const PASSING_ASIDE: Array[float] = [0.0, 0.5, -0.5, 0.95, -0.95, -1.4]
## Who joins others who stand and talk stops at the edge of their circle.
const CIRCLE := 1.45

var tuning: CrowdTuning
var places: Array[CrowdPlace] = []
## Leads people round houses and fences where the player can see it.
var guides: CrowdGuides
## Who can be seen at home; null while there are no houses one can enter.
var rooms: CrowdRooms
var rng := RandomNumberGenerator.new()
## Clip numbers by use.
var clip_idle := PackedInt32Array()
var clip_talk := PackedInt32Array()
var clip_listen := PackedInt32Array()
var clip_sit := -1
var clip_work := -1
var clip_brisk := -1

## Per person: walking pace in m/s, gait clip, side of the pavement, age.
var pace := PackedFloat32Array()
var gait := PackedInt32Array()
var lane := PackedFloat32Array()
var plan := PackedByteArray()
## Way ahead as points and how far along it; the point of the ways last passed.
var path: Array[PackedVector3Array] = []
var path_at := PackedInt32Array()
var node := PackedInt32Array()
var before := PackedInt32Array()
## Spot or door that the plan is about, and how many strolling legs are left.
var goal := PackedInt32Array()
var legs := PackedInt32Array()
## Who has the word at a spot, and until when: settlement * 4096 + spot -> [person, time].
var speakers: Dictionary[int, Vector2] = {}
var inside_count := 0
## Share of the people who are at home now, and how much faster than usual the others walk there. Rain and wind
## change both.
var indoors := 0.5
var homewards := 1.0


func setup_daily(cast: CivCast, numbers: CrowdTuning) -> void:
	tuning = numbers
	indoors = numbers.indoors
	pace.resize(count)
	lane.resize(count)
	gait.resize(count)
	plan.resize(count)
	path.resize(count)
	path_at.resize(count)
	node.resize(count)
	before.resize(count)
	goal.resize(count)
	legs.resize(count)
	goal.fill(-1)
	node.fill(-1)
	before.fill(-1)
	for clip_name: StringName in [&"idle", &"idle_b", &"look_around", &"arms_crossed", &"pockets"]:
		if cast.clip(clip_name) >= 0:
			clip_idle.append(cast.clip(clip_name))
	for clip_name: StringName in [&"talk", &"talk_b", &"talk_c"]:
		if cast.clip(clip_name) >= 0:
			clip_talk.append(cast.clip(clip_name))
	for clip_name: StringName in [&"listen", &"idle", &"idle_b"]:
		if cast.clip(clip_name) >= 0:
			clip_listen.append(cast.clip(clip_name))
	for clip in cast.clip_loops.size():
		clip_once[clip] = 1 - cast.clip_loops[clip]
	clip_sit = cast.clip(&"sit")
	clip_work = cast.clip(&"work")
	clip_brisk = cast.clip(&"walk_brisk")


## Give somebody a first place: at home, on a way or at a spot.
func settle(i: int) -> void:
	var here := places[home[i]]
	var ways := here.graph.points.size()
	# More people live and walk near the middle than at the edge.
	var middle := here.info.plaza if here.info.plaza != Vector3.ZERO else here.info.center
	var door := rng.randi_range(0, maxi(here.doors.size() - 1, 0))
	if here.doors.size() > 1:
		var other := rng.randi() % here.doors.size()
		if here.doors[other].distance_squared_to(middle) < here.doors[door].distance_squared_to(middle):
			door = other
	if ways == 0 or (here.doors.size() > 0 and rng.randf() < here.room * (indoors * 0.2 if _is_lively(here.doors[door]) else indoors)):
		_go_inside(i, door)
		wake_in(i, rng.randf_range(1.0, 50.0))
		return
	var at := rng.randi_range(0, ways - 1)
	var instead := rng.randi_range(0, ways - 1)
	if here.graph.points[instead].distance_squared_to(middle) < here.graph.points[at].distance_squared_to(middle):
		at = instead
	node[i] = at
	before[i] = -1
	place(i, here.graph.points[at] + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)), rng.randf_range(-PI, PI))
	play(i, clip_idle[i % clip_idle.size()], 1.0 / clip_seconds[clip_idle[i % clip_idle.size()]])
	record[i * REC + BLEND] = -10.0
	mode[i] = Mode.STAND
	make_plan(i)


## Put somebody in the open at a place, whatever they were doing.
func put_down(i: int, at: Vector3, yaw: float) -> void:
	if mode[i] == Mode.INSIDE:
		inside_count -= 1
	if room[i] == 1:
		rooms.forget(i)
	_release_spot(i)
	place(i, at, yaw)
	mode[i] = Mode.STAND
	node[i] = -1
	var clip := clip_idle[i % clip_idle.size()]
	play(i, clip, 1.0 / clip_seconds[clip])
	record[i * REC + BLEND] = now - 1.0
	wake_in(i, rng.randf_range(0.1, 3.0))


func decide(i: int) -> void:
	match mode[i]:
		Mode.INSIDE:
			# So many stay in that the streets look like an ordinary afternoon.
			var stays := 0.45 if _is_lively(where(i)) else 0.96
			if inside_count < int(count * indoors) and rng.randf() < stays:
				wake_in(i, rng.randf_range(15.0, 50.0))
			else:
				_leave_house(i)
		Mode.WALK:
			_walk_on(i)
		Mode.CHAT:
			_keep_talking(i)
		Mode.STAND, Mode.SIT, Mode.WORK, Mode.WATCH:
			_release_spot(i)
			make_plan(i)


# -- plans ----------------------------------------------------------------------------------

func make_plan(i: int) -> void:
	var here := places[home[i]]
	var empty := inside_count < int(count * indoors * 0.97)
	if here.doors.size() > 0 and rng.randf() < here.room * (0.04 if _is_lively(where(i)) else (0.45 if empty else 0.12)):
		_go_home(i)
		return
	if rng.randf() < here.rest and _find_bench(i):
		return
	if rng.randf() < here.draw and _find_sight(i):
		return
	var dice := rng.randf()
	if here.jobs.size() > 0 and dice < 0.6:
		_errand(i, here.jobs[rng.randi() % here.jobs.size()], Plan.WORK)
	elif dice < 0.36 or here.errands.is_empty():
		_stroll(i, rng.randi_range(5, 18))
	elif dice < 0.90:
		_meet(i)
	elif here.errands.size() > 0:
		var spot := here.errand_near(where(i), rng)
		_errand(i, spot, Plan.CHAT if here.spots[spot].capacity > 1 else Plan.STAND)
	else:
		_stroll(i, rng.randi_range(4, 10))


## On a dry day, and close enough to the player for it to matter.
func _is_lively(at: Vector3) -> bool:
	return homewards <= 1.0 and eye.distance_squared_to(at) < LIVELY_REACH * LIVELY_REACH


## Go and talk: join others close by, or begin a group and take somebody along who happens to pass.
func _meet(i: int) -> void:
	var here := places[home[i]]
	var from := where(i)
	var spot := here.meeting_near(from, 60.0)
	if spot < 0:
		_stroll(i, rng.randi_range(4, 10))
		return
	if here.spot_used[spot] == 0:
		var asked := 0
		for other in people_in(from, 30.0):
			if other == i or home[other] != home[i] or here.spot_used[spot] >= here.spots[spot].capacity - 1:
				continue
			if mode[other] == Mode.STAND or mode[other] == Mode.WALK and plan[other] == Plan.STROLL:
				_release_spot(other)
				node[other] = -1
				_errand(other, spot, Plan.CHAT)
				asked += 1
				if asked > i % 3:
					break
	_errand(i, spot, Plan.CHAT)


func _stroll(i: int, count_of_legs: int) -> void:
	plan[i] = Plan.STROLL
	legs[i] = count_of_legs
	goal[i] = -1
	path[i] = PackedVector3Array()
	mode[i] = Mode.WALK
	_walk_on(i)


func _errand(i: int, spot: int, what: Plan) -> void:
	var here := places[home[i]]
	if here.spot_used[spot] >= here.spots[spot].capacity or here.spot_node[spot] < 0:
		_stroll(i, rng.randi_range(3, 9))
		return
	here.book(spot, 1)
	plan[i] = what
	goal[i] = spot
	_set_path(i, here.spots[spot].position)


func _go_home(i: int) -> void:
	var here := places[home[i]]
	var from := where(i)
	var best := rng.randi() % here.doors.size()
	for n in 4:
		var other := rng.randi() % here.doors.size()
		if here.doors[other].distance_squared_to(from) < here.doors[best].distance_squared_to(from):
			best = other
	plan[i] = Plan.HOME
	goal[i] = best
	_set_path(i, here.doors[best])


func _set_path(i: int, to: Vector3) -> void:
	path[i] = places[home[i]].graph.find_path(where(i), to)
	path[i].append(to)
	path_at[i] = 0
	mode[i] = Mode.WALK
	_walk_on(i)


# -- walking --------------------------------------------------------------------------------

## The next stretch of a walk.
func _walk_on(i: int) -> void:
	if plan[i] == Plan.STROLL:
		_stroll_on(i)
		return
	var way := path[i]
	var at := path_at[i]
	var from := where(i)
	# Skip points that are already behind.
	while at < way.size() - 1 and Vector2(way[at].x - from.x, way[at].z - from.z).length_squared() < 3.0:
		at += 1
	path_at[i] = at
	if at >= way.size():
		_arrive(i)
		return
	var to := way[at]
	if at == way.size() - 1:
		var left := Vector2(to.x - from.x, to.z - from.z).length()
		var edge := CIRCLE if plan[i] == Plan.CHAT and goal[i] >= 0 and places[home[i]].spot_used[goal[i]] > 1 else 0.0
		if left < maxf(edge + 0.3, 0.7):
			_arrive(i)
			return
		to = to.lerp(from, edge / left)
	var hurry := _hurry(i)
	var clip := clip_brisk if hurry > 1.3 else gait[i]
	# Between the door and the pavement there may be a hedge, and the gate is somewhere else.
	if guides != null and (at == 0 or at == way.size() - 1) and guides.lead(i, from, to, pace[i] * hurry, clip):
		return
	walk_to(i, from, to, at < way.size() - 1, pace[i] * hurry, clip)


## How much faster than usual somebody walks towards a goal.
func _hurry(i: int) -> float:
	return 1.2 if plan[i] == Plan.WATCH else (homewards if plan[i] == Plan.HOME else 1.0)


func _stroll_on(i: int) -> void:
	var graph := places[home[i]].graph
	var from := where(i)
	if node[i] < 0:
		node[i] = graph.nearest_point(from)
	var points := graph.points
	var at := node[i]
	if Vector2(points[at].x - from.x, points[at].z - from.z).length_squared() < 3.0 or before[i] == at:
		legs[i] -= 1
		if legs[i] <= 0:
			node[i] = -1
			if CrowdPlace.is_off_road(from):
				_pause(i)
			else:
				# Not in the middle of the road.
				make_plan(i)
			return
		var next := graph.neighbors(at)
		if next.is_empty():
			_pause(i)
			return
		var pick := next[rng.randi() % next.size()]
		if pick == before[i] and next.size() > 1:
			pick = next[(next.find(pick) + 1) % next.size()]
		# Far out a stroll turns back towards the middle of the place.
		var info := places[home[i]].info
		var limit := info.radius * info.radius * 0.3
		if points[pick].distance_squared_to(info.center) > limit:
			for other in next:
				if points[other].distance_squared_to(info.center) < points[pick].distance_squared_to(info.center) and rng.randf() < 0.8:
					pick = other
		before[i] = at
		node[i] = pick
	walk_to(i, from, points[node[i]], true)


## Walk straight towards a point, on this person's side of the way, at most STEP metres.
func walk_to(i: int, from: Vector3, to: Vector3, aside: bool, speed := 0.0, clip := -1, step := STEP) -> void:
	var dx := to.x - from.x
	var dz := to.z - from.z
	var way := sqrt(dx * dx + dz * dz)
	var target := to
	if way > 0.01:
		if aside:
			target.x -= dz / way * lane[i]
			target.z += dx / way * lane[i]
		if way > step + 3.0:
			var f := step / way
			target = Vector3(from.x + (target.x - from.x) * f, target.y, from.z + (target.z - from.z) * f)
	if speed <= 0.0:
		speed = pace[i]
	if speed < 2.4 and eye.distance_squared_to(from) < PASSING_REACH * PASSING_REACH:
		target = past_others(i, from, target, speed)
	target.y = Game.world.get_floor_height(target.x, target.z)
	var span := go(i, target, speed, gait[i] if clip < 0 else clip)
	# Think a little before the stretch ends, so that nobody stops between two of them.
	wake_in(i, maxf(span - 0.15, 0.05))


## The end of a stretch, or a place a step or two beside it if somebody would be walked through on the way there.
## Everybody else is taken to go on as they go now, or to stand.
func past_others(i: int, from: Vector3, to: Vector3, speed: float) -> Vector3:
	var way := Vector2(to.x - from.x, to.z - from.z)
	var far := way.length()
	if far < 1.2:
		return to
	var others := PackedFloat32Array()
	for other in people_in(from.lerp(to, 0.5), far * 0.5 + 5.0):
		if other == i or mode[other] <= Mode.INSIDE:
			continue
		var at := where(other)
		var end := target_of(other)
		var left := left_of(other)
		var walks := left > 0.05 and Vector2(end.x - at.x, end.z - at.z).length_squared() > 0.01
		others.append_array([at.x - from.x, at.z - from.z, (end.x - at.x) / left if walks else 0.0, (end.z - at.z) / left if walks else 0.0,
			left + PASSING_ON if walks else 0.0])
	if others.is_empty():
		return to
	var aside := Vector2(-way.y, way.x) / far
	var best := to
	var widest := -1.0
	for shift in PASSING_ASIDE:
		var stand := Vector3(to.x + aside.x * shift, to.y, to.z + aside.y * shift)
		var gap := _gap(way + aside * shift, speed, others)
		if gap > widest + 0.02 and (shift == 0.0 or CrowdFear.is_free(stand) and CrowdFear.is_free(from.lerp(stand, 0.5))):
			widest = gap
			best = stand
		if widest >= PASSING_GAP:
			break
	return best


## How close somebody who walks `way` comes to others: place, speed and seconds until they stop, five numbers each.
static func _gap(way: Vector2, speed: float, others: PackedFloat32Array) -> float:
	var seconds := way.length() / speed
	var move := way / seconds
	var least := INF
	for k in range(0, others.size(), 5):
		var at := Vector2(others[k], others[k + 1])
		var their := Vector2(others[k + 2], others[k + 3])
		var until := minf(others[k + 4], seconds)
		if until > PASSING_SOON:
			least = minf(least, _nearest(at, their - move, PASSING_SOON, until))
		if until < seconds:
			least = minf(least, _nearest(at + their * until, -move, maxf(until, PASSING_SOON), seconds))
	return least


## Shortest length of at + move * t between two moments.
static func _nearest(at: Vector2, move: Vector2, from: float, until: float) -> float:
	var t := clampf(-at.dot(move) / maxf(move.length_squared(), 0.0001), from, maxf(from, until))
	return (at + move * t).length()


func _pause(i: int) -> void:
	mode[i] = Mode.STAND
	var clip := clip_idle[rng.randi() % clip_idle.size()]
	stay(i, yaw_of(i) + rng.randf_range(-0.9, 0.9), clip, rng.randf_range(0.85, 1.1))
	wake_in(i, rng.randf_range(2.0, 12.0))


# -- arriving -------------------------------------------------------------------------------

func _arrive(i: int) -> void:
	node[i] = -1
	path[i] = PackedVector3Array()
	var here := places[home[i]]
	match plan[i]:
		Plan.HOME:
			var door := goal[i]
			if legs[i] != THROUGH and is_seen(where(i), 45.0) and here.behind(door) != Vector3.INF:
				# Nobody vanishes in front of a house: the last steps lead through the door.
				legs[i] = THROUGH
				wake_in(i, go(i, here.behind(door), 1.1, gait[i]) + 0.02)
				return
			_go_inside(i, door)
			wake_in(i, rng.randf_range(20.0, 50.0))
		Plan.CHAT:
			_join(i)
		Plan.SIT:
			_sit_down(i)
		Plan.WORK:
			var job := here.spots[goal[i]]
			mode[i] = Mode.WORK
			stay(i, job.yaw + rng.randf_range(-0.6, 0.6), clip_work if rng.randf() < 0.7 else clip_idle[rng.randi() % clip_idle.size()], rng.randf_range(0.85, 1.15))
			wake_in(i, rng.randf_range(8.0, 40.0))
		_:
			_pause(i)


## Stand in a ring around a spot, facing its middle.
func _join(i: int) -> void:
	var here := places[home[i]]
	var spot := here.spots[goal[i]]
	mode[i] = Mode.CHAT
	var from := where(i)
	var angle := atan2(from.x - spot.position.x, from.z - spot.position.z) + rng.randf_range(-0.5, 0.5)
	# Two stand across from each other, more of them share the circle.
	var taken := PackedFloat32Array()
	for other in people_in(spot.position, 2.2):
		if other != i and mode[other] == Mode.CHAT and goal[other] == goal[i]:
			var p := target_of(other)
			taken.append(atan2(p.x - spot.position.x, p.z - spot.position.z))
	var room := ELBOW_ROOM[mini(taken.size(), ELBOW_ROOM.size() - 1)]
	var ring := 0.66 + 0.07 * minf(taken.size() + 1.0, 5.0) + rng.randf_range(0.0, 0.10)
	var at := Vector3.INF
	for n in 9:
		var free := true
		for other in taken:
			free = free and absf(angle_difference(angle, other)) > room
		if free:
			# Neither in the wall of the house beside nor on the roadway.
			var stand := spot.position + Vector3(sin(angle), 0.0, cos(angle)) * ring
			if CrowdFear.is_free(stand) and CrowdPlace.is_off_road(stand):
				at = stand
				break
		angle += 0.7
	if at == Vector3.INF:
		_release_spot(i)
		_stroll(i, rng.randi_range(3, 9))
		return
	at.y = Game.world.get_floor_height(at.x, at.z)
	legs[i] = rng.randi_range(8, 26)
	var span := go(i, at, 0.9, gait[i])
	wake_in(i, span + 0.02)


func _keep_talking(i: int) -> void:
	legs[i] -= 1
	if legs[i] <= 0:
		_release_spot(i)
		make_plan(i)
		return
	var spot := places[home[i]].spots[goal[i]]
	var at := where(i)
	var facing := atan2(-(spot.position.x - at.x), -(spot.position.z - at.z))
	var key := home[i] * 4096 + goal[i]
	var word: Vector2 = speakers.get(key, Vector2(-1.0, 0.0))
	var company := 0
	for other in people_in(spot.position, 2.2):
		if mode[other] == Mode.CHAT and goal[other] == goal[i]:
			company += 1
	var alone := company < 2
	if not alone and (word.y < now or int(word.x) == i and word.y < now + 0.5):
		# Somebody has to say something; the one who asks first does.
		var until := now + rng.randf_range(3.0, 8.0)
		speakers[key] = Vector2(i, until)
		stay(i, facing, clip_talk[rng.randi() % clip_talk.size()], rng.randf_range(0.85, 1.1))
		wake_in(i, until - now)
		return
	var list := clip_idle if alone else clip_listen
	stay(i, facing + (rng.randf_range(-1.5, 1.5) if alone else 0.0), list[(i + legs[i] / 3) % list.size()], rng.randf_range(0.9, 1.1))
	wake_in(i, rng.randf_range(2.5, 6.0))


## Whatever `goal` means after this (a door, somebody to help, a shelter), it is no spot any more.
func _release_spot(i: int) -> void:
	if plan[i] in [Plan.CHAT, Plan.SIT, Plan.WORK, Plan.STAND, Plan.LOOK, Plan.SELL]:
		if goal[i] >= 0:
			places[home[i]].book(goal[i], -1)
		plan[i] = Plan.STROLL
	goal[i] = -1


# -- benches, see CrowdBenches, and what there is to see, see CrowdStalls --------------------

func _find_bench(_i: int) -> bool:
	return false


func _find_sight(_i: int) -> bool:
	return false


func _sit_down(_i: int) -> void:
	pass


# -- houses ---------------------------------------------------------------------------------

func _go_inside(i: int, door: int) -> void:
	var here := places[home[i]]
	mode[i] = Mode.INSIDE
	goal[i] = door
	legs[i] = 0
	plan[i] = Plan.HOME
	inside_count += 1
	var at := here.doors[door] if door < here.doors.size() else here.info.center
	place(i, at, 0.0)
	if rooms != null:
		rooms.came_in(i)


func _leave_house(i: int) -> void:
	if room[i] == 1:
		rooms.forget(i)
	inside_count -= 1
	mode[i] = Mode.STAND
	var door := goal[i]
	goal[i] = -1
	node[i] = -1
	record[i * REC + BLEND] = -10.0
	var here := places[home[i]]
	if door >= 0 and door < here.doors.size() and is_seen(here.doors[door], 45.0) and here.behind(door) != Vector3.INF:
		var from := here.behind(door)
		if Game.interiors != null:
			Game.interiors.pass_door(here.doors[door])
		place(i, from, atan2(from.x - here.doors[door].x, from.z - here.doors[door].z))
		play(i, gait[i], 0.0)
		wake_in(i, go(i, here.doors[door], 1.1, gait[i]) - 0.05)
		return
	make_plan(i)
