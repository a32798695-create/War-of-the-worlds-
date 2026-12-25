class_name HarrowBrain
extends RefCounted
## Decides what one machine does. It only sets wishes: a goal for the pilot, a
## facing for the bell, points for the lamps, a target for the weapon.
##
##   state        does                                      leaves for
##   AWAKEN       stands, looks around                      TRAVEL
##   TRAVEL       walks to a place where people live        SEARCH on arrival
##   SEARCH       visits a few points there, lamps sweeping TRAVEL when done, or CHARGE:
##                where nobody is left it burns a house down now and then
##   INVESTIGATE  goes to a noise or a shape, looks closer  what it did before
##   STALK        follows people it sees                    CHARGE, INVESTIGATE
##   HUNT         runs after the player                     CHARGE, INVESTIGATE
##   HORN         calls the others                          HUNT, STALK, TRAVEL
##   CHARGE       stands, opens the bell                    FIRE
##   FIRE         stands, guides the ray                    RECOVER
##   RECOVER      closes the bell                           HUNT, STALK, SEARCH
##
## Anything seen interrupts TRAVEL, SEARCH and INVESTIGATE; nothing interrupts an
## attack. No state but an attack lets the machine stand longer than LONGEST_REST.

## The machine calls the others to a point.
signal called(at: Vector3)

enum State { AWAKEN, TRAVEL, SEARCH, INVESTIGATE, STALK, HUNT, HORN, CHARGE, FIRE, RECOVER }

const NAMES: Array[StringName] = [&"awaken", &"travel", &"search", &"investigate", &"stalk", &"hunt", &"horn", &"charge", &"fire", &"recover"]
const LONGEST_REST := 9.0
const HORN_SECONDS := 5.0
const HORN_PAUSE := 50.0
## Decisions per second.
const THINK_EVERY := 0.2
## Share of the stops of a search at which it turns the ray on a house.
const RAZES := 0.45

var state := State.AWAKEN
## Seconds in this state.
var time := 0.0
var senses: HarrowSenses
var pilot: HarrowPilot
var weapon: HarrowWeapon
## Which place it is on its way to or searching.
var haunts: HarrowHaunts

var _machine: Harrow
var _walk: HarrowLocomotion
var _lamps: HarrowLamps
var _config: HarrowConfig
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _think := 0.0
var _stops_left := 0
var _rest := 0.0
## A point worth a look, and what to return to afterwards.
var _interest := Vector3.INF
var _after_horn := State.TRAVEL
var _last_horn := -1000.0
var _hunts_player := false
## The house it is burning down: the two ends of its longer side, on the ground.
var _house := PackedVector3Array()
var _told_spotted := false
var _next_shot := 0.0
# Personality.
var _pace := 1.0
var _boldness := 1.0
var _phase := 0.0


func _init(machine: Harrow, nav: MachineNav, ray: MachineRay) -> void:
	_machine = machine
	_walk = machine.walk
	_lamps = machine.lamps
	_config = machine.config
	_rng.seed = machine.seed_value * 53 + 11
	_pace = _rng.randf_range(0.9, 1.1)
	_boldness = _rng.randf_range(0.8, 1.2)
	_phase = _rng.randf() * TAU
	senses = HarrowSenses.new(_config, machine.seed_value)
	pilot = HarrowPilot.new(_walk, nav)
	haunts = HarrowHaunts.new(machine.seed_value, nav)
	weapon = HarrowWeapon.new(machine, ray)


func get_state_name() -> StringName:
	return NAMES[state]


## 0 calm .. 1 furious.
func get_agitation() -> float:
	match state:
		State.HUNT, State.CHARGE, State.FIRE:
			return 1.0
		State.STALK, State.HORN, State.RECOVER:
			return 0.7
		State.INVESTIGATE:
			return 0.4
	return 0.12 + 0.4 * senses.suspicion


## True while it stands for a reason and must not be disturbed.
func is_attacking() -> bool:
	return state == State.CHARGE or state == State.FIRE or state == State.RECOVER


## Begin with the horn after climbing out, or quietly when it was already there.
func awaken(with_horn: bool) -> void:
	if with_horn:
		_after_horn = State.TRAVEL
		_enter(State.HORN)
	else:
		_enter(State.AWAKEN)


