class_name UiDevice
extends RefCounted
## Remembers whether the player last used a finger, a gamepad, the keyboard or the
## mouse, so prompts name the right button and the touch controls come and go.

static var current := _first()
static var with_mouse := false
## Goes up whenever prompts have to be drawn again.
static var revision := 0


## Feed every input event through here. Returns true when the device changed.
static func note(event: InputEvent) -> bool:
	# Fingers also arrive as a made-up mouse, and the touch controls send actions.
	if event is InputEventAction or (event is InputEventMouse and (event.device == InputEvent.DEVICE_ID_EMULATION or pretends())):
		return false
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) < 0.5:
		return false
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length_squared() < 4.0:
		return false
	var mouse := event is InputEventMouse
	var device := PlayerControls.device_of(event)
	if device == current and mouse == with_mouse:
		return false
	var changed := device != current
	use(device)
	with_mouse = mouse
	return changed


static func use(device: PlayerControls.Device) -> void:
	if device != current:
		current = device
		revision += 1


static func is_pad() -> bool:
	return current == PlayerControls.Device.PAD


static func is_touch() -> bool:
	return current == PlayerControls.Device.TOUCH


## A computer that behaves like a phone for testing (--touch): its mouse is a
## finger.
static func pretends() -> bool:
	return Input.emulate_touch_from_mouse


## Bindings changed: every prompt on screen must be drawn again.
static func refresh() -> void:
	revision += 1


## Name of the key or button for an action, also for the engine's menu actions.
## Empty for fingers: they need no names.
static func name_of(action: StringName) -> String:
	if is_touch():
		return ""
	match action:
		&"ui_accept":
			return "A" if is_pad() else "Enter"
		&"ui_cancel":
			return "B" if is_pad() else "Esc"
		&"page":
			return "LB / RB" if is_pad() else "Q / E"
		&"adjust":
			return "D-pad" if is_pad() else "Left / Right"
	return PlayerControls.label(action, current)


static func _first() -> PlayerControls.Device:
	if OS.get_cmdline_user_args().has("--touch"):
		Input.emulate_touch_from_mouse = true
		return PlayerControls.Device.TOUCH
	return PlayerControls.Device.TOUCH if OS.has_feature("mobile") else PlayerControls.Device.DESK
