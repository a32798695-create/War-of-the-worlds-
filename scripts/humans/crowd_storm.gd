class_name CrowdStorm
extends CrowdBenches
## What the storm does to an ordinary afternoon, stage by stage: glances at the sky, people who stop and point,
## uneasy groups, doors that close; a flinch at every strike; then the curious who come to look during the
## silence, and who back away when the ground begins to move.

## Beyond this nobody runs from a strike, they only start.
const STRIKE_NEAR := 75.0
const STRIKE_FAR := 420.0

var storm: EmergenceEvent
var clip_look_up := -1
var clip_point := -1
var clip_shield := -1
var clip_flinch := -1
var clip_back := -1
var clip_jog := -1
## When somebody starts at a strike they have not reacted to yet, seconds; 0: none.
var jolt := PackedFloat32Array()
var temper := PackedByteArray()


func setup_storm(cast: CivCast) -> void:
	jolt.resize(count)
	temper.resize(count)
	clip_look_up = cast.clip(&"look_up")
	clip_point = cast.clip(&"point")
	clip_shield = cast.clip(&"shield")
	clip_flinch = cast.clip(&"flinch")
	clip_back = cast.clip(&"step_back")
	clip_jog = cast.clip(&"jog")


func decide(i: int) -> void:
	if storm == null or not storm.is_running() or mode[i] == Mode.SIT and rng.randf() < 0.5:
		if homewards > 1.0 and plan[i] == Plan.SHELTER and mode[i] > Mode.INSIDE:
			# Under a roof already, or on the way there.
			if mode[i] == Mode.WALK:
				_walk_on(i)
			else:
				_pause(i)
		elif homewards > 1.0 and mode[i] > Mode.INSIDE and plan[i] != Plan.HOME and inside_count < int(count * indoors) and rng.randf() < 0.6:
			_hurry_home(i)
		else:
			super.decide(i)
		return
	var at := where(i)
	var to := storm.position() - at
	var far := Vector2(to.x, to.z).length()
	if jolt[i] > 0.0 and now >= jolt[i] - 0.06 and mode[i] != Mode.INSIDE:
		jolt[i] = 0.0
		_start_at_strike(i, far, atan2(-to.x, -to.z))
		return
	match storm.phase:
		EmergenceEvent.Phase.DARK_CLOUDS:
			if mode[i] == Mode.INSIDE and rng.randf() < 0.8:
				wake_in(i, rng.randf_range(15.0, 40.0))
				return
			_glance_up(i, 0.20 + 0.30 * storm.get_phase_progress(), far, to)
		EmergenceEvent.Phase.YELLOW_CLOUDS:
			# The wind rises: doors close one after the other.
			if mode[i] == Mode.INSIDE:
				wake_in(i, rng.randf_range(20.0, 60.0))
			elif plan[i] in [Plan.HOME, Plan.SHELTER] and mode[i] == Mode.WALK:
				super.decide(i)
			elif rng.randf() < 0.08 + 0.22 * storm.get_phase_progress():
				_hurry_home(i)
			else:
				_glance_up(i, 0.5, far, to)
		EmergenceEvent.Phase.LIGHTNING:
			_under_lightning(i, far, to)
		EmergenceEvent.Phase.WAIT:
			_in_silence(i, far, to)
		EmergenceEvent.Phase.EMERGENCE:
			_ground_moves(i, far, to)
		_:
			super.decide(i)


## Stop and look at the clouds, now and then point at them; everybody else goes on.
func _glance_up(i: int, chance: float, far: float, to: Vector3) -> void:
	var seen := clampf(1.3 - far / 1800.0, 0.2, 1.0)
	if mode[i] == Mode.INSIDE or rng.randf() > chance * seen:
		super.decide(i)
		return
	if mode[i] != Mode.CHAT:
		_release_spot(i)
		mode[i] = Mode.STAND
		node[i] = -1
	var facing := atan2(-to.x, -to.z) + rng.randf_range(-0.5, 0.5)
	if rng.randf() < 0.22:
		stay(i, facing, clip_point)
		wake_in(i, clip_seconds[clip_point])
	else:
		stay(i, facing, clip_look_up, rng.randf_range(0.85, 1.15))
		wake_in(i, rng.randf_range(2.0, 6.0))


