class_name UiHud
extends CanvasLayer
## Everything drawn over the game while it is played, and the pages that open on
## top of it: map, pause, the choice after being taken, results, photo mode.

const BAND := 1880.0

var stack := UiStack.new()
var knowledge := UiKnowledge.new()
var objective := UiObjective.new()

var _face := Control.new()
var _band := Control.new()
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

var _player: PlayerBody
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
	_face.add_child(_band)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.resized.connect(_fit)
	_put(_compass, Vector2(0.5, 0.0), Vector2(0.5, 0.0), Vector2(0, 26))
	_put(objective, Vector2.ZERO, Vector2.ZERO, Vector2(0, 40))
	_put(_people, Vector2(1, 0), Vector2(1, 0), Vector2(0, 40))
	_put(_prompt, Vector2(0.5, 0.62), Vector2(0.5, 0.0), Vector2.ZERO)
	_put(_supplies, Vector2.ONE, Vector2.ONE, Vector2(0, -44))
	_put(_reading, Vector2(0.5, 1.0), Vector2(0.5, 1.0), Vector2(0, -120))
	var messages := UiMessages.new()
	_band.add_child(messages)
	stack.idle_mouse = Input.MOUSE_MODE_CAPTURED
	add_child(stack)
	add_child(_debug)
	_map.setup(knowledge, objective)
	_pause.chosen.connect(_on_pause_choice)
	_capture.chosen.connect(_on_capture_choice)
	_photo.setup(_face)
	stack.keep([_map, _pause, _pause.settings, _capture, _results, _photo])
	stack.depth_changed.connect(_on_depth_changed)
	Events.player_spawned.connect(_meet)
	Events.session_ending.connect(_on_session_ending)
	Events.session_ready.connect(stack.update_mouse)
	if Game.player:
		_meet(Game.player)
	_fit()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Anchor a part inside the band. corner is where on the part the anchor holds.
func _put(part: Control, anchor: Vector2, corner: Vector2, offset: Vector2) -> void:
	_band.add_child(part)
	part.anchor_left = anchor.x
	part.anchor_right = anchor.x
	part.anchor_top = anchor.y
	part.anchor_bottom = anchor.y
	part.grow_horizontal = Control.GROW_DIRECTION_BOTH if corner.x == 0.5 else (Control.GROW_DIRECTION_BEGIN if corner.x > 0.5 else Control.GROW_DIRECTION_END)
	part.grow_vertical = Control.GROW_DIRECTION_BEGIN if corner.y > 0.5 else Control.GROW_DIRECTION_END
	var least := part.get_combined_minimum_size()
	part.offset_left = offset.x - least.x * corner.x
	part.offset_right = offset.x + least.x * (1.0 - corner.x)
	part.offset_top = offset.y - least.y * corner.y
	part.offset_bottom = offset.y + least.y * (1.0 - corner.y)


## Keep the corners within reach of the eye on very wide screens.
func _fit() -> void:
	var wide := minf(_face.size.x - 2.0 * UiStyle.space(&"edge") * 0.8, BAND)
	_band.position = Vector2((_face.size.x - wide) * 0.5, 0.0)
	_band.size = Vector2(wide, _face.size.y)


func _meet(player: Node3D) -> void:
	_player = player as PlayerBody
	if _player == null:
		return
	_supplies.watch(_player.tools)
	_player.exposure.taken.connect(_on_taken)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	knowledge.update(delta)
	if _player == null:
		return
	# Nothing to read while the light takes over.
	_face.modulate.a = move_toward(_face.modulate.a, 0.0 if _player.exposure.is_taken else 1.0, delta * 1.8)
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


func _on_depth_changed(_depth: int) -> void:
	var page := stack.top()
	# The map is read while the world goes on; every other page stops it.
	get_tree().paused = page != null and page != _map and page != _capture and not _ended
	if _player:
		_player.can_move = page == null and not _player.exposure.is_taken
	_face.visible = page == null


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
			get_tree().paused = false
			UiLoading.begin(get_tree(), Game.chapter)
		&"leave":
			get_tree().paused = false
			Game.end_session(&"quit")
			Game.return_to_menu()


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
	if _ended or Game.outcome == &"quit":
		return
	_ended = true
	stack.clear()
	_player.can_move = false
	_face.visible = false
	await get_tree().create_timer(1.6 if Game.outcome == &"escaped" else 0.4, true).timeout
	stack.push(_results)
