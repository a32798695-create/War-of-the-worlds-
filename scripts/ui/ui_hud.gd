class_name UiHud
extends CanvasLayer
## Everything drawn over the game while it is played, and the pages that open on
## top of it: map, pause, the choice after being taken, results, photo mode.

## Widest picture whose corners are still used.
const BAND := 2520.0
## Room at the bottom for the lines about breath and being seen.
const FOOT := 128.0
## Distance to the sides of the glass under fingers. A phone's corners are round.
const SIDE := UiTouch.SIDE

var stack := UiStack.new()
## What the player knows about the machines.
var knowledge: UiKnowledge
var objective := UiObjective.new()

var _face := Control.new()
## What to do, who is left, and quiet notes. On the side of the walking thumb,
## where the upper part of the picture is free.
var _told := UiStyle.column(&"m")
## Where to look: compass, urgent notices, the gauge while it is read.
var _ahead := UiStyle.column(&"m")
var _messages := UiMessages.new()
var _glasses := UiGlasses.new()
var _compass := UiCompass.new()
var _meters := UiMeters.new()
var _prompt := UiPrompt.new()
var _supplies := UiSupplies.new()
var _people := UiPeople.new()
var _reading := UiReading.new()
var _debug := UiDebug.new()
var _map := UiMap.new()
var _pause := UiPause.new()
var _capture := UiCapture.new()
var _results := UiResults.new()
var _photo := UiPhoto.new()
var _question := UiQuestion.new()
var _touch := UiTouch.new()
var _lessons := UiLessons.new()

var _player: PlayerBody
var _fitted := Vector3i(-1, -1, -1)
var _slow := 0.0
var _ended := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_face.theme = UiStyle.THEME
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	_face.add_child(_glasses)
	_face.add_child(_meters)
	add_child(_messages)
	for part: Control in [objective, _people, _messages.notes]:
		_told.add_child(part)
	for part: Control in [_compass, _messages.urgent, _reading]:
		part.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_ahead.add_child(part)
	for part: Control in [_told, _ahead, _messages.captions, _prompt, _supplies]:
		_face.add_child(part)
	_face.resized.connect(_fit)
	stack.idle_mouse = Input.MOUSE_MODE_CAPTURED
	_touch.theme = UiStyle.THEME
	add_child(_touch)
	_touch.add_child(_lessons)
	add_child(stack)
	add_child(_debug)
	_pause.chosen.connect(_on_pause_choice)
	_capture.chosen.connect(_on_capture_choice)
	_photo.setup(_face)
	stack.keep([_map, _pause, _pause.settings, _capture, _results, _photo, _question])
	stack.depth_changed.connect(_on_depth_changed)
	Events.player_spawned.connect(_meet)
	Events.session_ending.connect(_on_session_ending)
	Events.session_ready.connect(stack.update_mouse)
	if Game.player:
		_meet(Game.player)
	_fit()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A phone takes the screen away without asking, and its back gesture stands for
## the Escape key.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			step_away()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()


## The player looks elsewhere: take the fingers off and let the world wait.
func step_away() -> void:
	_touch.let_go()
	if _ended or not Game.is_in_session() or get_tree().paused:
		return
	if stack.top() == _map:
		stack.pop()
	if stack.depth() == 0:
		stack.push(_pause)


func go_back() -> void:
	if stack.top():
		stack.top().cancel()
	elif not _ended and Game.is_in_session():
		stack.push(_pause)


## Everything stays on the free part of the glass, and on very wide screens within
## reach of the eye. Under left-handed fingers the sides swap.
func _fit() -> void:
	var area := UiSafe.area(_face.size)
	var edge := SIDE if UiDevice.is_touch() else UiStyle.space(&"edge") * 0.75
	var spare := maxf(area.size.x - BAND, 0.0) * 0.5
	area = area.grow_individual(-edge - spare, -20.0, -edge - spare, 0.0)
	var middle := _face.size.x * 0.5
	var wide := _compass.get_combined_minimum_size().x
	var column := minf(middle - wide * 0.5 - area.position.x - 24.0, 720.0)
	var mirrored := UiDevice.is_touch() and bool(Settings.get_value(&"controls", &"left_handed"))
	_told.position = Vector2(area.end.x - column if mirrored else area.position.x, area.position.y + 12.0)
	_told.size = Vector2(column, 0.0)
	objective.widest = column
	_messages.note_width = column - 24.0
	_ahead.position = Vector2(middle - 520.0, area.position.y)
	_ahead.size = Vector2(1040.0, 0.0)
	# Captions keep clear of the thumbs on both sides.
	_messages.caption_width = clampf(_face.size.x - 1000.0, 920.0, 1280.0)
	var captions := _messages.captions
	captions.position = Vector2(middle - _messages.caption_width * 0.5 - 40.0, area.end.y - FOOT - 400.0)
	captions.size = Vector2(_messages.caption_width + 80.0, 400.0)
	_prompt.position = Vector2(middle - 500.0, _face.size.y * 0.62)
	_prompt.size = Vector2(1000.0, 60.0)
	var least := _supplies.get_combined_minimum_size()
	_supplies.position = area.end - least - Vector2(0.0, 24.0)
	_supplies.size = least


