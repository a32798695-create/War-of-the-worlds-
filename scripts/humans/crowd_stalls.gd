class_name CrowdStalls
extends CrowdDaily
## A fair and a market: somebody behind every counter, customers side by side before it, and people who stand in
## a row and look at a carousel, a match or an old wall.

## Room for one customer at a counter, and for one who looks on, metres.
const SHOULDERS := 0.74
const ELBOWS := 0.95
## Nobody walks farther just to have a look.
const WORTH := 150.0
## Out of a booth it goes backwards: so far behind the counter nothing is in the way any more.
const OUT := 1.95


## The first people of a place mind its stalls.
func settle(i: int) -> void:
	var here := places[home[i]]
	for spot in here.stalls:
		if here.spot_used[spot] == 0:
			_mind_stall(i, spot)
			return
	super.settle(i)


## Who sold something when the game was saved is back at the same counter.
func put_down(i: int, at: Vector3, yaw: float) -> void:
	super.put_down(i, at, yaw)
	var here := places[home[i]]
	for spot in here.stalls:
		if here.spot_used[spot] == 0 and here.spots[spot].position.distance_squared_to(at) < 0.5:
			_mind_stall(i, spot)
			return


func _mind_stall(i: int, spot: int) -> void:
	var here := places[home[i]]
	here.book(spot, 1)
	plan[i] = Plan.SELL
	goal[i] = spot
	mode[i] = Mode.WORK
	node[i] = -1
	place(i, here.spots[spot].position, here.spots[spot].yaw)
	play(i, clip_idle[i % clip_idle.size()], 1.0 / clip_seconds[clip_idle[i % clip_idle.size()]])
	record[i * REC + BLEND] = -10.0
	wake_in(i, rng.randf_range(0.5, 5.0))


func sells(i: int) -> bool:
	return plan[i] == Plan.SELL and mode[i] == Mode.WORK and goal[i] >= 0


func decide(i: int) -> void:
	if sells(i):
		serve(i)
	elif plan[i] == Plan.LOOK and mode[i] == Mode.WATCH and goal[i] >= 0:
		_look_on(i)
	else:
		super.decide(i)


## Behind the counter: a word with a customer, or a look at who comes along.
func serve(i: int) -> void:
	var stall := places[home[i]].spots[goal[i]]
	var customer := Vector3.INF
	for other in people_in(stall.position + Vector3.FORWARD.rotated(Vector3.UP, stall.yaw) * 1.9, 1.5):
		if plan[other] == Plan.LOOK and mode[other] == Mode.WATCH:
			customer = where(other)
			break
	var facing := stall.yaw
	if customer != Vector3.INF:
		facing += clampf(angle_difference(stall.yaw, atan2(stall.position.x - customer.x, stall.position.z - customer.z)), -0.6, 0.6)
	else:
		facing += rng.randf_range(-0.5, 0.5)
	var talks := customer != Vector3.INF and rng.randf() < 0.6
	var list := clip_talk if talks else clip_idle
	stay(i, facing, list[rng.randi() % list.size()], rng.randf_range(0.85, 1.1))
	wake_in(i, rng.randf_range(3.0, 9.0))


## Close the stall: out of the booth to the back, before anything else.
func leave_stall(i: int, speed: float) -> void:
	var stall := places[home[i]].spots[goal[i]]
	_release_spot(i)
	plan[i] = Plan.STAND
	mode[i] = Mode.STAND
	var out := stall.position + Vector3.BACK.rotated(Vector3.UP, stall.yaw) * OUT
	out.y = Game.world.get_floor_height(out.x, out.z)
	wake_in(i, go(i, out, speed, gait[i]))


# -- looking on -----------------------------------------------------------------------------

func _find_sight(i: int) -> bool:
	var here := places[home[i]]
	var from := where(i)
	var best := -1
	var nearest := WORTH * WORTH
	for n in 5:
		var spot := here.sights[rng.randi() % here.sights.size()]
		var d := here.spots[spot].position.distance_squared_to(from)
		# Not the one they have just seen.
		if d < nearest and d > 16.0 and here.spot_used[spot] < here.spots[spot].capacity and here.spot_node[spot] >= 0:
			nearest = d
			best = spot
	if best < 0:
		return false
	_errand(i, best, Plan.LOOK)
	return true


func _arrive(i: int) -> void:
	if plan[i] == Plan.LOOK and goal[i] >= 0:
		_line_up(i)
	else:
		super._arrive(i)


## Beside the others who look at the same thing, at the nearest free place in the row.
func _line_up(i: int) -> void:
	node[i] = -1
	path[i] = PackedVector3Array()
	var sight := places[home[i]].spots[goal[i]]
	var along := Vector3.RIGHT.rotated(Vector3.UP, sight.yaw)
	var wide := SHOULDERS if sight.kind == &"counter" else ELBOWS
	var taken := PackedFloat32Array()
	for other in people_in(sight.position, wide * sight.capacity):
		if other != i and home[other] == home[i] and goal[other] == goal[i] and plan[other] == Plan.LOOK and mode[other] == Mode.WATCH:
			taken.append((target_of(other) - sight.position).dot(along))
	var mine := (where(i) - sight.position).dot(along)
	var best := Vector3.INF
	var least := INF
	for n in sight.capacity:
		var at := (n - (sight.capacity - 1) * 0.5) * wide
		var free := absf(at - mine) < least
		for other in taken:
			free = free and absf(at - other) > wide * 0.7
		if free:
			# Nobody stands to attention: a little before or behind the others.
			var stand := sight.position + along * at + Vector3.BACK.rotated(Vector3.UP, sight.yaw) * rng.randf_range(-0.04, 0.16)
			if CrowdFear.is_free(stand):
				best = stand
				least = absf(at - mine)
	if best == Vector3.INF:
		_release_spot(i)
		_stroll(i, rng.randi_range(3, 9))
		return
	best.y = Game.world.get_floor_height(best.x, best.z)
	mode[i] = Mode.WATCH
	legs[i] = rng.randi_range(4, 12)
	wake_in(i, go(i, best, 0.9, gait[i]) + 0.02)


func _look_on(i: int) -> void:
	legs[i] -= 1
	if legs[i] <= 0:
		_release_spot(i)
		mode[i] = Mode.STAND
		make_plan(i)
		return
	var sight := places[home[i]].spots[goal[i]]
	var facing := sight.yaw + rng.randf_range(-0.2, 0.2)
	var talks := rng.randf() < (0.35 if sight.kind == &"counter" else 0.15)
	if not talks and rng.randf() < 0.2:
		# A word to whoever stands beside.
		for other in people_in(where(i), 1.3):
			if other != i and goal[other] == goal[i] and plan[other] == Plan.LOOK:
				var to := where(other) - where(i)
				facing = sight.yaw + clampf(angle_difference(sight.yaw, atan2(-to.x, -to.z)), -0.8, 0.8)
				talks = true
				break
	var list := clip_talk if talks else clip_listen if rng.randf() < 0.5 else clip_idle
	stay(i, facing, list[rng.randi() % list.size()], rng.randf_range(0.85, 1.1))
	wake_in(i, rng.randf_range(3.0, 7.0))
