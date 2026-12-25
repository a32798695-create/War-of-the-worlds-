class_name FingerCase
extends AtmosphereCase
## Base for tests that put real fingers on the glass. Places are design pixels.

var _down: Dictionary[int, Vector2] = {}


func stop() -> void:
	for index: int in _down.keys():
		await lift(index)
	UiSafe.pretend = Vector4.ZERO
	UiSafe.refresh(get_viewport(), true)
	UiDevice.use(PlayerControls.Device.DESK)
	await super()


func pad() -> UiTouch:
	return screen().get(&"_touch") as UiTouch


## Middle of one of the buttons.
func button(id: StringName) -> UiTouchButton:
	return (pad().get(&"_by_name") as Dictionary)[id]


func touch(index: int, at: Vector2) -> void:
	_down[index] = at
	_send(index, at, true)
	await get_tree().process_frame


## Move a finger there in this many pictures.
func slide(index: int, to: Vector2, frames := 8) -> void:
	var from := _down[index]
	for i in frames:
		var at := from.lerp(to, float(i + 1) / frames)
		var event := InputEventScreenDrag.new()
		event.index = index
		event.position = get_viewport().get_final_transform() * at
		event.relative = get_viewport().get_final_transform().basis_xform(at - _down[index])
		event.screen_relative = event.relative
		_down[index] = at
		Input.parse_input_event(event)
		await get_tree().process_frame


func lift(index: int, canceled := false) -> void:
	var at := _down[index]
	_down.erase(index)
	_send(index, at, false, canceled)
	await get_tree().process_frame


func poke(at: Vector2, index := 0, seconds_down := 0.08) -> void:
	await touch(index, at)
	await seconds(seconds_down)
	await lift(index)


func _send(index: int, at: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * at
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()
