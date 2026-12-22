class_name UiRow
extends Control
## One setting. The whole row takes the focus and left/right changes the value,
## so a page of settings needs a single column of stops. Slider and choice rows
## build on this; rows draw themselves, which keeps long pages cheap.
##
## A finger that comes down on a row may still want to pull the list, so nothing
## changes before it has either gone sideways or left again.

signal changed(value: Variant)

const VALUE_WIDTH := 640.0
const SLOP := 18.0

var caption := ""
## Explains the setting at the foot of the page.
var hint := ""

var _lit := 0.0
var _dragging := false
## Where a finger came down inside the value, or INF.
var _finger_from := Vector2.INF


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(1100.0, UiStyle.space(&"row"))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_entered.connect(grab_focus)
	focus_entered.connect(func() -> void: Sfx.play_ui(&"ui_hover"))


## Area at the right in which the value is drawn.
func value_area() -> Rect2:
	return Rect2(size.x - VALUE_WIDTH - 24.0, 0.0, VALUE_WIDTH, size.y)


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


## Whether pulling sideways changes the value.
func _slides() -> bool:
	return false


func _draw_value(_area: Rect2, _tint: Color) -> void:
	pass


func _notification(what: int) -> void:
	# The list moves under the finger: it did not mean this row.
	if what == NOTIFICATION_SCROLL_BEGIN:
		_finger_from = Vector2.INF
		_dragging = false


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
	elif event is InputEventMouse:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			_follow_finger(event as InputEventMouse)
		else:
			_follow_mouse(event as InputEventMouse)


func _follow_mouse(event: InputEventMouse) -> void:
	var button := event as InputEventMouseButton
	var x := event.position.x - value_area().position.x
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed and value_area().grow(12.0).has_point(button.position)
		if button.pressed:
			grab_focus()
			if _dragging:
				_point(x, true)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_point(x, false)
		accept_event()
	queue_redraw()


func _follow_finger(event: InputEventMouse) -> void:
	var button := event as InputEventMouseButton
	var x := event.position.x - value_area().position.x
	if button and button.pressed:
		grab_focus()
		_dragging = false
		_finger_from = button.position if value_area().grow(20.0).has_point(button.position) else Vector2.INF
	elif _finger_from == Vector2.INF:
		return
	elif button:
		if not _dragging:
			_point(x, true)
		_finger_from = Vector2.INF
		_dragging = false
	elif _slides():
		var way := event.position - _finger_from
		_dragging = _dragging or (absf(way.x) > SLOP and absf(way.x) > absf(way.y))
		if _dragging:
			_point(x, false)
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
		draw_rect(Rect2(0, 0, 5, size.y), Color(accent, _lit))
	draw_line(Vector2(0, size.y - 1.0), Vector2(size.x, size.y - 1.0), UiStyle.color(&"line", 0.12), UiStyle.hair(self) * 1.5)
	var tint := UiStyle.color(&"paper", 0.84).lerp(UiStyle.color(&"paper"), _lit)
	UiStyle.draw_text(self, &"body", Vector2(26.0, size.y * 0.5), caption, tint)
	_draw_value(value_area(), tint)


## Pointed ends left and right of a value; pale when there is nothing beyond.
func draw_arrows(area: Rect2, back: bool, forward: bool) -> void:
	var middle := area.get_center().y
	for side: int in [-1, 1]:
		var on := back if side < 0 else forward
		var x := area.position.x + 30.0 if side < 0 else area.end.x - 30.0
		var tint := UiStyle.color(&"accent", 0.55 + 0.45 * _lit) if on else UiStyle.color(&"faint", 0.18)
		draw_polyline(PackedVector2Array([Vector2(x - side * 12.0, middle - 15.0), Vector2(x, middle), Vector2(x - side * 12.0, middle + 15.0)]), tint, 4.0, true)
