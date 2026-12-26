class_name UiHud
extends UiGameHud
## Everything drawn over the game while a person is played: breath, being seen, what can be used,
## what the machines were last seen doing, and the choice after being taken.

## What the player knows about the machines.
var knowledge: UiKnowledge

var _glasses := UiGlasses.new()
var _meters := UiMeters.new()
var _prompt := UiPrompt.new()
var _supplies := UiSupplies.new()
var _people := UiPeople.new()
var _reading := UiReading.new()
var _dash := UiDash.new()
var _capture := UiCapture.new()

var _player: PlayerBody


func _furnish() -> void:
	_face.add_child(_glasses)
	_face.add_child(_meters)
	super()
	_told.add_child(_people)
	_told.move_child(_people, 1)
	_hang(_reading)
	for part: Control in [_prompt, _supplies, _dash]:
		_face.add_child(part)
	_capture.chosen.connect(_on_capture_choice)


func _get_pages() -> Array[UiScreen]:
	return [_map, _pause, _pause.settings, _capture, _results, _photo, _question]


func _fit() -> void:
	super()
	var area := get_free_area()
	var middle := _face.size.x * 0.5
	_prompt.position = Vector2(middle - 500.0, _face.size.y * 0.62)
	_prompt.size = Vector2(1000.0, 60.0)
	var least := _supplies.get_combined_minimum_size()
	_supplies.position = area.end - least - Vector2(0.0, 24.0)
	_supplies.size = least
	_dash.fit(area, middle)


func _meet(player: Node3D) -> void:
	_player = player as PlayerBody
	if _player == null:
		return
	knowledge = _player.knowledge
	_map.setup(knowledge, objective)
	_supplies.watch(_player.tools)
	_touch.watch(_player)
	_lessons.watch(_player, _touch)
	_player.exposure.taken.connect(_on_taken)


func _can_act() -> bool:
	return _player != null and not _player.exposure.is_taken


func _let_act(on: bool) -> void:
	if _player:
		_player.can_move = on and not _player.exposure.is_taken


func _runs_under(page: UiScreen) -> bool:
	return page == _capture


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _player == null:
		return
	knowledge.update(delta)
	_keep_fitted()
	# Nothing to read while the light takes over.
	_face.modulate.a = move_toward(_face.modulate.a, 0.0 if _player.exposure.is_taken else 1.0, delta * 1.8)
	_touch.open = _may_touch()
	var drives := Game.vehicles.get_driven() != null
	# The touch controls say the same things on their buttons.
	_supplies.visible = not UiDevice.is_touch() and not drives
	_prompt.visible = not UiDevice.is_touch()
	_meters.stamina = 1.0 if drives else _player.stamina
	_meters.winded = _player.winded and not drives
	_meters.exposure = _player.exposure.ratio
	_meters.has_target = not _player.reach.prompt.is_empty()
	_meters.show_dot = bool(Settings.get_value(&"gameplay", &"crosshair")) and _player.view.zoom < 0.4 and not drives
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.1
		_meters.threat = Game.machines.get_threat_at(_player.global_position)
		_meters.visibility = _player.get_detectability()
		_mark_compass()
	_point_at_beam()
	_glasses.update(delta, _player.view.zoom, _player.view.camera.fov)
	_meters.update(delta)
	var offer := Game.vehicles.get_offer() if not drives and _player.reach.prompt.is_empty() else null
	if offer:
		_prompt.update(delta, "Get in", 0.0, &"vehicle")
	else:
		_prompt.update(delta, _player.reach.prompt, _player.reach.progress)
	_reading.update(delta, _player.reach.target, _player.reach.progress)
	_dash.update(delta)
	_compass.heading = fposmod(-rad_to_deg(Game.view.yaw if drives and Game.view else _player.view.yaw), 360.0)
	_compass.queue_redraw()
	# The light has found the player: put the map away.
	if _player.exposure.ratio > 0.08 and stack.top() == _map:
		stack.pop()


func _mark_compass() -> void:
	var from := _player.global_position
	_compass.marks.clear()
	for machine: Node3D in knowledge.machines:
		var known := knowledge.certainty(machine)
		var mark := UiCompass.Mark.new()
		mark.bearing = UiCompass.bearing_of(from, knowledge.machines[machine].position)
		mark.tint = &"cold"
		mark.danger = true
		mark.strength = 0.25 + 0.75 * known
		mark.scale = lerpf(1.6, 1.0, clampf(from.distance_to(knowledge.machines[machine].position) / 800.0, 0.0, 1.0))
		_compass.marks.append(mark)
	_mark_goals(from)


func _point_at_beam() -> void:
	var beam := _player.exposure.get_source()
	_meters.has_source = beam != Vector3.INF
	if _meters.has_source:
		var to := beam - _player.global_position
		_meters.source = angle_difference(-_player.view.yaw, atan2(to.x, -to.z))


func _on_taken() -> void:
	# Let the light have its moment before asking anything.
	await get_tree().create_timer(_player.exposure.dissolve_seconds + 0.5, false).timeout
	if not is_inside_tree() or _ended or not is_instance_valid(_player) or not _player.exposure.is_taken:
		return
	stack.clear()
	stack.push(_capture)


func _on_capture_choice(id: StringName) -> void:
	if id == &"again":
		_player.exposure.recover()
		stack.clear()
	else:
		Game.end_session(&"captured")


func _get_farewell() -> float:
	return 1.6 if Game.outcome == &"escaped" else 0.4
