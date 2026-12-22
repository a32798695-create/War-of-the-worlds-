extends SceneTree
## Writes the input map into project.godot and creates the audio bus layout.
## Run: godot --headless --path . -s tools/common/setup_project.gd

const KEYS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT], "jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C],
	"interact": [KEY_E], "flashlight": [KEY_F], "shout": [KEY_Q], "flare": [KEY_G], "map": [KEY_M, KEY_TAB],
	"pause": [KEY_ESCAPE], "photo_mode": [KEY_P], "debug_overlay": [KEY_F3], "debug_skip": [KEY_F6],
}
const MOUSE := {"binoculars": [MOUSE_BUTTON_RIGHT], "zoom_in": [MOUSE_BUTTON_WHEEL_UP], "zoom_out": [MOUSE_BUTTON_WHEEL_DOWN]}
const PAD := {
	"jump": [JOY_BUTTON_A], "crouch": [JOY_BUTTON_B], "interact": [JOY_BUTTON_X], "shout": [JOY_BUTTON_Y],
	"sprint": [JOY_BUTTON_LEFT_STICK], "flashlight": [JOY_BUTTON_DPAD_UP], "flare": [JOY_BUTTON_RIGHT_SHOULDER],
	"map": [JOY_BUTTON_BACK], "pause": [JOY_BUTTON_START],
}
const AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"binoculars": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}


func _init() -> void:
	var actions := {}
	for table: Dictionary in [KEYS, MOUSE, PAD, AXES]:
		for action: String in table:
			actions[action] = []
	for action: String in KEYS:
		for key: int in KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key as Key
			e.device = -1
			actions[action].append(e)
	for action: String in MOUSE:
		for button: int in MOUSE[action]:
			var e := InputEventMouseButton.new()
			e.button_index = button as MouseButton
			e.device = -1
			actions[action].append(e)
	for action: String in PAD:
		for button: int in PAD[action]:
			var e := InputEventJoypadButton.new()
			e.button_index = button as JoyButton
			e.device = -1
			actions[action].append(e)
	for action: String in AXES:
		var e := InputEventJoypadMotion.new()
		e.axis = AXES[action][0] as JoyAxis
		e.axis_value = AXES[action][1]
		e.device = -1
		actions[action].append(e)
	for action: String in actions:
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": actions[action]})
	print("project.godot saved: ", error_string(ProjectSettings.save()))
	_make_buses()
	quit()


func _make_buses() -> void:
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(1)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	limiter.pre_gain_db = 0.0
	AudioServer.add_bus_effect(0, limiter)
	for bus: String in ["Reverb", "Music", "Ambience", "Weather", "Machines", "Crowd", "Effects", "Interface"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var valley := AudioEffectReverb.new()
	valley.room_size = 0.92
	valley.damping = 0.72
	valley.spread = 1.0
	valley.hipass = 0.12
	valley.predelay_msec = 110.0
	valley.dry = 1.0
	valley.wet = 0.16
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Machines"), valley)
	AudioServer.set_bus_send(AudioServer.get_bus_index("Weather"), "Ambience")
	var layout := AudioServer.generate_bus_layout()
	print("bus layout saved: ", error_string(ResourceSaver.save(layout, "res://default_bus_layout.tres")))
