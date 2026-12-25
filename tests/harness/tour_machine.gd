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
var _session: GameSession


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
	await _open_session()
	if will == null:
		get_tree().quit(1)
		return
	clock = 0.0
	await play()
	let_go()
	say("%d checks, %d failed" % [_checks, _failed])
	print("TOUR %s" % ("PASSED" if _failed == 0 else "FAILED"))
	get_tree().quit(0 if _failed == 0 else 1)


func _open_session() -> void:
	var from := Time.get_ticks_msec()
	_session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(_session)
	if not _session.is_ready:
		await Events.session_ready
	say("the valley is there after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	will = Game.player as MachineWill
	if will == null:
		expect(false, "a machine to play")
		return
	await before_control()
	for i in 90 * 60:
		if will.is_in_control():
			break
		await _tick()
	expect(will.is_in_control(), "the player is in control")
	machine = will.get_machine() as Harrow


## Close the game in the middle and come back to the same moment, as after a phone call.
func come_back() -> void:
	let_go()
	# Through text, as the file on the phone does.
	var state: Dictionary = bytes_to_var(var_to_bytes(_session.save_state()))
	_session.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Emergence.reset()
	Game.resume_state = state
	await _open_session()


## What happens while the player cannot steer yet.
func before_control() -> void:
	pass


## The acts, one after the other. Films override this.
func play() -> void:
	for act in _acts:
		if act == "back":
			continue  # makes the march stop and go on again half way
		if has_method("act_" + act):
			say("--- %s" % act)
			await call("act_" + act)
		else:
			expect(false, "an act called %s" % act)


# --- Acts --------------------------------------------------------------------------------------------

func act_walk() -> void:
	var from := machine.walk.body
	stick(0.0, 1.0)
	await wait(9.0)
	expect(will.get_speed() > 10.0, "it hunts along at %.1f m/s" % will.get_speed())
	expect(machine.walk.body.distance_to(from) > 60.0, "it has come %.0f m" % machine.walk.body.distance_to(from))
	from = machine.walk.body
	stick(0.0, 0.0)
	await tap(&"machine_halt")
	await until(func() -> bool: return absf(will.get_speed()) < 0.2, 12.0)
	expect(machine.walk.body.distance_to(from) < 45.0, "it halts within %.0f m" % machine.walk.body.distance_to(from))
	stick(0.0, -1.0)
	await wait(6.0)
	expect(will.get_speed() < -3.0, "it goes back at %.1f m/s" % will.get_speed())
	stick(1.0, 0.0)
	var before := will.driver.heading
	await wait(8.0)
	expect(before - will.driver.heading > 1.2, "it turns right on the spot by %.0f degrees" % rad_to_deg(before - will.driver.heading))
	stick(0.0, 0.0)
	await wait(2.0)


func act_ray() -> void:
	var burnt := [0]
	var count := func(_id: int, fire: float, _wrecked: bool) -> void: burnt[0] += int(fire > 0.0)
	Events.object_hurt.connect(count)
	await look(20.0, -14.0)
	press(&"machine_fire")
	expect(await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.FIRING, 5.0), "the ray breaks out")
	await look(-25.0, -12.0, 5.0)
	release(&"machine_fire")
	expect(await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.COOLING, 6.0), "it closes and cools for %.1f s" % will.get_weapon_wait())
	expect(await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.READY, 16.0), "it is ready again")
	say("%d things burn, aim in reach: %s" % [burnt[0], will.is_aim_in_reach()])
	Events.object_hurt.disconnect(count)


func act_signals() -> void:
	for k in MachineHorn.SIGNALS.size():
		var id: StringName = will.get_horn_signal().id
		expect(will.horn.is_ready(), "%s can be sounded" % id)
		await tap(&"machine_horn")
		expect(will.horn.last == id and will.horn.is_sounding(), "%s sounds" % id)
		await wait(7.0)
		await tap(&"machine_signal")
	expect(will.horn.warned > 0, "%d people were warned" % will.horn.warned)
	await tap(&"machine_lamps")
	expect(not machine.lamps.lit, "the lamps go out")
	await tap(&"machine_lamps")
	expect(machine.lamps.lit, "and on again")