func _hurry_home(i: int) -> void:
	_release_spot(i)
	var here := places[home[i]]
	if here.doors.is_empty() or rng.randf() > here.room:
		if not _run_under_roof(i):
			_stroll(i, 6)
		return
	# Any door will do that is not far.
	var door := here.door_near(where(i), 20.0)
	if door < 0:
		door = here.door_near(where(i), 45.0)
	if door < 0 or rng.randf() < 0.2:
		_go_home(i)
		return
	plan[i] = Plan.HOME
	goal[i] = door
	_set_path(i, here.doors[door])


## Into the big tent of a fair, where the houses have no room for everybody.
func _run_under_roof(i: int) -> bool:
	var here := places[home[i]]
	for n in mini(here.roofed.size(), 4):
		var stand := here.graph.points[here.roofed[rng.randi() % here.roofed.size()]] + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
		if CrowdFear.is_free(stand):
			stand.y = Game.world.get_floor_height(stand.x, stand.z)
			plan[i] = Plan.SHELTER
			goal[i] = -1
			_set_path(i, stand)
			return true
	return false


func _hurry(i: int) -> float:
	if plan[i] == Plan.SHELTER:
		return 1.35 + 0.02 * (i % 16)
	if plan[i] == Plan.HOME and storm != null and storm.is_running():
		return 1.35 + 0.02 * (i % 16)
	return super(i)


## Rain or a dry sky again. Rain makes those who are out think of a roof within half a minute.
func set_weather(share_inside: float, wet: bool) -> void:
	indoors = share_inside
	homewards = 1.4 if wet else 1.0
	if wet:
		for i in count:
			if mode[i] > Mode.INSIDE and mode[i] < Mode.WATCH:
				wake_in(i, 1.0 + rng.randf() * 28.0)


## A new stage has begun: those near the place notice at once, not at their next step.
func rouse(at: Vector3, radius: float) -> void:
	for i in people_in(at, radius):
		if mode[i] > Mode.INSIDE and mode[i] != Mode.WALK:
			wake_in(i, 0.2 + rng.randf() * 1.6)


## Everybody close to the strike hears it when the thunder reaches them.
func strike(at: Vector3) -> void:
	for i in people_in(at, STRIKE_FAR):
		if mode[i] == Mode.INSIDE or mode[i] == Mode.FLEE or mode[i] == Mode.LEAVE:
			continue
		var d := where(i).distance_to(at)
		if d < 140.0 or rng.randf() < 0.45:
			var wait := 0.03 + d / 340.0 + rng.randf() * 0.12
			jolt[i] = now + wait
			wake_in(i, wait)


func _start_at_strike(i: int, far: float, facing: float) -> void:
	_release_spot(i)
	node[i] = -1
	if far < STRIKE_NEAR:
		# Too close: away from here, looking for a place to stop later.
		_away_from(i, storm.position(), 3.0 + rng.randf(), STRIKE_NEAR + rng.randf_range(0.0, 40.0))
		return
	mode[i] = Mode.WATCH
	stay(i, facing + rng.randf_range(-0.4, 0.4), clip_flinch)
	wake_in(i, clip_seconds[clip_flinch] * 0.92)


## Between strikes: some go in, some stand and shield their eyes, a few point.
func _under_lightning(i: int, far: float, to: Vector3) -> void:
	if mode[i] == Mode.INSIDE:
		wake_in(i, rng.randf_range(8.0, 30.0))
		return
	if mode[i] == Mode.WALK and plan[i] in [Plan.HOME, Plan.WATCH, Plan.SHELTER]:
		super.decide(i)
		return
	if far < STRIKE_NEAR:
		_away_from(i, storm.position(), 2.8, STRIKE_NEAR + rng.randf_range(5.0, 50.0))
		return
	if rng.randf() < (0.28 if temper[i] != CrowdFear.Temper.CURIOUS else 0.05):
		_hurry_home(i)
		return
	watch(i, to, [clip_shield, clip_look_up, clip_idle[0], clip_point][mini(int(rng.randf() * 4.4), 3)])