## Another machine has called.
func answer(at: Vector3) -> void:
	if state == State.TRAVEL or state == State.SEARCH or state == State.AWAKEN:
		_look_at(at)


## The player has been taken: forget them and go on with the others.
func forget_player() -> void:
	senses.clear()
	_tell_lost()
	if _hunts_player and not is_attacking():
		_enter(State.TRAVEL)


func _enter(next: State) -> void:
	state = next
	time = 0.0
	_rest = 0.0
	if not is_attacking() and next != State.SEARCH:
		_house.clear()
	match next:
		State.TRAVEL:
			_set_out()
		State.SEARCH:
			if _house.is_empty():
				_stops_left = _rng.randi_range(3, 5)
			_house.clear()  # and on with the search it broke off
			pilot.stop()
		State.INVESTIGATE:
			pilot.go(Vector2(_interest.x, _interest.z), 8.0 * _pace, 38.0)
		State.HORN:
			pilot.stop()
			_last_horn = _clock
			_machine.sound_horn()
			called.emit(_machine.global_position)
		State.CHARGE:
			pilot.stop()
			weapon.charge(_prey())
		State.RECOVER:
			_next_shot = _clock + _config.cooldown_seconds
	Events.machine_state_changed.emit(_machine, NAMES[next])


func advance(dt: float) -> void:
	_clock += dt
	time += dt
	haunts.clock = _clock
	var eye := _machine.walk.pose.yoke.origin + Vector3.DOWN * 11.0
	senses.advance(dt, eye, _walk.face_yaw, _lamps)
	_think -= dt
	if _think <= 0.0:
		_think += THINK_EVERY
		_decide()
	pilot.advance(dt)
	_walk.hold = is_attacking() and _walk.velocity.length_squared() < 0.6
	_aim_body(dt)


# --- Decisions ----------------------------------------------------------------------------
func _decide() -> void:
	if senses.spotted and not _told_spotted:
		_told_spotted = true
		Events.machine_spotted_player.emit(_machine)
	elif not senses.spotted:
		_tell_lost()
	match state:
		State.AWAKEN:
			if time > 4.0:
				_enter(State.TRAVEL)
		State.TRAVEL, State.SEARCH, State.INVESTIGATE:
			if not _notice():
				_go_on()
		State.STALK, State.HUNT:
			_chase()
		State.HORN:
			if time > HORN_SECONDS:
				_enter(_after_horn)
		State.CHARGE:
			weapon.target = _prey()
			if weapon.phase == HarrowWeapon.Phase.FIRE:
				_enter(State.FIRE)
			elif time > _config.charge_seconds + 2.0:
				_enter(State.RECOVER)
		State.FIRE:
			_guide_ray()
			if not weapon.is_busy():
				_enter(State.RECOVER)
		State.RECOVER:
			if time > 2.0:
				_after_attack()


## React to what the senses tell. True when it changes the plan.
func _notice() -> bool:
	if senses.spotted:
		_hunts_player = true
		_call_or(State.HUNT)
		return true
	if senses.people_at != Vector3.INF and senses.people_count >= 1:
		_hunts_player = false
		_call_or(State.STALK)
		return true
	if senses.suspicion > HarrowSenses.SUSPECTS and senses.unseen_for < 2.0:
		if state != State.INVESTIGATE or _interest.distance_to(senses.player_at) > 30.0:
			_look_at(senses.player_at)
			return true
	elif senses.noise > 0.22 and state != State.INVESTIGATE:
		senses.noise = 0.0
		_look_at(senses.noise_at)
		return true
	return false


func _call_or(next: State) -> void:
	if _clock - _last_horn > HORN_PAUSE and next == State.HUNT:
		_after_horn = next
		_enter(State.HORN)
	else:
		_enter(next)


func _look_at(at: Vector3) -> void:
	_interest = at
	_enter(State.INVESTIGATE)


## Nothing special seen: carry on with walking, searching, looking.
func _go_on() -> void:
	if not pilot.arrived:
		return
	match state:
		State.TRAVEL:
			if pilot.failed:
				haunts.leave()
				_set_out()
			else:
				_enter(State.SEARCH)
		State.INVESTIGATE:
			if pilot.failed or _rested(LONGEST_REST * 0.8):
				_enter(State.SEARCH if haunts.is_there(_walk.body) else State.TRAVEL)
		State.SEARCH:
			if not pilot.failed and not _rested(_rng.randf_range(3.0, LONGEST_REST)):
				return
			_rest = 0.0
			if _stops_left <= 0:
				haunts.leave()
				_enter(State.TRAVEL)
				return
			_stops_left -= 1
			if _rng.randf() < RAZES and _choose_house():
				_hunts_player = false
				_enter(State.CHARGE)
				return
			pilot.go(haunts.search_point(_walk.body), 4.6 * _pace, 12.0)