func _keep_fitted() -> void:
	var now := Vector3i(UiDevice.revision, UiSafe.revision, int(Settings.get_value(&"controls", &"left_handed")))
	if now != _fitted:
		_fitted = now
		_fit()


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
	# The touch controls say the same things on their buttons.
	_supplies.visible = not UiDevice.is_touch()
	_prompt.visible = not UiDevice.is_touch()
	_meters.stamina = _player.stamina
	_meters.winded = _player.winded
	_meters.exposure = _player.exposure.ratio
	_meters.has_target = not _player.reach.prompt.is_empty()
	_meters.show_dot = bool(Settings.get_value(&"gameplay", &"crosshair")) and _player.view.zoom < 0.4
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.1
		_meters.threat = Game.machines.get_threat_at(_player.global_position)
		_meters.visibility = _player.get_detectability()
		_mark_compass()
	_point_at_beam()
	_glasses.update(delta, _player.view.zoom, _player.view.camera.fov)
	_meters.update(delta)
	_prompt.update(delta, _player.reach.prompt, _player.reach.progress)
	_reading.update(delta, _player.reach.target, _player.reach.progress)
	_compass.heading = fposmod(-rad_to_deg(_player.view.yaw), 360.0)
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
	for goal: Vector3 in goals():
		var mark := UiCompass.Mark.new()
		mark.bearing = UiCompass.bearing_of(from, goal)
		mark.note = UiCompass.far(Vector2(goal.x - from.x, goal.z - from.z).length())
		_compass.marks.append(mark)


## Places the story wants the player to go to. The story director offers them.
static func goals() -> PackedVector3Array:
	var story := Game.get_tree().get_first_node_in_group(&"story")
	return story.call(&"get_goals") if story and story.has_method(&"get_goals") else PackedVector3Array()


func _point_at_beam() -> void:
	var beam := _player.exposure.get_source()
	_meters.has_source = beam != Vector3.INF
	if _meters.has_source:
		var to := beam - _player.global_position
		_meters.source = angle_difference(-_player.view.yaw, atan2(to.x, -to.z))


func _unhandled_input(event: InputEvent) -> void:
	if _ended or not Game.is_in_session():
		return
	if event.is_action_pressed(&"pause") and stack.depth() == 0:
		_handled()
		stack.push(_pause)
	elif event.is_action_pressed(&"map"):
		if stack.top() == _map:
			_handled()
			stack.pop()
		elif stack.depth() == 0:
			_handled()
			stack.push(_map)
	elif event.is_action_pressed(&"photo_mode") and stack.depth() == 0:
		_handled()
		stack.push(_photo)
	elif event.is_action_pressed(&"debug_skip") and OS.is_debug_build():
		_handled()
		skip_ahead()


func _handled() -> void:
	get_viewport().set_input_as_handled()


## Jump to the next stage of the event; starts it if it has not begun.
static func skip_ahead() -> void:
	var event := Emergence.primary
	if event == null:
		(Game.session as GameSession).begin_emergence()
	elif event.is_running():
		event.skip_to((event.phase + 1) as EmergenceEvent.Phase)


## The thumbs steer only while no page is open and the player can act.
func _may_touch() -> bool:
	return stack.depth() == 0 and not _ended and _player != null and not _player.exposure.is_taken and Game.is_in_session()


func _on_depth_changed(_depth: int) -> void:
	var page := stack.top()
	# The map is read while the world goes on; every other page stops it.
	get_tree().paused = page != null and page != _map and page != _capture and not _ended
	if _player:
		_player.can_move = page == null and not _player.exposure.is_taken
	_face.visible = page == null
	_touch.open = _may_touch()


func _on_pause_choice(id: StringName) -> void:
	match id:
		&"resume":
			stack.pop()
		&"map":
			stack.pop()
			stack.push(_map)
		&"settings":
			stack.push(_pause.settings)
		&"photo":
			stack.pop()
			stack.push(_photo)
		&"begin", &"skip":
			stack.pop()
			skip_ahead()
		&"restart":
			_question.ask("Start this chapter again?", "What you have done since it began is lost.", "Go on", "Start again",
					func() -> void: UiLoading.begin(get_tree(), Game.chapter))
			stack.push(_question)
		&"leave":
			_question.ask("Leave for the main menu?", "The day is kept. You can go on with it later.", "Stay", "Leave", Game.return_to_menu)
			stack.push(_question)


func _on_taken() -> void:
	# Let the light have its moment before asking anything.
	await get_tree().create_timer(_player.exposure.dissolve_seconds + 0.5, false).timeout
	if _ended or not _player.exposure.is_taken:
		return
	stack.clear()
	stack.push(_capture)


func _on_capture_choice(id: StringName) -> void:
	if id == &"again":
		_player.exposure.recover()
		stack.clear()
	else:
		Game.end_session(&"captured")


func _on_session_ending() -> void:
	if _ended:
		return
	_ended = true
	stack.clear()
	_player.can_move = false
	_face.visible = false
	await get_tree().create_timer(1.6 if Game.outcome == &"escaped" else 0.4, true).timeout
	stack.push(_results)
