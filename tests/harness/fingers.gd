class_name Fingers
extends RefCounted
## Fingers on the glass of a phone, for tools. They touch the places where the controls really are, and
## go into the engine as a phone sends them; nothing here presses an action or calls a function of the
## game.

## The fingers that do one thing all the time: walk or steer, look, press.
enum { WALK, LOOK, PRESS, OTHER }

## Pixels a second a thumb slides when it looks around.
const PACE := 1500.0

var _main: BothSides
var _where: Dictionary[int, Vector2] = {}
var _screen_scale := Transform2D.IDENTITY


func _init(main: BothSides) -> void:
	_main = main


## The first touch only tells the game that it is played with fingers.
func wake() -> void:
	put(OTHER, Vector2(6, 6))
	lift(OTHER)


# --- One finger ------------------------------------------------------------------------------------------------

func put(index: int, at: Vector2) -> void:
	_where[index] = at
	_send(index, at, true)


func slide(index: int, to: Vector2) -> void:
	if not _where.has(index):
		put(index, to)
		return
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _on_glass(to)
	event.relative = _on_glass(to) - _on_glass(_where[index])
	_where[index] = to
	Input.parse_input_event(event)


func lift(index: int) -> void:
	if _where.has(index):
		_send(index, _where[index], false)
		_where.erase(index)


func lift_all() -> void:
	for index: int in _where.keys():
		lift(index)


func is_down(index: int) -> bool:
	return _where.has(index)


func _send(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _on_glass(at)
	event.pressed = down
	Input.parse_input_event(event)


## From the coordinates of the design to those of the screen.
func _on_glass(at: Vector2) -> Vector2:
	return _main.get_viewport().get_final_transform() * at


# --- Pages -----------------------------------------------------------------------------------------------------

func find_control(kind: String, fits: Callable) -> Control:
	for node in _main.get_tree().root.find_children("*", kind, true, false):
		var control := node as Control
		if control and control.is_visible_in_tree() and control.mouse_filter != Control.MOUSE_FILTER_IGNORE and _is_clear(control) and fits.call(control):
			return control
	return null


## An entry or button of a page with these words.
func find_words(words: String) -> Control:
	return find_control("Button", func(c: Control) -> bool: return c.accessibility_name == words)


## Not faded, and not on a page that lies under another one.
func _is_clear(control: Control) -> bool:
	var seen := 1.0
	var node: Node = control
	while node is CanvasItem:
		seen *= (node as CanvasItem).modulate.a
		if node is UiScreen and (not (node as UiScreen).is_open or (node as UiScreen).is_covered):
			return false
		node = node.get_parent()
	return seen > 0.5


func tap_control(control: Control) -> void:
	var at := control.get_global_transform_with_canvas() * (control.size * 0.5)
	var area := _main.get_viewport().get_visible_rect()
	_main.expect(area.has_point(at), "\"%s\" is on the glass" % control.accessibility_name)
	put(PRESS, at)
	await _main.wait(0.1)
	lift(PRESS)
	await _main.wait(0.1)


func tap_words(words: String) -> void:
	await _main.until(func() -> bool: return find_words(words) != null, 6.0)
	var control := find_words(words)
	if control == null:
		var there := PackedStringArray()
		for node in _main.get_tree().root.find_children("*", "Button", true, false):
			if (node as Button).is_visible_in_tree():
				there.append((node as Button).accessibility_name)
		_main.expect(false, "somewhere it says \"%s\" (%s)" % [words, ", ".join(there)])
		return
	await tap_control(control)


# --- The game ----------------------------------------------------------------------------------------------------

## The controls that lie on the picture now.
func get_pad() -> UiTouch:
	for node in _main.get_tree().root.find_children("*", "UiTouch", true, false):
		var pad := node as UiTouch
		if pad.is_visible_in_tree() and pad.is_active():
			return pad
	return null


func is_offered(id: StringName) -> bool:
	var pad := get_pad()
	return pad != null and pad.get_button(id).wanted and pad.get_button(id).shown > 0.6


func press_button(id: StringName, index := PRESS) -> bool:
	if not is_offered(id):
		return false
	var pad := get_pad()
	var button := pad.get_button(id)
	put(index, pad.get_global_transform_with_canvas() * button.spot)
	return true


## A short touch, once the button is there. False and a fault when it does not come.
func tap_button(id: StringName, patience := 3.0) -> bool:
	await _main.until(is_offered.bind(id), patience)
	if not press_button(id):
		_main.expect(false, "the button \"%s\" is there" % id)
		return false
	await _main.wait(0.1)
	lift(PRESS)
	await _main.wait(0.1)
	return true


## Lead the walking stick: x to the right, y ahead, length 1 at the ring. Beyond 1.42 it locks.
func walk(way: Vector2) -> void:
	var pad := get_pad()
	if pad == null:
		return
	if not is_down(WALK):
		put(WALK, pad.stick.home)
	slide(WALK, pad.stick.home + Vector2(way.x, -way.y) * UiTouchStick.RING * pad.stick.grown)


## An arrow under the thumb: -1 left, 1 right, 0 none.
func steer(side: int) -> void:
	var pad := get_pad()
	if pad == null or side == 0:
		lift(WALK)
		return
	var at := pad.stick.home + Vector2(side * (UiTouchWheel.RADIUS - UiTouchWheel.ARROW) * pad.stick.grown, 0.0)
	if not is_down(WALK):
		put(WALK, at)
	elif not _where[WALK].is_equal_approx(at):
		lift(WALK)
		put(WALK, at)


## One moment of turning the view towards an angle still to go, in radians: x to the right, y down.
## The thumb goes back to its place when it runs out of glass.
func look(to_go: Vector2) -> void:
	var pad := get_pad()
	if pad == null:
		return
	if to_go.length() < 0.02:
		return
	var step := (to_go * BothSides.SLIDE).limit_length(PACE / Engine.physics_ticks_per_second)
	var free := Rect2(pad.size.x * 0.46, pad.size.y * 0.16, pad.size.x * 0.24, pad.size.y * 0.5)
	if is_down(LOOK) and not free.has_point(_where[LOOK] + step):
		lift(LOOK)
		return
	if not is_down(LOOK):
		put(LOOK, free.get_center() - step.normalized() * Vector2(free.size.x * 0.45, free.size.y * 0.4))
		return
	slide(LOOK, _where[LOOK] + step)


## Two fingers on the picture move apart (above 1) or together.
func pinch(share: float) -> void:
	lift_all()
	var pad := get_pad()
	if pad == null:
		return
	var middle := Vector2(pad.size.x * 0.58, pad.size.y * 0.36)
	var from := 130.0 if share > 1.0 else 130.0 / share
	put(LOOK, middle - Vector2(from, 0))
	put(OTHER, middle + Vector2(from, 0))
	for k in 20:
		await _main.tick()
		var far := lerpf(from, from * share, (k + 1) / 20.0)
		slide(LOOK, middle - Vector2(far, 0))
		slide(OTHER, middle + Vector2(far, 0))
	lift(LOOK)
	lift(OTHER)
	await _main.wait(0.2)
