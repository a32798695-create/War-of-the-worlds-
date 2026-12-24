class_name PlayerControls
extends RefCounted
## What each action is called, what may be rebound, and how a binding is
## written down. Settings stores the texts; the input map holds the result.
##
## A binding is a text such as "key:87", "mouse:2", "button:0" or "axis:5:+".

enum Device { DESK, PAD, TOUCH }

## Rebindable actions in menu order. An empty id starts a new group. The groups after "On foot"
## to "Everywhere" are for one kind of player each, so the same key may stand in several of them.
const LIST: Array[Array] = [
	[&"", "On foot"],
	[&"move_forward", "Move forward"], [&"move_back", "Move back"],
	[&"move_left", "Move left"], [&"move_right", "Move right"],
	[&"sprint", "Run"], [&"stroll", "Stroll (hold)"], [&"crouch", "Crouch"], [&"jump", "Jump"],
	[&"", "Equipment"],
	[&"interact", "Use"], [&"flashlight", "Lamp"], [&"binoculars", "Field glasses (hold)"],
	[&"zoom_in", "Glasses closer"], [&"zoom_out", "Glasses wider"],
	[&"flare", "Throw flare"], [&"drink", "Drink water"], [&"shout", "Shout to people"],
	[&"", "In a vehicle"],
	[&"drive_accelerate", "Accelerate"], [&"drive_brake", "Brake"], [&"drive_reverse", "Reverse"],
	[&"steer_left", "Steer left"], [&"steer_right", "Steer right"], [&"handbrake", "Handbrake"],
	[&"vehicle_lights", "Headlights"], [&"vehicle_horn", "Horn"],
	[&"", "As a machine"],
	[&"machine_forward", "Walk forward"], [&"machine_back", "Walk backward"],
	[&"machine_left", "Turn left"], [&"machine_right", "Turn right"], [&"machine_halt", "Stop"],
	[&"machine_stride", "Long strides"], [&"machine_fire", "Energy weapon"], [&"machine_horn", "Horn"],
	[&"machine_signal", "Next horn signal"], [&"machine_lamps", "Searchlights"], [&"machine_scan", "Scan"],
	[&"machine_stomp", "Stomp"],
	[&"", "Everywhere"],
	[&"camera_mode", "Change camera"], [&"vehicle", "Get in or out"],
	[&"map", "Map"], [&"photo_mode", "Photo mode"], [&"pause", "Pause"],
]

## Buttons for choosing and going back, missing from the built-in actions.
const MENU_BUTTONS: Dictionary[StringName, JoyButton] = {&"ui_accept": JOY_BUTTON_A, &"ui_cancel": JOY_BUTTON_B}

## Actions that the project file does not know, as texts like those of the bindings.
const EXTRA: Dictionary[StringName, Array] = {
	&"stroll": ["key:4194328"],
	&"drink": ["key:84", "button:12"],
	&"camera_mode": ["key:86", "button:8"],
	&"vehicle": ["key:82", "button:9"],
	&"drive_accelerate": ["key:87", "axis:5:+"],
	&"drive_brake": ["key:83", "axis:4:+"],
	&"drive_reverse": ["key:88", "button:1"],
	&"steer_left": ["key:65", "axis:0:-"],
	&"steer_right": ["key:68", "axis:0:+"],
	&"handbrake": ["key:32", "button:0"],
	&"vehicle_lights": ["key:70", "button:11"],
	&"vehicle_horn": ["key:72", "button:3"],
	&"machine_forward": ["key:87", "axis:1:-"],
	&"machine_back": ["key:83", "axis:1:+"],
	&"machine_left": ["key:65", "axis:0:-"],
	&"machine_right": ["key:68", "axis:0:+"],
	&"machine_halt": ["key:67", "button:1"],
	&"machine_stride": ["key:4194325", "button:7"],
	&"machine_fire": ["mouse:1", "axis:5:+"],
	&"machine_horn": ["key:72", "button:3"],
	&"machine_signal": ["key:71", "button:13"],
	&"machine_lamps": ["key:70", "button:11"],
	&"machine_scan": ["key:69", "button:2"],
	&"machine_stomp": ["key:32", "button:0"],
}

const _MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Left mouse", MOUSE_BUTTON_RIGHT: "Right mouse", MOUSE_BUTTON_MIDDLE: "Middle mouse",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
	MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}
const _PAD_NAMES: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Left stick", JOY_BUTTON_RIGHT_STICK: "Right stick",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}

static var _defaults: Dictionary[StringName, Array] = {}


## Adds the missing actions and remembers the project's own bindings once.
static func setup() -> void:
	# The engine's own menu actions know keys and the cross, but no buttons.
	for action: StringName in MENU_BUTTONS:
		var press := InputEventJoypadButton.new()
		press.button_index = MENU_BUTTONS[action]
		press.device = -1
		if not InputMap.action_has_event(action, press):
			InputMap.action_add_event(action, press)
	for action: StringName in EXTRA:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for text: String in EXTRA[action]:
			InputMap.action_add_event(action, from_text(text))
	if _defaults.is_empty():
		for entry in LIST:
			if entry[0] != &"" and InputMap.has_action(entry[0]):
				_defaults[entry[0]] = InputMap.action_get_events(entry[0])


