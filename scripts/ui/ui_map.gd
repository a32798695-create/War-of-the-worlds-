class_name UiMap
extends UiScreen
## The map: where the player is, the towns, the ways out, and the machines the
## player knows of. The world goes on while it is open.

const MATERIAL: Shader = preload("res://scenes/ui/materials/map.gdshader")
const ZOOM := Vector2(0.35, 7.0)

var _knowledge: UiKnowledge
var _objective: UiObjective
var _survey: UiMapSurvey
var _sheet := ColorRect.new()
var _marks := UiMapMarks.new()
var _place: Label
var _clock_text: Label
var _goal: Label
var _centre := Vector2.ZERO
## Metres per pixel, now and wanted.
var _scale := 1.6
var _goal_scale := 1.6
var _dragging := false


func setup(knowledge: UiKnowledge, objective: UiObjective) -> void:
	_knowledge = knowledge
	_objective = objective


func _ready() -> void:
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = MATERIAL
	_sheet.material = paint
	add_child(_sheet)
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.gui_input.connect(_on_sheet_input)
	add_child(_marks)
	add_child(UiStyle.shade(0.46, 0.72))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 560.0
	frame.add_child(page)
	page.add_child(UiStyle.text("Corrow Valley", &"UiHeading"))
	_place = UiStyle.text("", &"UiBody", true)
	page.add_child(_place)
	_clock_text = UiStyle.text("", &"UiStrong")
	page.add_child(_clock_text)
	page.add_child(UiStyle.gap(12))
	_goal = UiStyle.text("", &"UiSmall", true)
	page.add_child(_goal)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	page.add_child(UiMapMarks.Legend.new())
	page.add_child(UiStyle.gap(12))
	page.add_child(UiHints.make([[&"map", "Close"], [&"ui_accept", "Where am I"], [&"zoom_in", "Closer"], [&"zoom_out", "Wider"]]))


func _first_focus() -> Control:
	return _marks


func _opened() -> void:
	Sfx.play_ui(&"map_open")
	var at := Game.player.global_position if Game.player else Vector3.ZERO
	_centre = Vector2(at.x, at.z)
	_marks.knowledge = _knowledge
	var paint := _sheet.material as ShaderMaterial
	paint.set_shader_parameter(&"half_extent", Game.world.get_half_extent())
	var picture := Game.world.get_map_texture()
	paint.set_shader_parameter(&"has_picture", picture != null)
	if picture:
		paint.set_shader_parameter(&"picture", picture)
	elif _survey == null:
		_survey = UiMapSurvey.new()
	_objective.recall()


func _closed() -> void:
	Sfx.play_ui(&"map_close")


func cancel() -> void:
	close_requested.emit()


func _process(delta: float) -> void:
	super(delta)
	if not is_open:
		return
	var paint := _sheet.material as ShaderMaterial
	if _survey and _survey.advance():
		paint.set_shader_parameter(&"survey", _survey.texture)
		paint.set_shader_parameter(&"plotted", _survey.progress())
		_marks.roads = _survey.roads
	var push := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	push += Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	_centre += push * 900.0 * _scale * delta
	_scale = lerpf(_scale, _goal_scale, 1.0 - exp(-delta * 12.0))
	var half := Game.world.get_half_extent()
	_centre = _centre.clampf(-half, half)
	# The sheet's middle sits right of the text column.
	var offset := Vector2(size.x * 0.11, 0.0)
	var middle := _centre - offset * _scale
	paint.set_shader_parameter(&"centre", middle)
	paint.set_shader_parameter(&"metres_per_pixel", _scale)
	paint.set_shader_parameter(&"sheet_size", size)
	_marks.centre = middle
	_marks.metres_per_pixel = _scale
	_marks.queue_redraw()
	if Game.player:
		_place.text = UiPause.whereabouts(Game.player.global_position)
	_clock_text.text = UiPause.clock(Game.weather.get_time_of_day())
	_goal.text = _objective.title + ("\n" + _objective.detail if not _objective.detail.is_empty() else "")


func _on_sheet_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
		elif button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(0.82 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.22, button.position)
	elif event is InputEventMouseMotion and _dragging:
		_centre -= (event as InputEventMouseMotion).relative * _scale


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or is_covered:
		return
	var used := true
	if event.is_action_pressed(&"ui_accept") and Game.player:
		_centre = Vector2(Game.player.global_position.x, Game.player.global_position.z)
	elif event is InputEventJoypadButton and event.is_pressed() and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_zoom(0.72 if (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER else 1.38, size * 0.5)
	elif event is InputEventKey and event.is_action_pressed(&"zoom_in"):
		_zoom(0.72, size * 0.5)
	elif event is InputEventKey and event.is_action_pressed(&"zoom_out"):
		_zoom(1.38, size * 0.5)
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


## Zoom towards a point, so what is under the pointer stays there.
func _zoom(factor: float, towards: Vector2) -> void:
	var before := _goal_scale
	_goal_scale = clampf(_goal_scale * factor, ZOOM.x, ZOOM.y)
	_centre += (towards - size * 0.5 - Vector2(size.x * 0.11, 0.0)) * (before - _goal_scale)
