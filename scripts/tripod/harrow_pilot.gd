class_name HarrowPilot
extends RefCounted
## Brings one machine to a goal: asks the map for a path, follows it with a little
## foresight, keeps away from towers and other machines, and notices when it does
## not get anywhere.
##
## The body can walk in any direction without turning first, so following corner
## points cannot lead to circles.

## Next corner once the machine is this close to the current one, metres.
const LOOK_AHEAD := 26.0
## Less progress than this many metres in as many seconds counts as stuck.
const LEAST_PROGRESS := 8.0
const PATIENCE := 12.0
const SPACING := 95.0

var walk: HarrowLocomotion
var nav: MachineNav
## Ground positions of the other machines, kept current by the director.
var others := PackedVector2Array()

var goal := Vector2.INF
var speed := 0.0
## Close enough to the goal, metres.
var near := 14.0
## True once the goal is reached, or given up as impossible.
var arrived := true
var failed := false
var path := PackedVector2Array()
## Times the machine had to look for another way since the goal was set.
var detours := 0

var _corner := 0
var _ticket := 0
var _best := INF
var _patience := 0.0
var _clear_due := 0.0
var _clear := Vector2.ZERO
var _escape := 0.0
var _escape_way := Vector2.ZERO


func _init(locomotion: HarrowLocomotion, map: MachineNav) -> void:
	walk = locomotion
	nav = map


## Go to a ground point. A goal close to the current one keeps the path and only
## moves its end.
func go(to: Vector2, pace: float, closeness := 14.0) -> void:
	speed = pace
	near = closeness
	if goal != Vector2.INF and not failed and goal.distance_to(to) < 24.0:
		goal = to
		if not path.is_empty():
			path[-1] = to
		arrived = walk.body.distance_to(goal) <= near
		return
	goal = to
	arrived = false
	failed = false
	detours = 0
	_plan()


func stop() -> void:
	goal = Vector2.INF
	arrived = true
	path.clear()
	_ticket = 0


func _plan() -> void:
	_best = INF
	_patience = 0.0
	path.clear()
	_corner = 0
	_ticket = 0
	if nav and nav.is_ready and walk.body.distance_to(goal) > nav.cell * 1.5:
		_ticket = nav.request(walk.body, goal)


## Metres left to the goal along the path.
func remaining() -> float:
	if goal == Vector2.INF:
		return 0.0
	if path.is_empty():
		return walk.body.distance_to(goal)
	var sum := walk.body.distance_to(path[_corner])
	for i in range(_corner + 1, path.size()):
		sum += path[i - 1].distance_to(path[i])
	return sum


func advance(dt: float) -> void:
	if _ticket > 0 and nav.has(_ticket):
		path = nav.take(_ticket)
		_ticket = 0
		_corner = 0
		if path.is_empty():
			failed = true
			arrived = true
	if _escape > 0.0:
		_escape -= dt
		walk.desired = _escape_way * 5.0
		if _escape <= 0.0 and goal != Vector2.INF:
			_plan()
		return
	if arrived or goal == Vector2.INF:
		walk.desired = Vector2.ZERO
		return
	if _ticket > 0:
		# Keep going while the worker thinks; it answers within a few frames.
		walk.desired = walk.desired.limit_length(speed)
		return
	var target := goal
	if not path.is_empty():
		while _corner < path.size() - 1 and walk.body.distance_to(path[_corner]) < LOOK_AHEAD:
			_corner += 1
		target = path[_corner]
	var left := remaining()
	if left <= near:
		arrived = true
		walk.desired = Vector2.ZERO
		return
	var way := (target - walk.body).normalized()
	var pace := minf(speed, 1.2 + sqrt(maxf(left - near * 0.6, 0.0) * 1.6))
	# Slower round sharp corners.
	if walk.velocity.length_squared() > 4.0:
		pace *= lerpf(0.45, 1.0, clampf(walk.velocity.normalized().dot(way) + 0.45, 0.0, 1.0))
	_clear_due -= dt
	if _clear_due <= 0.0:
		_clear_due = 0.25
		_clear = _keep_clear()
	walk.desired = (way + _clear + _keep_apart()).normalized() * pace
	_watch(left, dt)


## Push away from buildings the bell cannot pass over.
func _keep_clear() -> Vector2:
	var push := Vector2.ZERO
	var blockers := walk.footing.get_blockers()
	for i in range(0, blockers.size(), 6):
		if blockers[i + 5] - walk.ground < MachineNav.TALL:
			continue
		var d := HarrowFooting.distance_to_box(walk.body.x, walk.body.y, blockers, i)
		if d < MachineNav.TALL_ROOM + 6.0:
			var away := (walk.body - Vector2(blockers[i], blockers[i + 1])).normalized()
			push += away * clampf((MachineNav.TALL_ROOM + 6.0 - d) / 9.0, 0.0, 1.6)
	return push


func _keep_apart() -> Vector2:
	var push := Vector2.ZERO
	for other: Vector2 in others:
		var off := walk.body - other
		var d := off.length()
		if d < SPACING and d > 0.1:
			push += off / d * (1.0 - d / SPACING) * 1.3
	return push


## Notice when the way to go does not get shorter.
func _watch(left: float, dt: float) -> void:
	if left < _best - LEAST_PROGRESS:
		_best = left
		_patience = 0.0
		return
	_patience += dt
	if _patience < PATIENCE:
		return
	detours += 1
	if detours >= 3:
		failed = true
		arrived = true
		return
	if nav:
		nav.discourage(walk.body + walk.desired.normalized() * 24.0, 40.0)
	# Back out the way it came, then look for another way.
	_escape = 5.0
	_escape_way = -walk.desired.normalized().rotated(0.6 if detours % 2 == 0 else -0.6)
