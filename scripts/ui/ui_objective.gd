class_name UiObjective
extends VBoxContainer
## The current goal. It arrives in full, then the explanation folds away and only
## the goal itself stays, faintly.

const FULL_SECONDS := 11.0

var title := ""
var detail := ""
## Longest line in pixels.
var widest := 600.0:
	set(value):
		if widest != value:
			widest = value
			_break_lines()

var _label: Label
var _title: Label
var _detail: Label
## Holds the explanation and closes behind it, so that what stands below moves up.
var _fold := Control.new()
## Leaves, bricks and bright sky behind the words.
var _ground := UiStyle.ground(0.5)
var _shown := 0.0
var _open := 0.0


func _init() -> void:
	add_theme_constant_override(&"separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0


func _ready() -> void:
	_label = UiStyle.text("OBJECTIVE", &"UiLabel")
	_label.add_theme_color_override(&"font_color", UiStyle.color(&"accent"))
	_title = UiStyle.text("", &"UiSubheading", true)
	_detail = UiStyle.text("", &"UiSmall", true)
	_detail.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.94))
	_fold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part: Label in [_label, _title, _detail]:
		(_fold if part == _detail else self).add_child(UiStyle.halo(part, 0.6))
	add_child(_fold)
	Events.objective_changed.connect(set_goal)


func _draw() -> void:
	if not title.is_empty():
		draw_style_box(_ground, Rect2(Vector2.ZERO, size))


func set_goal(new_title: String, new_detail: String) -> void:
	if new_title == title and new_detail == detail:
		return
	var fresh := new_title != title
	title = new_title
	detail = new_detail
	if fresh:
		modulate.a = 0.0
		if not title.is_empty():
			Sfx.play_ui(&"ui_objective")
	_break_lines()
	recall()


func _break_lines() -> void:
	if _title == null:
		return
	_title.text = title
	_detail.text = detail
	UiStyle.even(_title, widest)
	UiStyle.even(_detail, widest)
	_detail.reset_size()
	queue_redraw()


## Show the whole goal again for a while.
func recall() -> void:
	_shown = FULL_SECONDS


func _process(delta: float) -> void:
	_shown -= delta
	var full := _shown > 0.0
	var wanted := 0.0 if title.is_empty() else (1.0 if full else 0.62)
	modulate.a = move_toward(modulate.a, wanted, delta / UiStyle.seconds(&"slow"))
	_open = move_toward(_open, 1.0 if full and not detail.is_empty() else 0.0, delta / UiStyle.seconds(&"slow"))
	_detail.modulate.a = _open
	_fold.custom_minimum_size.y = roundf(_detail.get_combined_minimum_size().y * smoothstep(0.0, 1.0, _open))
