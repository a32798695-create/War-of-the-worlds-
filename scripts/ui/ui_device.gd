class_name UiDevice
extends RefCounted
## Remembers whether the player last used a gamepad, the keyboard or the mouse,
## so prompts name the right button and the pointer hides when nobody uses it.

static var current := PlayerControls.Device.DESK
static var with_mouse := false
## Goes up whenever prompts have to be drawn again.
static var revision := 0


## Feed every input event through here. Returns true when the device changed.
static func note(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) < 0.5:
		return false
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length_squared() < 4.0:
		return false
	var mouse := event is InputEventMouse
	var device := PlayerControls.device_of(event)
	if device == current and mouse == with_mouse:
		return false
	var changed := device != current
	current = device
	with_mouse = mouse
	if changed:
		revision += 1
	return changed


static func is_pad() -> bool:
	return current == PlayerControls.Device.PAD


## Bindings changed: every prompt on screen must be drawn again.
static func refresh() -> void:
	revision += 1


## Name of the key or button for an action, also for the engine's menu actions.
static func name_of(action: StringName) -> String:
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
