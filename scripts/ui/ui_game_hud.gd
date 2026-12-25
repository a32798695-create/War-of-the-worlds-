class_name UiGameHud
extends CanvasLayer
## What both games have on the screen, whoever is played: the goal and quiet notes, the compass,
## captions, the touch controls, and the pages that open on top of the world: map, pause, how it
## ended, photo mode. UiHud adds what a person needs to know, UiMachineHud what a machine does.

## Widest picture whose corners are still used.
const BAND := 2520.0
## Room at the bottom for what stands in the middle of the lower edge.
const FOOT := 128.0
## Distance to the sides of the glass under fingers. A phone's corners are round.
const SIDE := UiTouchLayouts.SIDE

var stack := UiStack.new()
var objective := UiObjective.new()

var _face := Control.new()
## What to do, who is left, and quiet notes. On the side of the walking thumb,
## where the upper part of the picture is free.
var _told := UiStyle.column(&"m")
## Where to look: compass, urgent notices.
var _ahead := UiStyle.column(&"m")
var _messages := UiMessages.new()
var _compass := UiCompass.new()
var _debug := UiDebug.new()
var _map := UiMap.new()
var _pause := UiPause.new()
var _results := UiResults.new()
var _photo := UiPhoto.new()
var _question := UiQuestion.new()
var _touch := UiTouch.new()
var _buzz := UiBuzz.new()
var _lessons := UiLessons.new()

var _fitted := Vector3i(-1, -1, -1)
var _slow := 0.0
var _ended := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_face.theme = UiStyle.THEME
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	add_child(_messages)
	_furnish()
	_face.resized.connect(_fit)
	stack.idle_mouse = Input.MOUSE_MODE_CAPTURED
	_touch.theme = UiStyle.THEME
	add_child(_touch)
	_touch.add_child(_lessons)
	_buzz.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_buzz)
	add_child(stack)
	add_child(_debug)
	_pause.chosen.connect(_on_pause_choice)
	_photo.setup(_face)
	stack.keep(_get_pages())
	stack.depth_changed.connect(_on_depth_changed)
	Events.player_spawned.connect(_meet)
	Events.session_ending.connect(_on_session_ending)
	Events.session_ready.connect(stack.update_mouse)
	if Game.player:
		_meet(Game.player)
	_fit()


# --- What each side fills in --------------------------------------------------------------------

## Put the instruments on the face.
func _furnish() -> void:
	for part: Control in [objective, _messages.notes]:
		_told.add_child(part)
	for part: Control in [_compass, _messages.urgent]:
		_hang(part)
	for part: Control in [_told, _ahead, _messages.captions]:
		_face.add_child(part)


func _get_pages() -> Array[UiScreen]:
	return [_map, _pause, _pause.settings, _results, _photo, _question]


func _meet(_player: Node3D) -> void:
	pass


## Whether the player can do anything at all now.
func _can_act() -> bool:
	return true


## Pages open and close: may whoever is played move?
func _let_act(_on: bool) -> void:
	pass


## Seconds between the end and its page.
func _get_farewell() -> float:
	return 0.4


## Below the compass, in the middle.
func _hang(part: Control) -> void:
	part.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ahead.add_child(part)


# --- The phone ------------------------------------------------------------------------------------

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
	var area := get_free_area()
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


## The part of the picture that may carry signs.
func get_free_area() -> Rect2:
	var area := UiSafe.area(_face.size)
	var edge := SIDE if UiDevice.is_touch() else UiStyle.space(&"edge") * 0.75
	var spare := maxf(area.size.x - BAND, 0.0) * 0.5
	return area.grow_individual(-edge - spare, -20.0, -edge - spare, 0.0)


func _keep_fitted() -> void:
	var now := Vector3i(UiDevice.revision, UiSafe.revision, int(Settings.get_value(&"controls", &"left_handed")))
	if now != _fitted:
		_fitted = now
		_fit()


## Places the story wants the player to go to. The story director offers them.
static func goals() -> PackedVector3Array:
	var story := Game.get_tree().get_first_node_in_group(&"story")
	return story.call(&"get_goals") if story and story.has_method(&"get_goals") else PackedVector3Array()


## The way to every goal, as marks for the compass.
func _mark_goals(from: Vector3) -> void:
	for goal: Vector3 in goals():
		var mark := UiCompass.Mark.new()
		mark.bearing = UiCompass.bearing_of(from, goal)
		mark.note = UiCompass.far(Vector2(goal.x - from.x, goal.z - from.z).length())
		_compass.marks.append(mark)


# --- Pages ----------------------------------------------------------------------------------------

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
	return stack.depth() == 0 and not _ended and _can_act() and Game.is_in_session()


func _on_depth_changed(_depth: int) -> void:
	var page := stack.top()
	# The map is read while the world goes on; every other page stops it.
	get_tree().paused = page != null and page != _map and not _runs_under(page) and not _ended
	_let_act(page == null)
	_face.visible = page == null
	_touch.open = _may_touch()


## Pages under which the world goes on although it is not the map.
func _runs_under(_page: UiScreen) -> bool:
	return false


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


func _on_session_ending() -> void:
	if _ended:
		return
	_ended = true
	stack.clear()
	_let_act(false)
	_face.visible = false
	await get_tree().create_timer(_get_farewell(), true).timeout
	if is_inside_tree():
		stack.push(_results)