## Stand and look at something; the clip says how.
func watch(i: int, to: Vector3, clip: int) -> void:
	_release_spot(i)
	mode[i] = Mode.WATCH
	node[i] = -1
	stay(i, atan2(-to.x, -to.z) + rng.randf_range(-0.25, 0.25), clip, rng.randf_range(0.9, 1.1))
	wake_in(i, clip_seconds[clip] if clip == clip_point else rng.randf_range(3.0, 8.0))


## Three minutes of silence: the curious come and stand round the place, nobody closer than a few steps.
func _in_silence(i: int, far: float, to: Vector3) -> void:
	var curious := temper[i] == CrowdFear.Temper.CURIOUS or temper[i] == CrowdFear.Temper.LEADER or i % 3 == 0
	if mode[i] == Mode.INSIDE:
		if far < 450.0 and rng.randf() < (0.3 if curious else 0.02):
			_leave_house(i)
		else:
			wake_in(i, rng.randf_range(10.0, 40.0))
		return
	if mode[i] == Mode.WALK and plan[i] in [Plan.WATCH, Plan.HOME, Plan.SHELTER]:
		super.decide(i)
		return
	if far > 520.0:
		_glance_up(i, 0.3, far, to)
		return
	var ring := 13.0 + fmod(i * 7.13, 17.0)
	if curious and far > ring + 7.0:
		_release_spot(i)
		var angle := atan2(-to.x, -to.z) + rng.randf_range(-0.7, 0.7)
		var stand := storm.position() + Vector3(sin(angle), 0.0, cos(angle)) * ring
		stand.y = Game.world.get_floor_height(stand.x, stand.z)
		if CrowdFear.is_free(stand):
			plan[i] = Plan.WATCH
			goal[i] = -1
			_set_path(i, stand)
			return
	var dice := rng.randf()
	watch(i, to, clip_point if dice < 0.12 else (clip_talk[i % clip_talk.size()] if dice < 0.3 else clip_idle[rng.randi() % clip_idle.size()]))


## The ground opens: first a few steps back with the eyes on it, then everybody runs.
func _ground_moves(i: int, far: float, to: Vector3) -> void:
	var rise := storm.get_rise_progress()
	if mode[i] == Mode.INSIDE:
		wake_in(i, rng.randf_range(8.0, 25.0))
	elif far < 40.0 + 900.0 * rise * rise:
		if rise < 0.05 and mode[i] != Mode.FLEE:
			var back := -to.normalized() * rng.randf_range(2.5, 6.0)
			var stand := where(i) + Vector3(back.x, 0.0, back.z)
			if CrowdFear.is_free(stand):
				_release_spot(i)
				mode[i] = Mode.WATCH
				walk_to(i, where(i), stand, false, 0.9, clip_back)
				return
		_away_from(i, storm.position(), 2.8 + 1.4 * rng.randf(), 90.0 + 900.0 * rise * rise + rng.randf_range(0.0, 60.0))
	elif rng.randf() < 0.3 and mode[i] != Mode.WATCH:
		super.decide(i)
	else:
		watch(i, to, clip_look_up if rise > 0.35 and rng.randf() < 0.7 else (clip_point if rng.randf() < 0.2 else clip_idle[0]))


## Overridden by the class that knows how to flee.
func _away_from(_i: int, _from: Vector3, _speed: float, _until: float) -> void:
	pass


func _arrive(i: int) -> void:
	if plan[i] == Plan.WATCH and storm != null:
		watch(i, storm.position() - where(i), clip_idle[rng.randi() % clip_idle.size()])
	else:
		super._arrive(i)
