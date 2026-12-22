class_name UiBinding
extends UiRow
## A row that shows and changes the key and the gamepad button of one action.
## Left and right pick the column, Enter listens for the new input.

signal rebound(action: StringName, event: InputEvent)
signal listening_changed(listening: bool)

var action: StringName
var device := PlayerControls.Device.DESK
var listening := false

var _since := 0.0


static func make(action_: StringName, caption_: String, on_rebind: Callable) -> UiBinding:
	var row := UiBinding.new()
	row.action = action_
	row.caption = caption_
	row.hint = "Press Enter, then the new key or button. If something else uses it, the two swap."
	row.rebound.connect(on_rebind)
	row.accessibility_name = caption_
	return row


func _ready() -> void:
	focus_entered.connect(func() -> void:
		if not UiDevice.with_mouse:
			device = UiDevice.current)
	focus_exited.connect(stop)


func stop() -> void:
	if listening:
		listening = false
		listening_changed.emit(false)
		queue_redraw()


func _step(direction: int) -> bool:
	var next := PlayerControls.Device.PAD if direction > 0 else PlayerControls.Device.DESK
	if next == device:
		return false
	device = next
	return true


func _accept() -> void:
	listening = true
	_since = 0.0
	listening_changed.emit(true)
	Sfx.play_ui(&"ui_open")


func _point(x: float, pressed_now: bool) -> void:
	if pressed_now:
		device = PlayerControls.Device.DESK if x < VALUE_WIDTH * 0.5 else PlayerControls.Device.PAD
		_accept()


func _process(delta: float) -> void:
	super(delta)
	if listening:
		_since += delta
		queue_redraw()


## While listening the row sees input before anything else does.
func _input(event: InputEvent) -> void:
	if not listening or _since < 0.08 or event is InputEventMouseMotion or not event.is_pressed() or event.is_echo():
		if listening and not event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) < 0.6:
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if key and key.physical_keycode == KEY_ESCAPE and action != &"pause":
		Sfx.play_ui(&"ui_back")
	elif PlayerControls.device_of(event) != device or PlayerControls.from_text(PlayerControls.to_text(event)) == null:
		Sfx.play_ui(&"ui_reject")
		return
	else:
		rebound.emit(action, event)
		Sfx.play_ui(&"ui_press")
	stop()


func _draw_value(area: Rect2, tint: Color) -> void:
	var half := area.size.x * 0.5
	for i in 2:
		var column := (PlayerControls.Device.DESK if i == 0 else PlayerControls.Device.PAD) as PlayerControls.Device
		var box := Rect2(area.position.x + half * i + 7.0, 26.0, half - 14.0, size.y - 53.0)
		var chosen := column == device and _lit > 0.0
		draw_rect(box, UiStyle.color(&"ink", 0.45))
		draw_rect(box, UiStyle.color(&"accent", _lit) if chosen else UiStyle.color(&"line"), false, UiStyle.hair(self) * (1.6 if chosen else 1.0))
		var content := PlayerControls.label(action, column)
		var ink := tint
		if chosen and listening:
			content = "Press a button" if column == PlayerControls.Device.PAD else "Press a key"
			ink = UiStyle.color(&"accent", 0.55 + 0.45 * sin(_since * 6.0))
		UiStyle.draw_text(self, &"label", box.position + Vector2(0, box.size.y * 0.5), content, ink, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
