extends Node
## Plays the whole game headless at high speed and checks that it holds together.
## Use through tools/common/soak.sh.
##
## Options: --minutes=12 (game time after the invasion starts), --speed=20, --chapter=storm,
## --watch to hear what every machine decides. Prints a line per game minute and a verdict.
## A machine lives in steps of 0.03 s times the speed: houses burn as they do for a player only at
## a speed of 4 or less. The player stands where the day begins and goes on after being taken.

var _minutes := 12.0
var _speed := 20.0
var _problems: PackedStringArray = []
var _strikes := 0
var _strike_places: Dictionary[Vector3, int] = {}
var _wait_seconds := 0.0
var _rise_seconds := 0.0
var _footfalls := 0
var _shots := 0
var _houses := 0
var _taken := 0
var _spawned := 0
var _last_positions: Dictionary[Node3D, Vector3] = {}
var _still_time: Dictionary[Node3D, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var chapter := "storm"
	for argument: String in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		if argument.begins_with("--minutes="):
			_minutes = float(value)
		elif argument.begins_with("--speed="):
			_speed = float(value)
		elif argument.begins_with("--chapter="):
			chapter = value
	Events.emergence_strike.connect(func(event: EmergenceEvent, _i: int, _n: int, at: Vector3) -> void:
		if event.is_primary:
			_strikes += 1
			_strike_places[at] = _strike_places.get(at, 0) + 1)
	Events.machine_footfall.connect(func(_m: Node3D, _p: Vector3, _s: float) -> void: _footfalls += 1)
	Events.machine_weapon_fired.connect(func(_m: Node3D, _o: Vector3, _t: Vector3) -> void: _shots += 1)
	Events.building_fell.connect(func(_p: Transform3D, _size: Vector3, _burnt: float) -> void: _houses += 1)
	Events.machine_spawned.connect(func(_m: Node3D) -> void: _spawned += 1)
	Events.player_captured.connect(func(_by: Node3D) -> void:
		_taken += 1
		await get_tree().create_timer(8.0, false).timeout
		_go_on())
	if OS.get_cmdline_user_args().has("--watch"):
		Events.machine_state_changed.connect(_tell)
		Events.building_fell.connect(func(place: Transform3D, size: Vector3, _burnt: float) -> void: print("SOAK   a house comes down at %s, %s" % [place.origin.round(), size.round()]))
	Game.chapter = StringName(chapter)
	_run.call_deferred()


func _run() -> void:
	var loading_from := Time.get_ticks_msec()
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	print("SOAK loaded in %.1f s, population %d" % [(Time.get_ticks_msec() - loading_from) / 1000.0, Game.population.get_active_count()])
	Engine.time_scale = _speed
	Engine.max_physics_steps_per_frame = 64
	Engine.physics_ticks_per_second = 60
	var invasion_time := 0.0
	var next_report := 0.0
	var clock := 0.0
	while invasion_time < _minutes * 60.0:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		clock += delta
		if Emergence.primary:
			match Emergence.primary.phase:
				EmergenceEvent.Phase.WAIT:
					_wait_seconds += delta
				EmergenceEvent.Phase.EMERGENCE:
					_rise_seconds += delta
		if Game.phase == Game.Phase.INVASION:
			invasion_time += delta
			_watch_machines(delta)
		if Game.phase == Game.Phase.ENDED:
			print("SOAK session ended: ", Game.outcome)
			break
		if clock >= next_report:
			next_report += 60.0
			_report(clock)
			_check_population()
	_verdict()


## Press the button on the page, as nobody sits in front of it.
func _go_on() -> void:
	for entry: UiEntry in get_tree().root.find_children("*", "UiEntry", true, false):
		if entry.is_visible_in_tree() and entry.caption.begins_with("Go on from"):
			entry.pressed.emit()
			return
	_problem("no way to go on after being taken")


func _tell(node: Node3D, state: StringName) -> void:
	var machine := node as Harrow
	if machine == null or machine.brain == null:
		return
	var brain := machine.brain
	var at := machine.global_position
	var prey := brain._prey() if state in [&"stalk", &"hunt", &"charge", &"fire", &"recover"] else Vector3.INF
	print("SOAK   %s %-11s at (%.0f, %.0f)  people %d  prey %s, %.0f m away%s  ray at %s  taken %d" % [machine.name, state, at.x, at.z, brain.senses.people_count,
		prey.round() if prey != Vector3.INF else "none", at.distance_to(prey) if prey != Vector3.INF else 0.0, " (a house)" if not brain._house.is_empty() else "",
		brain.weapon.impact.round(), brain.weapon.taken])
	if brain._hunts_player and Game.player is PlayerBody:
		var player := Game.player as PlayerBody
		print("SOAK     the player at %s: burnt %.2f, taken %d times, under a roof %s, seen %s" % [player.global_position.round(), player.exposure.ratio,
			player.exposure.times_taken, Game.world.is_sheltered(player.get_eye_position()), brain.senses.spotted])


func _watch_machines(delta: float) -> void:
	for machine: Node3D in Game.machines.get_machines():
		var at := machine.global_position
		if not at.is_finite():
			_problem("a machine has a non-finite position")
			continue
		if not _last_positions.has(machine):
			_last_positions[machine] = at
			_still_time[machine] = 0.0
		if at.distance_to(_last_positions[machine]) > 25.0:
			_last_positions[machine] = at
			_still_time[machine] = 0.0
		else:
			_still_time[machine] += delta
			if _still_time[machine] > 240.0:
				_problem("machine stayed within 25 m for four minutes at %s" % at)
				_still_time[machine] = 0.0


func _check_population() -> void:
	var p := Game.population
	if p.get_initial_count() > 0 and p.get_active_count() + p.get_evacuated_count() + p.get_captured_count() != p.get_initial_count():
		_problem("population does not add up: %d + %d + %d != %d" % [p.get_active_count(), p.get_evacuated_count(), p.get_captured_count(), p.get_initial_count()])


func _report(clock: float) -> void:
	print("SOAK %4.0f s  phase %-10s machines %d  active %4d  evacuated %4d  captured %4d  steps %d  shots %d  houses down %d  player taken %d  fps %d  mem %d MB  nodes %d" % [
		clock, Game.Phase.keys()[Game.phase], Game.machines.get_machines().size(), Game.population.get_active_count(),
		Game.population.get_evacuated_count(), Game.population.get_captured_count(), _footfalls, _shots, _houses, _taken,
		Engine.get_frames_per_second(), OS.get_static_memory_usage() / 1048576, get_tree().get_node_count()])


func _verdict() -> void:
	if Game.chapter == &"storm" or Game.chapter == &"lightning" or Game.chapter == &"prologue":
		if _strikes != 26:
			_problem("expected 26 strikes, saw %d" % _strikes)
		if _strike_places.size() != 1:
			_problem("strikes hit %d different places" % _strike_places.size())
		if absf(_wait_seconds - 180.0) > 1.5:
			_problem("wait lasted %.2f s" % _wait_seconds)
		if absf(_rise_seconds - 120.0) > 1.5:
			_problem("emergence lasted %.2f s" % _rise_seconds)
	if Game.population.get_initial_count() > 0 and Game.population.get_active_count() >= Game.population.get_initial_count():
		_problem("the population never decreased")
	for problem: String in _problems:
		print("SOAK PROBLEM ", problem)
	print("SOAK %s  strikes %d  wait %.2f s  rise %.2f s  machines spawned %d" % [
		"ok" if _problems.is_empty() else "FAILED", _strikes, _wait_seconds, _rise_seconds, _spawned])
	get_tree().quit(0 if _problems.is_empty() else 1)


func _problem(text: String) -> void:
	if _problems.size() < 20:
		_problems.append(text)