## A house worth burning within reach of the ray, the more in front of the bell the better.
func _choose_house() -> bool:
	if not weapon.is_ready() or _clock < _next_shot:
		return false
	var walls := _walk.footing.get_blockers()
	var ahead := HarrowLocomotion.direction(_walk.face_yaw)
	var best := INF
	for i in range(0, walls.size(), 6):
		var at := Vector3(walls[i], 0.0, walls[i + 1])
		at.y = Game.world.get_height(at.x, at.z)
		var tall := walls[i + 5] - at.y
		var wide := maxf(walls[i + 2], walls[i + 3])
		var way := Vector2(at.x, at.z) - _walk.body
		var d := way.length()
		# Neither sheds nor halls nor what burnt down before, and nobody beside it unawares.
		if tall < 4.5 or tall > 14.0 or minf(walls[i + 2], walls[i + 3]) < 2.2 or wide > 11.0 or d < 34.0 or d > 98.0:
			continue
		if Game.player and Game.player.global_position.distance_to(at) < wide + 16.0:
			continue
		var worth := absf(way.angle_to(ahead)) * 20.0 + absf(d - 60.0) * 0.4 + _rng.randf_range(0.0, 25.0)
		if worth < best:
			best = worth
			var along := (Vector3.RIGHT if walls[i + 2] > walls[i + 3] else Vector3.BACK).rotated(Vector3.UP, walls[i + 4]) * wide * 0.85
			_house = PackedVector3Array([at - along, at + along])
	return best < INF


## True once the machine has stood here long enough. One foot shifts meanwhile.
func _rested(seconds: float) -> bool:
	if _rest == 0.0 and _rng.randf() < 0.6:
		_walk.shuffle()
	_rest += THINK_EVERY
	return _rest >= seconds


func _set_out() -> void:
	pilot.go(haunts.choose(_walk.body), 8.0 * _pace, 60.0)


func _chase() -> void:
	var prey := _prey()
	var lost := senses.unseen_for > 3.0 if _hunts_player else senses.people_at == Vector3.INF
	if _hunts_player and not senses.spotted or not _hunts_player and lost and time > 6.0:
		_look_at(prey if prey != Vector3.INF else _interest)
		return
	if not _hunts_player and senses.spotted:
		_hunts_player = true
		_call_or(State.HUNT)
		return
	var own := Vector2(_machine.global_position.x, _machine.global_position.z)
	var d := own.distance_to(Vector2(prey.x, prey.z))
	var range_now := _config.weapon_range * (0.62 if _hunts_player else 0.75) * _boldness
	if d < range_now and d > _config.weapon_minimum and not lost and weapon.is_ready() and _clock > _next_shot:
		_enter(State.CHARGE)
		return
	# While the weapon cools it keeps coming, but not on top of its prey.
	pilot.go(Vector2(prey.x, prey.z), (12.6 if _hunts_player else 7.2) * _pace, 42.0 if _hunts_player else 55.0)


## Where the thing is that it follows now.
func _prey() -> Vector3:
	if _hunts_player:
		return senses.player_at
	if not _house.is_empty():
		return _house[0] if state != State.FIRE else weapon.target
	if senses.people_at != Vector3.INF:
		_interest = senses.people_at
	return _interest


func _guide_ray() -> void:
	if _hunts_player:
		if senses.unseen_for < 1.0:
			weapon.target = senses.player_at
		return
	if not _house.is_empty():
		# From one end of the house to the other and back.
		if weapon.get_gap() < 1.5:
			weapon.target = _house[1] if weapon.target.is_equal_approx(_house[0]) else _house[0]
		return
	# From one person to the next, as long as there are any near the ray.
	var next := Vector3.INF
	if Game.population:
		next = Game.population.find_nearest(weapon.impact, 45.0)
		if next == Vector3.INF:  # a wall holds the ray back from them
			next = Game.population.find_nearest(weapon.target, 45.0)
	if next != Vector3.INF:
		weapon.target = next
	elif weapon.time > 2.0:
		weapon.stop()


