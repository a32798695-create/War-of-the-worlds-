class_name UiPhoto
extends UiScreen
## Photo mode: time stands still and a free camera flies through the scene.
## Pictures go to user://photos without any interface on them.

const FOLDER := "user://photos"
## How far the camera may go from where it started.
const REACH := 260.0

var _camera: Camera3D
var _before: Camera3D
var _bar: Control
var _face: Control
var _said: Label
var _turn := Vector2.ZERO
var _roll := 0.0
var _speed := Vector3.ZERO
var _start := Vector3.ZERO
var _busy := false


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
	Input.set_deferred(&"mouse_mode", Input.MOUSE_MODE_CAPTURED)


func _closed() -> void:
	if is_instance_valid(_before):
		_before.make_current()
	if is_instance_valid(_camera):
		_camera.queue_free()
	_camera = null


func _process(delta: float) -> void:
	super(delta)
	if not is_open or _camera == null:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	_turn -= stick * delta * 1.6
	_turn.y = clampf(_turn.y, -1.5, 1.5)
	_camera.global_basis = Basis.from_euler(Vector3(_turn.y, _turn.x, _roll))
	var push := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var rise := Input.get_axis(&"crouch", &"jump")
	var wish := (_camera.global_basis * Vector3(push.x, 0.0, push.y) + Vector3.UP * rise) * (16.0 if Input.is_action_pressed(&"sprint") else 4.0)
	_speed = _speed.lerp(wish, 1.0 - exp(-delta * 6.0))
	var at := _camera.global_position + _speed * delta
	at = _start + (at - _start).limit_length(REACH)
	at.y = maxf(at.y, Game.world.get_height(at.x, at.z) + 0.25)
	_camera.global_position = at


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or is_covered or _camera == null:
		return
	if event is InputEventMouseMotion:
		var slow := _camera.fov / 75.0
		_turn -= (event as InputEventMouseMotion).screen_relative * deg_to_rad(float(Settings.get_value(&"controls", &"mouse_sensitivity"))) * 0.55 * slow
		_turn.y = clampf(_turn.y, -1.5, 1.5)
	elif event.is_action_pressed(&"zoom_in"):
		_camera.fov = maxf(_camera.fov - 4.0, 8.0)
	elif event.is_action_pressed(&"zoom_out"):
		_camera.fov = minf(_camera.fov + 4.0, 110.0)
	elif event.is_action_pressed(&"flashlight"):
		_roll = wrapf(_roll + deg_to_rad(5.0), deg_to_rad(-32.0), deg_to_rad(33.0))
	elif event.is_action_pressed(&"photo_mode"):
		cancel()
	elif event.is_action_pressed(&"flare") or (event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		_take()
	else:
		return
	get_viewport().set_input_as_handled()


func _take() -> void:
	if _busy:
		return
	_busy = true
	visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	visible = true
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var file := "%s/hollow_ground_%s.png" % [FOLDER, Time.get_datetime_string_from_system().replace(":", "-")]
	var fault := picture.save_png(file)
	_said.text = "Saved to %s" % ProjectSettings.globalize_path(file) if fault == OK else "The picture could not be saved."
	Sfx.play_ui(&"ui_press")
	_busy = false