func act_powers() -> void:
	var known := [-1]
	Events.machine_scanned.connect(func(_m: Node3D, _at: Vector3, _r: float, found: int) -> void: known[0] = found)
	await tap(&"machine_scan")
	await wait(3.0)
	expect(known[0] >= 0, "the scan finds %d people, cars and machines" % known[0])
	await tap(&"machine_stomp")
	expect(will.powers.is_stomping(), "it lifts a foot to stamp")
	expect(await until(func() -> bool: return not will.powers.is_stomping(), 9.0), "and stands again")
	stick(0.0, 1.0)
	await wait(2.0)
	await tap(&"machine_stride")
	await wait(8.0)
	expect(will.get_speed() > 11.0 or will.driver.way.stopped_by != MachineWay.Stop.NONE, "long strides carry it at %.1f m/s" % will.get_speed())
	await wait(6.0)
	expect(not will.powers.striding, "until it is out of breath")
	stick(0.0, 0.0)
	await wait(3.0)


func act_views() -> void:
	stick(0.0, 0.7)
	for mode: StringName in [&"eyes", &"cinema", &"behind"]:
		await tap(&"camera_mode")
		expect(will.view.get_mode() == mode, "the view is %s" % mode)
		var lowest := INF
		for k in 10 * 60:
			await _tick()
			var at := will.view.camera.global_position
			lowest = minf(lowest, at.y - Game.world.get_height(at.x, at.z))
		expect(lowest > 0.9, "the camera stays %.1f m above the ground (%d cuts)" % [lowest, will.view.cinema.cuts])
	stick(0.0, 0.0)


## The same with two thumbs on the glass of a phone: every button does what it says.
func act_thumbs() -> void:
	Input.emulate_touch_from_mouse = true
	_finger(0, Vector2(8, 8), true)
	_finger(0, Vector2(8, 8), false)
	await wait(0.6)
	var pads := get_tree().root.find_children("*", "UiTouch", true, false)
	expect(UiDevice.is_touch() and not pads.is_empty(), "the game shows its buttons for thumbs")
	if pads.is_empty():
		return
	var pad := pads[0] as UiTouch
	expect(pad.is_active(), "and they can be used")
	# The left thumb pushes the stick away from itself.
	var home := pad.stick.home
	_finger(1, home, true)
	for k in 20:
		_drag(1, home + Vector2(0.0, -16.0 * k))
		await wait(0.05)
	await wait(6.0)
	expect(will.get_speed() > 7.0, "stick: it walks at %.1f m/s" % will.get_speed())
	var heading := will.view.yaw
	var middle := Vector2(pad.size.x * 0.6, pad.size.y * 0.3)
	_finger(2, middle, true)
	for k in 12:
		_drag(2, middle + Vector2(-14.0 * k, 0.0))
		await wait(0.03)
	_finger(2, middle + Vector2(-154.0, 0.0), false)
	expect(absf(will.view.yaw - heading) > 0.1, "a finger turns the picture by %.0f degrees" % rad_to_deg(absf(will.view.yaw - heading)))
	await _touch(pad, &"stride")
	expect(will.powers.striding, "long strides begin")
	await wait(1.0)
	await _touch(pad, &"halt")
	expect(will.driver.halted, "halt")
	_finger(1, home, false)
	await wait(4.0)
	expect(absf(will.get_speed()) < 0.5, "it stands")
	var was: StringName = will.get_horn_signal().id
	await _touch(pad, &"signal")
	expect(will.get_horn_signal().id != was, "another signal: %s" % will.get_horn_signal().title)
	await _touch(pad, &"horn")
	expect(will.horn.is_sounding(), "the horn")
	await _touch(pad, &"lamps")
	expect(not machine.lamps.lit, "the lamps")
	await _touch(pad, &"lamps")
	await _touch(pad, &"scan")
	expect(will.powers.scanned < 1.0, "the scan")
	await _touch(pad, &"stomp")
	expect(will.powers.is_stomping(), "the stomp")
	await until(func() -> bool: return not will.powers.is_stomping(), 9.0)
	# The thumb that fires also aims.
	var fire := pad.get_button(&"fire")
	_finger(3, fire.spot, true)
	expect(await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.FIRING, 5.0), "the ray breaks out while the thumb stays")
	var before := will.get_aim()
	for k in 20:
		_drag(3, fire.spot + Vector2(-12.0 * k, -3.0 * k))
		await wait(0.05)
	expect(will.get_aim().distance_to(before) > 5.0, "sliding, it leads the ray %.0f m" % will.get_aim().distance_to(before))
	expect(will.get_weapon_state() == MachinePlayer.Weapon.FIRING, "which goes on burning")
	_finger(3, fire.spot + Vector2(-228.0, -57.0), false)
	expect(await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.COOLING, 5.0), "and ends when the thumb leaves")
	var shown := pad.get_button(&"fire").share
	expect(shown > 0.0 and shown < 1.0, "the button shows the rest (%.2f)" % shown)
	Input.emulate_touch_from_mouse = false