func _after_attack() -> void:
	if senses.spotted:
		_hunts_player = true
		_enter(State.HUNT)
	elif not _hunts_player and senses.people_at != Vector3.INF:
		_enter(State.STALK)
	elif _hunts_player:
		_look_at(senses.player_at)
	else:
		_enter(State.SEARCH if haunts.is_there(_walk.body) else State.TRAVEL)


func _tell_lost() -> void:
	if _told_spotted:
		_told_spotted = false
		Events.machine_lost_player.emit(_machine)


# --- Body language ------------------------------------------------------------------------------
## Bell, lamps and temper follow the state.
func _aim_body(dt: float) -> void:
	var focus := Vector3.INF
	match state:
		State.INVESTIGATE:
			focus = _interest
		State.STALK, State.HUNT, State.CHARGE, State.FIRE, State.RECOVER:
			focus = _prey()
	var wanted := _walk.face_yaw
	if focus != Vector3.INF:
		wanted = atan2(_walk.body.x - focus.x, _walk.body.y - focus.z)
	elif _walk.velocity.length_squared() > 1.0:
		wanted = HarrowLocomotion.yaw_of(_walk.velocity) + sin(_clock * 0.21 + _phase) * (0.9 if state == State.SEARCH else 0.45)
	else:
		wanted = _walk.yaw + sin(_clock * 0.17 + _phase) * 1.5
	_walk.face_goal = _walk.face_yaw + angle_difference(_walk.face_yaw, wanted)
	_lamps.sweep_range = 60.0 if state == State.SEARCH else 85.0
	_point_lamps(focus)
	var lean := Vector2.ZERO
	if state == State.HORN:
		lean = -HarrowLocomotion.direction(_walk.face_yaw) * 0.12 * sin(clampf(time / HORN_SECONDS, 0.0, 1.0) * PI)
	elif state == State.INVESTIGATE and pilot.arrived and focus != Vector3.INF:
		lean = HarrowLocomotion.direction(wanted) * 0.09
	_walk.bell_lean = _walk.bell_lean.move_toward(lean, 0.08 * dt)
	_walk.crouch = move_toward(_walk.crouch, 2.2 if state == State.INVESTIGATE and pilot.arrived else 0.0, 0.9 * dt)
	_machine.breath.agitation = move_toward(_machine.breath.agitation, get_agitation(), 0.35 * dt)


func _point_lamps(focus: Vector3) -> void:
	if focus == Vector3.INF:
		_lamps.targets[0] = Vector3.INF
		_lamps.targets[1] = Vector3.INF
		return
	# One lamp holds the point, the other circles it.
	var circle := Vector3(cos(_clock * 0.9), 0.0, sin(_clock * 0.9)) * (5.0 if _hunts_player and senses.spotted else 14.0)
	_lamps.targets[0] = focus
	_lamps.targets[1] = focus + circle


# --- Saved games -----------------------------------------------------------------------------------
func save() -> Dictionary:
	return {"state": int(state), "place": haunts.place, "searched": haunts.searched.duplicate(), "goal": pilot.goal, "wait": weapon.get_wait(), "suspicion": senses.suspicion, "clock": _clock, "last_horn": _last_horn}


## Take up a saved life. An attack or a horn call is not resumed half-way: the
## machine goes back to looking for whatever it was after.
func restore(data: Dictionary) -> void:
	_clock = data.get("clock", 0.0)
	_last_horn = data.get("last_horn", -1000.0)
	senses.suspicion = data.get("suspicion", 0.0)
	weapon.cool(data.get("wait", 0.0))
	haunts.clock = _clock
	for index: int in data.get("searched", {}):
		haunts.searched[index] = data["searched"][index]
	var was: int = data.get("state", State.TRAVEL)
	var goal: Vector2 = data.get("goal", Vector2.INF)
	if was == State.SEARCH:
		haunts.place = data.get("place", -1)
		_enter(State.SEARCH)
		return
	_enter(State.TRAVEL)
	if goal != Vector2.INF and was == State.TRAVEL:
		haunts.place = data.get("place", -1)
		pilot.go(goal, 8.0 * _pace, 60.0)
