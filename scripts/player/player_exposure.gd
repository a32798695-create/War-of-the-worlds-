class_name PlayerExposure
extends Node
## How close the player is to being taken by the beam.
##
## The meter rises no faster than a person can react to, waits a moment, then
## drains. Cover makes it drain sooner. At the top the player turns to light, and
## may go on from the last place that was safe.

## Fastest rise per second, so a direct beam still leaves time to dive aside.
@export var max_rise := 0.62
@export var recover_delay := 1.3
@export var recover_seconds := 6.5
## Seconds of dissolving light before the choice appears.
@export var dissolve_seconds := 2.6
@export var body: PlayerBody

signal taken

var ratio := 0.0
var is_taken := false
## Last quiet place, and the time of day when the player stood there.
var safe_position := Vector3.INF
var safe_yaw := 0.0
var times_taken := 0

var _pending := 0.0
var _quiet := 0.0
var _by: Node3D
var _safe_check := 0.0
var _dissolve := 0.0
var _reported := -1.0


func expose(amount: float, source: Node3D) -> void:
	if is_taken or amount <= 0.0 or not body.can_move and not Game.is_in_session():
		return
	_pending = minf(_pending + amount, 1.0)
	_by = source
	_quiet = 0.0


## Where the light comes from, or Vector3.INF when nothing is burning.
func get_source() -> Vector3:
	return _by.global_position if ratio > 0.0 and _quiet < 1.0 and is_instance_valid(_by) else Vector3.INF


func save_state() -> Dictionary:
	return {"ratio": ratio, "taken": is_taken, "times": times_taken, "safe": safe_position, "safe_yaw": safe_yaw}


func load_state(state: Dictionary) -> void:
	ratio = state.get("ratio", 0.0)
	times_taken = state.get("times", 0)
	safe_position = state.get("safe", Vector3.INF)
	safe_yaw = state.get("safe_yaw", 0.0)
	_report(true)
	# The day was put away while the light had the player: it let go meanwhile.
	if state.get("taken", false):
		recover()


## Start again from the last safe place.
func recover() -> void:
	is_taken = false
	ratio = 0.0
	_pending = 0.0
	_dissolve = 0.0
	body.can_move = true
	body.stamina = 1.0
	_lens(0.0)
	_report(true)
	body.place(_best_return(), safe_yaw)


func _physics_process(delta: float) -> void:
	if is_taken:
		_dissolve = minf(_dissolve + delta / dissolve_seconds, 1.0)
		_lens(_dissolve)
		return
	var hidden := Game.world.is_sheltered(body.get_eye_position())
	if _pending > 0.0:
		var rise := minf(_pending, max_rise * delta * (0.35 if hidden else 1.0))
		_pending -= rise
		ratio = minf(ratio + rise, 1.0)
		if hidden:
			_pending = move_toward(_pending, 0.0, delta * 1.5)
	else:
		_quiet += delta
		if _quiet > recover_delay * (0.4 if hidden else 1.0):
			ratio = move_toward(ratio, 0.0, delta / recover_seconds * (1.8 if hidden else 1.0) * body.tools.refreshment())
	_report(false)
	if ratio >= 1.0:
		_take()
	else:
		_remember(delta)


func _take() -> void:
	is_taken = true
	times_taken += 1
	body.can_move = false
	body.velocity = Vector3.ZERO
	Events.player_captured.emit(_by)
	taken.emit()


func _report(force: bool) -> void:
	if force or absf(ratio - _reported) > 0.004 or (ratio == 0.0 and _reported != 0.0):
		_reported = ratio
		Events.player_exposure_changed.emit(ratio)


## Keep the newest spot where nothing was hunting the player.
func _remember(delta: float) -> void:
	_safe_check -= delta
	if _safe_check > 0.0:
		return
	_safe_check = 4.0
	var here := body.global_position
	if ratio < 0.05 and body.is_on_floor() and body.water_depth < 0.3 and Game.machines.get_threat_at(here) < 0.2:
		safe_position = here
		safe_yaw = body.view.yaw


## The machine may have moved on to that spot, so look for another if needed.
func _best_return() -> Vector3:
	var options := PackedVector3Array()
	if safe_position != Vector3.INF:
		options.append(safe_position)
	for kind: StringName in [&"shelter", &"viewpoint", &"evacuation", &"player_start"]:
		for site: SiteInfo in Game.world.get_sites(kind):
			options.append(site.position)
	var best := body.global_position
	var best_score := INF
	for option: Vector3 in options:
		var threat := Game.machines.get_threat_at(option)
		var nearest := Game.machines.get_nearest(option)
		if nearest and nearest.global_position.distance_to(option) < 90.0:
			threat += 1.0
		var score := threat * 3.0 + option.distance_to(body.global_position) / 1500.0
		if option == safe_position and threat < 0.25:
			score -= 5.0
		if score < best_score:
			best_score = score
			best = option
	best.y = Game.world.get_floor_height(best.x, best.z) + 0.1
	return best


func _lens(amount: float) -> void:
	var atmosphere := Game.weather as WeatherAtmosphere
	if atmosphere:
		atmosphere.lens.dissolve = amount
