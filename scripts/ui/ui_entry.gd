class_name UiEntry
extends Button
## One line of a menu. Focus slides it to the right and lights a lamp-coloured
## tick; the pointer moves the focus, so there is only ever one highlight.

@export var caption := "":
	set(value):
		caption = value
		accessibility_name = value
		_measure()
## Smaller text at the right edge, e.g. a time of day. In a frame it stands below.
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
## Stays lit while it has the focus also under fingers: one of a list to pick from.
@export var is_pick := false
## A frame around it and the words in the middle: the one thing to do on a page.
@export var framed := false
## The frame of an answer that is not the recommended one.
@export var quiet := false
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
		if not disabled and focus_mode != Control.FOCUS_NONE:
			grab_focus())
	focus_entered.connect(func() -> void: Sfx.play_ui(&"ui_hover"))
	pressed.connect(func() -> void:
		_press = 1.0
		Sfx.play_ui(&"ui_press"))


func _measure() -> void:
	var wide := UiStyle.text_width(style, caption) + 70.0
	if not note.is_empty():
		wide += UiStyle.text_width(&"label", note) + 30.0
	custom_minimum_size = Vector2(maxf(wide, custom_minimum_size.x), maxf(UiStyle.space(&"entry"), UiStyle.font_size(style) + (24.0 if detail.is_empty() else 74.0)))
	queue_redraw()


func _process(delta: float) -> void:
	# A finger leaves no highlight behind: only what it holds, or what it picked.
	var on := has_focus() if is_pick or not UiDevice.is_touch() else is_pressed()
	var goal := 1.0 if on and not disabled else 0.0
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
	if framed:
		var box := Rect2(Vector2(2, 12), size - Vector2(4, 24))
		var line := size.y * 0.5 - (0.0 if note.is_empty() else 21.0)
		if on_light:
			draw_rect(box, UiStyle.color(&"ink", 0.05 + 0.10 * ease_ + 0.12 * _press))
			draw_rect(box, UiStyle.color(&"ink", 0.45 if quiet else 0.85), false, 3.0)
			UiStyle.draw_text(self, style, Vector2(0, line), caption, UiStyle.color(&"ink", 0.92), HORIZONTAL_ALIGNMENT_CENTER, size.x)
			return
		draw_rect(box, Color(UiStyle.color(&"ink"), 0.55))
		draw_rect(box, Color(accent, 0.22 * ease_ + 0.3 * _press))
		draw_rect(box, UiStyle.color(&"dim").lerp(accent, ease_) if quiet else accent, false, 3.0)
		UiStyle.draw_text(self, style, Vector2(0, line), caption, UiStyle.color(&"paper"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UiStyle.draw_text(self, &"label", Vector2(0, line + 48.0), note, UiStyle.color(&"paper", 0.8), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	if ease_ > 0.0:
		UiStyle.draw_wash(self, Rect2(0, 0, size.x * 0.85, size.y), Color(accent, (0.34 if on_light else 0.17) * ease_ + 0.3 * _press))
		var tall := size.y * ease_
		draw_rect(Rect2(0, (size.y - tall) * 0.5, 6, tall), accent)
	# Nothing leads the eye to a line by hovering over it on a phone, so all can be read.
	var rest := UiStyle.color(&"paper", 0.84 if is_pick else 0.92) if UiDevice.is_touch() else UiStyle.color(&"dim")
	var tint := rest.lerp(UiStyle.color(&"paper"), ease_)
	if on_light:
		tint = UiStyle.color(&"ink", 0.62 + 0.38 * ease_)
	if disabled:
		tint = UiStyle.color(&"faint")
	var x := 22.0 + 12.0 * ease_
	var middle := size.y * 0.5 if detail.is_empty() else size.y * 0.5 - 24.0
	UiStyle.draw_text(self, style, Vector2(x, middle), caption, tint)
	if not detail.is_empty():
		UiStyle.draw_text(self, &"small", Vector2(x, size.y * 0.5 + 32.0), detail, Color(tint, 0.66 + 0.2 * ease_))
	if not note.is_empty():
		UiStyle.draw_text(self, &"label", Vector2(0, middle), note, Color(tint, 0.6 + 0.4 * ease_), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 20.0)
