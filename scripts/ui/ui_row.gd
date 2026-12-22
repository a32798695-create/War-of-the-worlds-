class_name UiRow
extends Control
## One setting. The whole row takes the focus and left/right changes the value,
## so a page of settings needs a single column of stops. Slider and choice rows
## build on this; rows draw themselves, which keeps long pages cheap.

signal changed(value: Variant)

const VALUE_WIDTH := 430.0

var caption := ""
## Explains the setting at the foot of the page.
var hint := ""

var _lit := 0.0
var _dragging := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(720.0, UiStyle.space(&"row"))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_entered.connect(grab_focus)
	focus_entered.connect(func() -> void: Sfx.play_ui(&"ui_hover"))


## Area at the right in which the value is drawn.
func value_area() -> Rect2:
	return Rect2(size.x - VALUE_WIDTH - 18.0, 0.0, VALUE_WIDTH, size.y)


## Left (-1) or right (+1). Return false when the value cannot go further.
func _step(_direction: int) -> bool:
	return false


## Enter, or the A button.
func _accept() -> void:
	if not _step(1):
		Sfx.play_ui(&"ui_reject")


## The pointer pressed or dragged at x inside value_area().
func _point(_x: float, _pressed: bool) -> void:
	pass


func _draw_value(_area: Rect2, _tint: Color) -> void:
	pass


func _gui_input(event: InputEvent) -> void:
	for direction: int in [-1, 1]:
		var action := &"ui_left" if direction < 0 else &"ui_right"
		if event.is_action_pressed(action, true):
			accept_event()
			if _step(direction):
				Sfx.play_ui(&"ui_slide")
				queue_redraw()
			elif not event.is_echo():
				Sfx.play_ui(&"ui_reject")
			return
	if event.is_action_pressed(&"ui_accept"):
		accept_event()
		_accept()
		queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var button := event as InputEventMouseButton
		_dragging = button.pressed and value_area().grow(12.0).has_point(button.position)
		if button.pressed:
			grab_focus()
			if _dragging:
				_point(button.position.x - value_area().position.x, true)
			accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion and _dragging:
		_point((event as InputEventMouseMotion).position.x - value_area().position.x, false)
		accept_event()
		queue_redraw()


func _process(delta: float) -> void:
	var lit := move_toward(_lit, 1.0 if has_focus() else 0.0, delta / UiStyle.seconds(&"fast"))
	if lit != _lit:
		_lit = lit
		queue_redraw()


func _draw() -> void:
	var accent := UiStyle.color(&"accent")
	if _lit > 0.0:
		UiStyle.draw_wash(self, Rect2(0, 0, size.x, size.y), Color(accent, 0.14 * _lit))
		draw_rect(Rect2(0, 0, 3, size.y), Color(accent, _lit))
	draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), UiStyle.color(&"line", 0.10), UiStyle.hair(self))
	var tint := UiStyle.color(&"dim").lerp(UiStyle.color(&"paper"), _lit)
	UiStyle.draw_text(self, &"body", Vector2(20.0, size.y * 0.5), caption, tint)
	_draw_value(value_area(), tint)


## Pointed ends left and right of a value; pale when there is nothing beyond.
func draw_arrows(area: Rect2, back: bool, forward: bool) -> void:
	var middle := area.get_center().y
	for side: int in [-1, 1]:
		var on := back if side < 0 else forward
		var x := area.position.x + 8.0 if side < 0 else area.end.x - 8.0
		var tint := UiStyle.color(&"accent", 0.35 + 0.65 * _lit) if on else UiStyle.color(&"faint", 0.18)
		draw_polyline(PackedVector2Array([Vector2(x - side * 7.0, middle - 8.0), Vector2(x, middle), Vector2(x - side * 7.0, middle + 8.0)]), tint, 2.4, true)
