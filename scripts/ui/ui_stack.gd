class_name UiStack
extends Control
## The open pages, newest on top. Only the top one listens. Also decides whether
## the pointer is shown.

signal depth_changed(depth: int)

## What the pointer does while no page is open.
@export var idle_mouse := Input.MOUSE_MODE_VISIBLE

var _open: Array[UiScreen] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiStyle.THEME


func depth() -> int:
	return _open.size()


func top() -> UiScreen:
	return _open.back() if not _open.is_empty() else null


func has_screen(screen: UiScreen) -> bool:
	return _open.has(screen)


## Hold pages that may be opened later, closed and out of sight. They are built
## now instead of at the first key press, and freed together with the stack.
func keep(screens: Array[UiScreen]) -> void:
	for screen in screens:
		if screen.get_parent() == null:
			add_child(screen)


func push(screen: UiScreen) -> void:
	if _open.has(screen):
		return
	if screen.get_parent() == null:
		add_child(screen)
	if not screen.close_requested.is_connected(pop):
		screen.close_requested.connect(pop)
	if top():
		top().cover(true)
	move_child(screen, -1)
	_open.append(screen)
	screen.open()
	_changed()


func pop() -> void:
	if _open.is_empty():
		return
	var gone: UiScreen = _open.pop_back()
	gone.close()
	if top():
		top().cover(false)
	_changed()


func clear() -> void:
	if _open.is_empty():
		return
	while not _open.is_empty():
		var gone: UiScreen = _open.pop_back()
		gone.close()
	_changed()


func update_mouse() -> void:
	var mode := idle_mouse
	if UiDevice.is_touch():
		mode = Input.MOUSE_MODE_VISIBLE
	elif not _open.is_empty():
		mode = Input.MOUSE_MODE_HIDDEN if UiDevice.is_pad() else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _changed() -> void:
	update_mouse()
	depth_changed.emit(_open.size())


func _process(_delta: float) -> void:
	UiSafe.refresh(get_viewport())


func _input(event: InputEvent) -> void:
	if UiDevice.note(event):
		update_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if top() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		top().cancel()
