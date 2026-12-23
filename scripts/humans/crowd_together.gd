class_name CrowdTogether
extends CrowdFear
## What happens between people who run: one trips, a helpful one stops and pulls them up, and some crowd into
## a shelter and stay down there until it is quiet.

## Marks in `legs`: on the way to somebody who fell, and crouched in a shelter or on the way there.
const HELPING := -5
const SHELTERED := -6
## Share of the stretches run in fear on which somebody trips.
const TRIPS := 0.02
## The fall takes longer when somebody is coming to help.
const HELD := 0.6
const HELP_REACH := 11.0
const SHELTER_REACH := 34.0
const SHELTER_ROOM := 9

var clip_stumble := -1
var clip_help := -1
var shelters: Array[SiteInfo] = []
## Shelters in reach of a coarse cell, by index.
var _shelters_near: Dictionary[int, PackedInt32Array] = {}


func setup_fear(cast: CivCast) -> void:
	super.setup_fear(cast)
	clip_stumble = cast.clip(&"stumble")
	clip_help = cast.clip(&"help_up")
	shelters = Game.world.get_sites(&"shelter")
	for s in shelters.size():
		var at := shelters[s].position
		for way: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
			var cell := coarse_at(at.x + way.x * SHELTER_REACH, at.z + way.y * SHELTER_REACH)
			var there: PackedInt32Array = _shelters_near.get(cell, PackedInt32Array())
			if not there.has(s):
				there.append(s)
				_shelters_near[cell] = there


func decide(i: int) -> void:
	if legs[i] == HELPING:
		legs[i] = 0
		if (mode[i] == Mode.FLEE or mode[i] == Mode.LEAVE) and _pull_up(i):
			return
	elif legs[i] == SHELTERED:
		if (mode[i] == Mode.FLEE or mode[i] == Mode.COWER) and _stay_down(i):
			return
		legs[i] = 0
	super.decide(i)


func _run_on(i: int, at: Vector3) -> void:
	if fear[i] > 0.5 and clip_run.has(clip_of(i)) and rng.randf() < TRIPS and clip_stumble >= 0:
		_trip(i, at)
	elif not _shelters_near.has(coarse_at(at.x, at.z)) or rng.randf() > 0.3 or not _find_shelter(i, at):
		super._run_on(i, at)


# -- falling --------------------------------------------------------------------------------

func _trip(i: int, at: Vector3) -> void:
	mode[i] = Mode.FALL
	var helper := _helper_near(i, at)
	var tempo := HELD if helper >= 0 else 1.0
	stay(i, yaw_of(i), clip_stumble, tempo)
	wake_in(i, clip_seconds[clip_stumble] / tempo - 0.12)
	if helper < 0:
		return
	goal[helper] = i
	legs[helper] = HELPING
	var from := where(helper)
	var beside := Vector3.RIGHT.rotated(Vector3.UP, yaw_of(i)) * 0.72
	if beside.dot(from - at) < 0.0:
		beside = -beside
	var speed := 4.2
	var stand := at + beside
	stand.y = Game.world.get_floor_height(stand.x, stand.z)
	var span := go(helper, stand, speed, run_clip(helper, speed))
	wake_in(helper, maxf(span - 0.05, 0.05))


func _helper_near(i: int, at: Vector3) -> int:
	if clip_help < 0:
		return -1
	for other in people_in(at, HELP_REACH):
		if other == i or temper[other] != Temper.HELPER and temper[other] != Temper.LEADER or legs[other] == HELPING:
			continue
		if (mode[other] == Mode.FLEE or mode[other] == Mode.LEAVE) and is_free(where(other).lerp(at, 0.5)):
			return other
	return -1


## Beside the one who fell. False if they are up again already.
func _pull_up(i: int) -> bool:
	var fallen := goal[i]
	goal[i] = -1
	if fallen < 0 or mode[fallen] != Mode.FALL:
		return false
	var to := where(fallen)
	var at := where(i)
	if Vector2(to.x - at.x, to.z - at.z).length_squared() > 4.0 or phase_of(fallen) > 0.75:
		return false
	stay(i, _facing(at, to), clip_help)
	wake_in(i, clip_seconds[clip_help] - 0.12)
	return true


# -- shelters -------------------------------------------------------------------------------

func _find_shelter(i: int, at: Vector3) -> bool:
	for s in _shelters_near.get(coarse_at(at.x, at.z), PackedInt32Array()):
		var middle := shelters[s].position
		var way := Vector2(middle.x - at.x, middle.z - at.z).length()
		if way > SHELTER_REACH or _is_towards(at, middle, scare[i]) and at.distance_squared_to(scare[i]) < 60.0 * 60.0:
			continue
		var inside := 0
		for other in people_in(middle, SHELTER_REACH + 4.0):
			inside += 1 if legs[other] == SHELTERED and goal[other] == s else 0
		if inside >= SHELTER_ROOM:
			continue
		# A place of one's own under the roof, not all in a heap.
		for n in 5:
			var angle := (i + n) * 2.399
			var stand := middle + Vector3(sin(angle), 0.0, cos(angle)) * (0.7 + 0.55 * ((i + n) % 4))
			if is_free(stand) and _is_open(at, stand):
				legs[i] = SHELTERED
				goal[i] = s
				mode[i] = Mode.FLEE
				stand.y = Game.world.get_floor_height(stand.x, stand.z)
				var speed := 3.4 + fear[i]
				wake_in(i, maxf(go(i, stand, speed, run_clip(i, speed)) - 0.05, 0.05))
				return true
	return false


## Is the straight way free of walls?
static func _is_open(from: Vector3, to: Vector3) -> bool:
	var steps := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 2.5)
	for n in range(1, steps):
		if not is_free(from.lerp(to, float(n) / steps)):
			return false
	return true


## Down in the shelter. False once it is quiet, or when somebody cannot bear it any longer.
func _stay_down(i: int) -> bool:
	var at := where(i)
	var threat := nearest_threat(at)
	_feel(i, at, threat)
	if mode[i] == Mode.COWER and (fear[i] < 0.3 or rng.randf() < 0.06):
		return false
	var first := mode[i] == Mode.FLEE
	mode[i] = Mode.COWER
	var outside := threat if threat != Vector3.INF else scare[i]
	var yaw := _facing(at, outside) if outside != Vector3.INF else yaw_of(i)
	if first or clip_of(i) != clip_cower:
		stay(i, yaw + rng.randf_range(-0.5, 0.5), clip_cower, rng.randf_range(0.85, 1.1))
	wake_in(i, rng.randf_range(4.0, 11.0))
	return true
