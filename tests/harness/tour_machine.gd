class_name MachineTour
extends Node
## Plays the machine with stick, keys and gaze as a person does, looks whether everything does what
## it should, and takes pictures on the way. Use through tools/tripod/tour.sh.
##
## Options: --chapter=quiet|march|rising, --acts=walk,weapon,... (default: all that belong to the
## chapter), --quality=0..3; with a screen also --pictures=/abs/folder.
## Every line of the result begins with TOUR.

const STEP := 1.0 / 60.0

var will: MachineWill
var machine: Harrow
## Seconds played since the player got control.
var clock := 0.0

var _pictures := ""
var _acts: PackedStringArray = []
var _failed := 0
var _checks := 0
var _quality := 1
var _axes: Dictionary[int, float] = {}
var _drawn := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	# What a tool sets is nobody's own choice.
	Settings.path = "user://tool_settings.cfg"
	Game.mode = Game.Mode.TRIPOD
	Game.chapter = &"quiet"
	for argument: String in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		if argument.begins_with("--chapter="):
			Game.chapter = StringName(value)
		elif argument.begins_with("--acts="):
			_acts = value.split(",", false)
		elif argument.begins_with("--quality="):
			_quality = int(value)
		elif argument == "--stage":
			Game.on_test_ground = true
		elif argument.begins_with("--pictures=") and DisplayServer.get_name() != "headless":
			_pictures = value
			DirAccess.make_dir_recursive_absolute(value)
	Settings.set_quality(_quality as Settings.Quality)
	Settings.set_value(&"graphics", &"auto_resolution", false)
	Settings.set_value(&"gameplay", &"machine_view", 0)
	Settings.set_value(&"gameplay", &"machine_distance", 1.0)
	Engine.max_physics_steps_per_frame = 64
	if not _pictures.is_empty():
		await ViewPoint.first_frame(self)
		ViewPoint.draw(false)
	var from := Time.get_ticks_msec()
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	say("the valley is there after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	will = Game.player as MachineWill
	if will == null:
		expect(false, "a machine to play")
		get_tree().quit(1)
		return
	await before_control()
	for i in 90 * 60:
		if will.is_in_control():
			break
		await _tick()
	expect(will.is_in_control(), "the player is in control")
	machine = will.get_machine() as Harrow
	clock = 0.0
	await play()
	let_go()
	say("%d checks, %d failed" % [_checks, _failed])
	print("TOUR %s" % ("PASSED" if _failed == 0 else "FAILED"))
	get_tree().quit(0 if _failed == 0 else 1)


## What happens while the player cannot steer yet.
func before_control() -> void:
	pass


## The acts, one after the other. Films override this.
func play() -> void:
	for act in _acts:
		if has_method("act_" + act):
			say("--- %s" % act)
			await call("act_" + act)
		else:
			expect(false, "an act called %s" % act)


# --- What a hand does ----------------------------------------------------------------------------

## The left stick: x to the right, y forward, -1 .. 1. It stays there until it is moved again.
func stick(x: float, y: float) -> void:
	_axis(JOY_AXIS_LEFT_X, x)
	_axis(JOY_AXIS_LEFT_Y, -y)


## Press and let go of the key of an action.
func tap(action: StringName, seconds := 0.1) -> void:
	press(action)
	await wait(seconds)
	release(action)
	await wait(0.03)


func press(action: StringName) -> void:
	_button(action, true)


func release(action: StringName) -> void:
	_button(action, false)


func let_go() -> void:
	for axis in _axes.keys():
		_axis(axis, 0.0)


## Turn the picture with the right stick until it looks along a yaw and a pitch (degrees, seen from
## the machine's heading), like somebody who stops when it is right.
func look(yaw_off: float, pitch: float, seconds := 4.0) -> void:
	await look_until(func() -> Vector2: return Vector2(will.driver.heading + deg_to_rad(yaw_off), deg_to_rad(pitch)), seconds)


## Look at a point of the valley.
func look_at_point(at: Vector3, seconds := 6.0) -> void:
	await look_until(func() -> Vector2: return _gaze_to(at), seconds)


func look_until(goal: Callable, seconds: float) -> void:
	var view := Game.view
	var left := seconds
	while left > 0.0:
		var to: Vector2 = goal.call()
		var off := Vector2(angle_difference(to.x, view.yaw), view.pitch - to.y)
		if off.length() < 0.006:
			break
		var push := off * 3.0
		# take_turn squares the length of the stick.
		push = push.normalized() * clampf(sqrt(push.length()), 0.05, 1.0)
		_axis(JOY_AXIS_RIGHT_X, push.x)
		_axis(JOY_AXIS_RIGHT_Y, push.y)
		await _tick()
		left -= STEP
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)


## Yaw and pitch that bring a point into the middle of the picture, seen from where the camera is now.
func _gaze_to(at: Vector3) -> Vector2:
	var away := (at - Game.view.camera.global_position).normalized()
	return Vector2(atan2(-away.x, -away.z), asin(clampf(away.y, -1.0, 1.0)))


func _axis(axis: int, value: float) -> void:
	_axes[axis] = value
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = value
	Input.parse_input_event(event)


func _button(action: StringName, down: bool) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			var copy := event.duplicate() as InputEvent
			copy.set(&"pressed", down)
			Input.parse_input_event(copy)
			return
	expect(false, "a key for %s" % action)


# --- Time, checks, pictures ------------------------------------------------------------------------

func wait(seconds: float) -> void:
	var left := seconds
	while left > 1e-4:
		await _tick()
		left -= STEP


## Go on until something is true. Says whether it became true in time.
func until(what: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if what.call():
			return true
		await _tick()
		left -= STEP
	return what.call()


func _tick() -> void:
	await get_tree().physics_frame
	clock += STEP
	_drawn += STEP
	if not _pictures.is_empty() and _drawn >= 1.0:
		_drawn = 0.0
		await ViewPoint.draw_empty()


func expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print("TOUR %s  %s" % ["ok  " if ok else "FAIL", what])


func say(text: String) -> void:
	print("TOUR %6.1f  %s" % [clock, text])


## What the player sees now, and what it costs. Nothing without a screen.
func picture(title: String, frames := 6, with_hud := false) -> void:
	if _pictures.is_empty():
		return
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = with_hud
	var guard := Time.get_ticks_msec() + 30000
	while not Game.world.is_ready_at(Game.get_focus_position()) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	ViewPoint.draw(true)
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	ViewPoint.draw(false)
	image.save_png("%s/%s.png" % [_pictures, title])
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
	var memory := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	say("picture %s: %d draws, %.2f M triangles, %.0f MB; %s" % [title, draws, triangles, memory, PhoneBudget.verdict(_quality, draws, triangles, memory)])


## The same from a place of its own instead of the player's.
func picture_from(title: String, from: Vector3, to: Vector3, fov := 60.0, frames := 6) -> void:
	if _pictures.is_empty():
		return
	var other := Camera3D.new()
	other.fov = fov
	other.far = 9000.0
	other.near = 0.1
	get_tree().root.add_child(other)
	other.global_position = from
	other.look_at(to)
	other.make_current()
	await picture(title, frames)
	Game.view.camera.make_current()
	other.queue_free()