func _touch(pad: UiTouch, id: StringName) -> void:
	var at := pad.get_button(id).spot
	_finger(5, at, true)
	await wait(0.08)
	_finger(5, at, false)
	await wait(0.08)


func _finger(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _on_glass(at)
	event.pressed = down
	Input.parse_input_event(event)


func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _on_glass(at)
	Input.parse_input_event(event)


## From the coordinates of the pad to those of the screen.
func _on_glass(at: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * at


## The whole march, from the first step to the last note.
func act_march() -> void:
	var story := get_tree().get_first_node_in_group(&"story") as MachineStory
	Events.notice.connect(func(text: String, _priority: int) -> void: say("notice: %s" % text))
	var reached := func(id: StringName) -> bool: return (get_tree().get_first_node_in_group(&"story") as MachineStory).goal == id
	expect(story.goal == &"walk", "the march begins: %s" % story.title)
	stick(0.2, 1.0)
	expect(await until(reached.bind(&"call"), 60.0), story.title)
	stick(0.0, 0.0)
	await tap(&"machine_horn")
	expect(await until(reached.bind(&"town"), 30.0), story.title)
	await _choose(&"warning")
	await tap(&"machine_horn")
	expect(await until(reached.bind(&"works"), 170.0), story.title)
	if _acts.has("back"):
		await come_back()
		story = get_tree().get_first_node_in_group(&"story") as MachineStory
		expect(story.goal == &"works" and story.company.fellows.size() == 3, "after coming back it still goes to the works")
	expect(await walk_to(story.get_goals()[0], 320.0, 420.0, true), "it reaches the works after %.0f s, %s" % [clock, story.title])
	stick(0.0, 0.0)
	expect(await until(reached.bind(&"light"), 5.0), story.title)
	for k in 5:
		await look_at_point(story.get_goals()[0] + Vector3(k * 20.0, 6.0, 0.0), 3.0)
		press(&"machine_fire")
		await until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.COOLING, 14.0)
		release(&"machine_fire")
		if story.goal != &"light":
			break
		expect(await walk_to(story.get_goals()[0], 190.0 - k * 30.0, 40.0), "closer")
		stick(0.0, 0.0)
	expect(await until(reached.bind(&"others"), 5.0), story.title)
	expect(await until(reached.bind(&"note"), 210.0), "%s; %d stand here" % [story.title, story.company.count_there()])
	await _choose(&"long")
	await until(func() -> bool: return will.horn.is_ready(), 30.0)
	await tap(&"machine_horn")
	expect(await until(func() -> bool: return Game.phase == Game.Phase.ENDED, 30.0), "the march ends: %s" % Game.outcome)
	say("result %s" % Game.stats)


func _choose(id: StringName) -> void:
	for k in MachineHorn.SIGNALS.size():
		if will.get_horn_signal().id == id:
			return
		await tap(&"machine_signal")


## Steer with the stick to a point like somebody who looks at the compass.
func walk_to(at: Vector3, near: float, seconds: float, hurry := false) -> bool:
	var there := func() -> bool:
		var way := Vector2(at.x - machine.walk.body.x, at.z - machine.walk.body.y)
		var off := angle_difference(will.driver.heading, HarrowLocomotion.yaw_of(way))
		stick(clampf(-off * 2.0, -1.0, 1.0), 1.0 if absf(off) < 0.8 else 0.2)
		if hurry and not will.powers.striding and will.powers.breath > 0.95 and absf(off) < 0.3:
			press(&"machine_stride")
		else:
			release(&"machine_stride")
		return way.length() < near
	return await until(there, seconds)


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
	# The valley round the camera has to be there first. Meanwhile the clock almost stands still.
	var guard := Time.get_ticks_msec() + 20000
	Engine.time_scale = 0.001
	while not Game.world.is_ready_at(Game.get_focus_position()) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	Engine.time_scale = 1.0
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
