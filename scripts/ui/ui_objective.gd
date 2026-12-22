class_name UiObjective
extends VBoxContainer
## The current goal at the top left. It arrives in full, then the explanation
## fades and only the goal itself stays, faintly.

const FULL_SECONDS := 11.0
const WIDEST := 520.0

var title := ""
var detail := ""

var _label: Label
var _title: Label
var _detail: Label
var _shown := 0.0


func _init() -> void:
	add_theme_constant_override(&"separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDEST
	modulate.a = 0.0


func _ready() -> void:
	_label = UiStyle.text("OBJECTIVE", &"UiLabel")
	_label.add_theme_color_override(&"font_color", UiStyle.color(&"accent"))
	_title = UiStyle.text("", &"UiSubheading", true)
	_detail = UiStyle.text("", &"UiSmall", true)
	_detail.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.88))
	for part: Label in [_label, _title, _detail]:
		add_child(UiStyle.halo(part))
	Events.objective_changed.connect(set_goal)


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
	_title.text = title
	_detail.text = detail
	UiStyle.even(_title, WIDEST)
	UiStyle.even(_detail, WIDEST)
	recall()


## Show the whole goal again for a while.
func recall() -> void:
	_shown = FULL_SECONDS


func _process(delta: float) -> void:
	_shown -= delta
	var full := _shown > 0.0
	var wanted := 0.0 if title.is_empty() else (1.0 if full else 0.62)
	modulate.a = move_toward(modulate.a, wanted, delta / UiStyle.seconds(&"slow"))
	_detail.modulate.a = move_toward(_detail.modulate.a, 1.0 if full else 0.0, delta / UiStyle.seconds(&"slow"))