static func actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in LIST:
		if entry[0] != &"":
			out.append(entry[0])
	return out


## Puts the stored texts into the input map. An empty or broken text means the
## project's own binding.
static func apply(bindings: Dictionary) -> void:
	for action: StringName in _defaults:
		var stored: Dictionary = bindings.get(action, {}) if bindings.get(action) is Dictionary else {}
		InputMap.action_erase_events(action)
		for device: Device in [Device.DESK, Device.PAD]:
			var event := from_text(str(stored.get(_slot(device), "")))
			if event and device_of(event) == device:
				InputMap.action_add_event(action, event)
				continue
			for standard: InputEvent in _defaults[action]:
				if device_of(standard) == device:
					InputMap.action_add_event(action, standard)


## Who an action is for: the name of its group. On foot has two of them.
static func group_of(action: StringName) -> String:
	var group := ""
	for entry in LIST:
		if entry[0] == &"":
			group = entry[1]
		elif entry[0] == action:
			break
	return "On foot" if group == "Equipment" else group


## Whether both actions can be asked for in the same moment, so that they need keys of their own.
static func may_clash(one: StringName, other: StringName) -> bool:
	var a := group_of(one)
	var b := group_of(other)
	return a == b or a == "Everywhere" or b == "Everywhere"


## Returns the bindings with `action` moved to `event`. An action that already
## used it takes over the old one, so nothing is ever left without a control.
static func rebind(bindings: Dictionary, action: StringName, event: InputEvent) -> Dictionary:
	var out := bindings.duplicate(true)
	var device := device_of(event)
	var text := to_text(event)
	var before := to_text(current(action, device))
	if text.is_empty() or text == before:
		return out
	for other in actions():
		if other != action and may_clash(action, other) and to_text(current(other, device)) == text and not before.is_empty():
			_store(out, other, device, before)
	_store(out, action, device, text)
	return out


static func current(action: StringName, device: Device) -> InputEvent:
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			if device_of(event) == device:
				return event
	return null


static func device_of(event: InputEvent) -> Device:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return Device.TOUCH
	return Device.PAD if event is InputEventJoypadButton or event is InputEventJoypadMotion else Device.DESK


static func to_text(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		return "key:%d" % (key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	if event is InputEventMouseButton:
		return "mouse:%d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton:
		return "button:%d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return "axis:%d:%s" % [motion.axis, "+" if motion.axis_value >= 0.0 else "-"]
	return ""


static func from_text(text: String) -> InputEvent:
	var parts := text.split(":")
	if parts.size() < 2 or not parts[1].is_valid_int():
		return null
	var number := parts[1].to_int()
	match parts[0]:
		"key":
			if number <= 0 or OS.get_keycode_string(number as Key).is_empty():
				return null
			var key := InputEventKey.new()
			key.physical_keycode = number as Key
			return key
		"mouse":
			if not _MOUSE_NAMES.has(number):
				return null
			var mouse := InputEventMouseButton.new()
			mouse.button_index = number as MouseButton
			mouse.device = -1
			return mouse
		"button":
			if number < 0 or number >= JOY_BUTTON_SDL_MAX:
				return null
			var button := InputEventJoypadButton.new()
			button.button_index = number as JoyButton
			button.device = -1
			return button
		"axis":
			if number < 0 or number >= JOY_AXIS_SDL_MAX or parts.size() < 3:
				return null
			var motion := InputEventJoypadMotion.new()
			motion.axis = number as JoyAxis
			motion.axis_value = -1.0 if parts[2] == "-" else 1.0
			motion.device = -1
			return motion
	return null


## Short name for prompts and the controls page, e.g. "E" or "LT".
static func label(action: StringName, device: Device) -> String:
	return describe(current(action, device))


static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code := key.physical_keycode
		if code == KEY_NONE:
			return OS.get_keycode_string(key.keycode)
		# Show what is printed on this keyboard, not what sits there on a US one.
		var printed := DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code
		return OS.get_keycode_string(printed if printed != KEY_NONE else code).replace("Escape", "Esc")
	if event is InputEventMouseButton:
		return _MOUSE_NAMES.get((event as InputEventMouseButton).button_index, "Mouse")
	if event is InputEventJoypadButton:
		return _PAD_NAMES.get((event as InputEventJoypadButton).button_index, "Pad %d" % (event as InputEventJoypadButton).button_index)
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		var up := motion.axis_value > 0.0
		match motion.axis:
			JOY_AXIS_LEFT_X:
				return "Left stick right" if up else "Left stick left"
			JOY_AXIS_LEFT_Y:
				return "Left stick down" if up else "Left stick up"
			JOY_AXIS_RIGHT_X:
				return "Right stick right" if up else "Right stick left"
			JOY_AXIS_RIGHT_Y:
				return "Right stick down" if up else "Right stick up"
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
	return "-"


static func _slot(device: Device) -> String:
	return "pad" if device == Device.PAD else "desk"


static func _store(bindings: Dictionary, action: StringName, device: Device, text: String) -> void:
	var entry: Dictionary = bindings.get(action, {})
	entry[_slot(device)] = text
	bindings[action] = entry
