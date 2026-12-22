class_name UiEntry
extends Button
## One line of a menu. Focus slides it to the right and lights a lamp-coloured
## tick; the pointer moves the focus, so there is only ever one highlight.

@export var caption := "":
	set(value):
		caption = value
		accessibility_name = value
		_measure()
## Smaller text at the right edge, e.g. a time of day.
@export var note := "":
	set(value):
		note = value
		_measure()
## A second line below the caption.
@export var detail := "":
	set(value):
		detail = value
		_measure()
@export var style: StringName = &"entry"
## Dark letters, for the page that stands on white light.
@export var on_light := false

var _lit := 0.0
var _press := 0.0


static func make(text_: String, on_press: Callable, note_ := "", detail_ := "") -> UiEntry:
	var entry := UiEntry.new()
	entry.caption = text_
	entry.note = note_
	entry.detail = detail_
	entry.pressed.connect(on_press)
	return entry


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_entered.connect(func() -> void:
		if not disabled:
			grab_focus())
	focus_entered.connect(func() -> void: Sfx.play_ui(&"ui_hover"))
	pressed.connect(func() -> void:
		_press = 1.0
		Sfx.play_ui(&"ui_press"))


func _measure() -> void:
	var wide := UiStyle.text_width(style, caption) + 70.0
	if not note.is_empty():
		wide += UiStyle.text_width(&"label", note) + 30.0
	custom_minimum_size = Vector2(wide, UiStyle.font_size(style) + (24.0 if detail.is_empty() else 54.0))
	queue_redraw()


func _process(delta: float) -> void:
	var goal := 1.0 if has_focus() and not disabled else 0.0
	var speed := delta / UiStyle.seconds(&"fast")
	var lit := move_toward(_lit, goal, speed)
	var press := move_toward(_press, 0.0, delta * 4.0)
	if lit != _lit or press != _press:
		_lit = lit
		_press = press
		queue_redraw()


func _draw() -> void:
	var ease_ := 1.0 - pow(1.0 - _lit, 3.0)
	var accent := UiStyle.color(&"accent")
	if ease_ > 0.0:
		UiStyle.draw_wash(self, Rect2(0, 0, size.x * 0.85, size.y), Color(accent, (0.34 if on_light else 0.17) * ease_ + 0.3 * _press))
		var tall := size.y * ease_
		draw_rect(Rect2(0, (size.y - tall) * 0.5, 4, tall), accent)
	var tint := UiStyle.color(&"dim").lerp(UiStyle.color(&"paper"), ease_)
	if on_light:
		tint = UiStyle.color(&"ink", 0.55 + 0.45 * ease_)
	if disabled:
		tint = UiStyle.color(&"faint")
	var x := 22.0 + 12.0 * ease_
	var middle := size.y * 0.5 if detail.is_empty() else UiStyle.font_size(style) * 0.5 + 10.0
	UiStyle.draw_text(self, style, Vector2(x, middle), caption, tint)
	if not detail.is_empty():
		UiStyle.draw_text(self, &"small", Vector2(x, size.y - 23.0), detail, Color(tint, 0.62 + 0.2 * ease_))
	if not note.is_empty():
		UiStyle.draw_text(self, &"label", Vector2(0, middle), note, Color(tint, 0.6 + 0.4 * ease_), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 20.0)
