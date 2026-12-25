class_name UiPhoto
extends UiScreen
## Photo mode: time stands still and a free camera flies through the scene.
## Pictures go to user://photos without any interface on them.

const FOLDER := "user://photos"
## How far the camera may go from where it started.
const REACH := 260.0
const TILT := 5.0

var _camera: Camera3D
var _before: Camera3D
var _bar: Control
var _face: Control
var _said: Label
var _pad := UiTouchPad.new()
var _signs: Dictionary[StringName, UiTouchButton] = {}
var _turn := Vector2.ZERO
var _roll := 0.0
var _speed := Vector3.ZERO
var _start := Vector3.ZERO
var _busy := false
var _quiet := 0.0


func setup(face: Control) -> void:
	_face = face


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.alignment = BoxContainer.ALIGNMENT_END
	frame.add_child(page)
	_said = UiStyle.text("", &"UiSmall")
	page.add_child(_said)
	_bar = UiHints.make([[&"flare", "Take picture"], [&"jump", "Up"], [&"crouch", "Down"], [&"sprint", "Faster"],
			[&"zoom_in", "Closer"], [&"zoom_out", "Wider"], [&"flashlight", "Tilt"], [&"ui_cancel", "Done"]])
	_bar.focus_mode = Control.FOCUS_ALL
	page.add_child(_bar)
	add_child(_pad)
	_pad.can_pinch = true
	_pad.looked.connect(func(by: Vector2) -> void: _look(by * (_camera.fov / 75.0 if _camera else 1.0)))
	_pad.pinched.connect(func(by: float) -> void: _zoom(pow(2.0, -by)))
	for sign_name: StringName in [&"shutter", &"up", &"down", &"tilt", &"close"]:
		_signs[sign_name] = _pad.add_button(UiTouchButton.make(sign_name, 100.0 if sign_name == &"shutter" else 75.0))
	_when_tapped(&"shutter", _take)
	_when_tapped(&"tilt", _tilt)
	_when_tapped(&"close", cancel)
	resized.connect(_arrange)


func _when_tapped(id: StringName, action: Callable) -> void:
	_signs[id].let_go.connect(func(meant: bool) -> void:
		if meant and is_open and not is_covered:
			action.call())


func _arrange() -> void:
	var left := bool(Settings.get_value(&"controls", &"left_handed"))
	var spots := UiTouchLayouts.places(UiTouchLayouts.Kind.FOOT, size, UiSafe.margins, float(Settings.get_value(&"controls", &"touch_size")), left)
	_pad.left_handed = left
	_pad.look_speed = float(Settings.get_value(&"controls", &"touch_look"))
	_pad.stick.home = Vector2(spots[&"stick"].x, spots[&"stick"].y)
	_pad.stick.grown = spots[&"stick"].z / UiTouchStick.RING
	# The game's own places: the shutter where the thumb rests, closing at the top.
	for pair: Array in [[&"shutter", &"jump"], [&"tilt", &"crouch"], [&"down", &"glasses"], [&"up", &"lamp"], [&"close", &"pause"]]:
		var spot := spots[pair[1]]
		_signs[pair[0]].spot = Vector2(spot.x, spot.y)


func _first_focus() -> Control:
	return _bar


func _opened() -> void:
	_before = get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.process_mode = Node.PROCESS_MODE_ALWAYS
	_camera.top_level = true
	Game.session.add_child(_camera)
	_camera.global_transform = _before.global_transform if _before else Transform3D.IDENTITY
	_camera.fov = _before.fov if _before else 70.0
	_camera.near = 0.05
	_camera.far = _before.far if _before else 9000.0
	_start = _camera.global_position
	var angles := _camera.global_basis.get_euler()
	_turn = Vector2(angles.y, angles.x)
	_roll = 0.0
	_speed = Vector3.ZERO
	_said.text = ""
	_camera.make_current()
	_arrange()
	_pad.open = true
	if not UiDevice.is_touch():
		Input.set_deferred(&"mouse_mode", Input.MOUSE_MODE_CAPTURED)


func _closed() -> void:
	_pad.open = false
	if is_instance_valid(_before):
		_before.make_current()
	if is_instance_valid(_camera):
		_camera.queue_free()
	_camera = null


func _process(delta: float) -> void:
	super(delta)
	if not is_open or _camera == null:
		return
	_pad.visible = UiDevice.is_touch()
	if not UiDevice.is_touch() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_look(Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down") * delta * 92.0)
	_camera.global_basis = Basis.from_euler(Vector3(_turn.y, _turn.x, _roll))
	var push := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back") + _pad.stick.value()
	var rise := Input.get_axis(&"crouch", &"jump") + float(_signs[&"up"].held) - float(_signs[&"down"].held)
	var fast := Input.is_action_pressed(&"sprint") or _pad.stick.running
	var wish := (_camera.global_basis * Vector3(push.x, 0.0, push.y) + Vector3.UP * rise) * (16.0 if fast else 4.0)
	_quiet -= delta
	_said.modulate.a = move_toward(_said.modulate.a, 1.0 if _quiet > 0.0 else 0.0, delta * 2.0)
	_speed = _speed.lerp(wish, 1.0 - exp(-delta * 6.0))
	var at := _camera.global_position + _speed * delta
	at = _start + (at - _start).limit_length(REACH)
	at.y = maxf(at.y, Game.world.get_height(at.x, at.z) + 0.25)
	_camera.global_position = at


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or is_covered or _camera == null:
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		_look((event as InputEventMouseMotion).screen_relative * float(Settings.get_value(&"controls", &"mouse_sensitivity")) * 0.55 * _camera.fov / 75.0)
	elif event.is_action_pressed(&"zoom_in"):
		_zoom(0.92)
	elif event.is_action_pressed(&"zoom_out"):
		_zoom(1.087)
	elif event.is_action_pressed(&"flashlight"):
		_tilt()
	elif event.is_action_pressed(&"photo_mode"):
		cancel()
	elif event.is_action_pressed(&"flare") or (event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		_take()
	else:
		return
	get_viewport().set_input_as_handled()


## Degrees to the right and down.
func _look(by: Vector2) -> void:
	_turn -= by * deg_to_rad(1.0)
	_turn.y = clampf(_turn.y, -1.5, 1.5)


func _zoom(by: float) -> void:
	_camera.fov = clampf(_camera.fov * by, 8.0, 110.0)


func _tilt() -> void:
	_roll = wrapf(_roll + deg_to_rad(TILT), deg_to_rad(-32.0), deg_to_rad(33.0))


func _take() -> void:
	if _busy:
		return
	_busy = true
	visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var picture := get_viewport().get_texture().get_image()
	visible = true
	_said.text = "The picture could not be saved."
	for folder in folders():
		DirAccess.make_dir_recursive_absolute(folder)
		var file := "%s/hollow_ground_%s.png" % [folder, Time.get_datetime_string_from_system().replace(":", "-")]
		if picture.save_png(file) == OK:
			_said.text = "Saved in Documents, Hollow Ground" if folder != FOLDER else "Saved to %s" % ProjectSettings.globalize_path(file)
			if OS.has_feature("ios"):
				_said.text = "Saved with the game's files"
			break
	_quiet = 4.0
	Sfx.play_ui(&"ui_press")
	_busy = false


## Where to put pictures, best place first. On Android other apps can only see
## what lies in the shared folders; if that is not allowed the game keeps them.
static func folders() -> PackedStringArray:
	if OS.has_feature("android"):
		return [OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Hollow Ground"), FOLDER]
	return [FOLDER]
