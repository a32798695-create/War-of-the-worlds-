extends TestCase
## Two ways to play one game: who the player is, what is kept of each, whose controls are whose,
## and the view that goes from one to the other.

const FILE := "user://test_modes.dat"

class Fixed extends GameView:
	var which: StringName = &"behind"

	func get_modes() -> Array[StringName]:
		return [&"behind", &"cinema"]

	func get_mode() -> StringName:
		return which

	func set_mode(mode: StringName) -> void:
		which = mode
		mode_changed.emit(mode)


var _usual := SavedSession.path


func before_each() -> void:
	Settings.path = "user://test_settings.cfg"
	SavedSession.path = FILE
	for mode: int in [0, 1]:
		SavedSession.clear(mode)


func after_each() -> void:
	for mode: int in [0, 1]:
		SavedSession.clear(mode)
	SavedSession.path = _usual
	Game.mode = Game.Mode.HUMAN
	Game.view = null
	Settings.set_value(&"gameplay", &"mode", 0)
	DirAccess.remove_absolute(Settings.path)
	Settings.path = Settings.PATH


func test_the_chosen_mode_is_remembered() -> void:
	Game.choose_mode(Game.Mode.TRIPOD)
	check_eq(Game.mode, Game.Mode.TRIPOD, "chosen")
	var file := ConfigFile.new()
	check_eq(file.load(Settings.path), OK, "written at once")
	check(str(file.get_value("gameplay", "mode")) == "1", "for the next start")
	Settings.set_value(&"gameplay", &"mode", 9)
	check_eq(int(Settings.get_value(&"gameplay", &"mode")), 1, "there are only two")
	Game.choose_mode(Game.Mode.HUMAN)


func test_each_mode_keeps_its_own_day() -> void:
	SavedSession.write({"chapter": "storm"}, Game.Mode.HUMAN)
	check(Game.has_saved_session(Game.Mode.HUMAN) and not Game.has_saved_session(Game.Mode.TRIPOD), "only a person's day")
	SavedSession.write({"chapter": "march"}, Game.Mode.TRIPOD)
	check_eq(SavedSession.read(Game.Mode.HUMAN).chapter, "storm", "the person's")
	check_eq(SavedSession.read(Game.Mode.TRIPOD).chapter, "march", "and the machine's")
	check_eq(SavedSession.path_of(0), FILE, "the file of the first versions is the person's")
	Game.mode = Game.Mode.TRIPOD
	check(Game.has_saved_session(), "asked without a mode it is the present one")
	SavedSession.clear(Game.Mode.TRIPOD)
	check(Game.has_saved_session(Game.Mode.HUMAN) and not Game.has_saved_session(), "each is forgotten by itself")


## From the menu into the valley: the page with the two cards goes after the menu whose sky it replaced.
func test_no_service_outlives_its_scene() -> void:
	var inert := Game.weather
	var menu := WeatherProvider.new()
	var page := WeatherProvider.new()
	add_child(menu)
	add_child(page)
	Game.weather = menu
	Game.weather = page
	Game.weather = menu
	remove_child(page)
	check(Game.weather == menu, "one that is no longer in use goes without a trace")
	var town := WorldProvider.new()
	add_child(town)
	Game.world = town
	menu.free()
	check(Game.weather == inert and Game.weather.get_wind_strength() >= 0.0, "the inert one takes its place at once")
	check(Game.world == town, "and only its place")
	town.free()
	check(is_instance_valid(Game.world) and Game.world.is_inside_tree() == false, "the ground as well")
	page.free()


func test_every_action_has_a_control_of_its_own() -> void:
	for action in PlayerControls.actions():
		check(InputMap.has_action(action), "%s exists" % action)
		check(PlayerControls.current(action, PlayerControls.Device.DESK) != null or action == &"photo_mode", "%s has a key" % action)
	var used := {}
	for action in PlayerControls.actions():
		for device: PlayerControls.Device in [PlayerControls.Device.DESK, PlayerControls.Device.PAD]:
			var event := PlayerControls.current(action, device)
			if event == null:
				continue
			var text := PlayerControls.to_text(event)
			for other: StringName in used.get(text, []):
				check(not PlayerControls.may_clash(action, other), "%s and %s both on %s" % [action, other, text])
			used[text] = used.get(text, []) + [action]


func test_the_same_key_serves_each_kind_of_player() -> void:
	check(not PlayerControls.may_clash(&"move_forward", &"drive_accelerate"), "nobody walks while driving")
	check(PlayerControls.may_clash(&"jump", &"flare"), "but one body does both")
	check(PlayerControls.may_clash(&"machine_fire", &"camera_mode"), "and the camera is everybody's")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	var after := PlayerControls.rebind({}, &"machine_scan", event)
	check(after.has(&"machine_scan") and after.has(&"machine_forward"), "two of the machine's swap")
	check(not after.has(&"move_forward") and not after.has(&"drive_accelerate"), "the others keep theirs: %s" % after)


func test_views_take_turns() -> void:
	var seen: Array[GameView] = []
	var note := func(view: GameView) -> void: seen.append(view)
	Events.view_changed.connect(note)
	var views: Array[Fixed] = []
	for i in 2:
		var view := Fixed.new()
		view.camera = Camera3D.new()
		view.add_child(view.camera)
		add_child(view)
		views.append(view)
	views[0].take_over()
	check(Game.view == views[0] and views[0].camera.current, "the first sees")
	views[1].take_over()
	views[1].take_over()
	check(Game.view == views[1] and views[1].camera.current and not views[0].camera.current, "now the second")
	check_eq(seen, [views[0], views[1]] as Array[GameView], "everybody hears of it once")
	Events.view_changed.disconnect(note)
	views[0].drag(Vector2(90, 0))
	views[1].drag(Vector2(90, -45))
	var turn := views[1].take_turn(0.016)
	check_near(turn.x, PI / 2.0, 0.001, "a finger turns by degrees")
	check_near(turn.y, -PI / 4.0, 0.001, "and lifts")
	check(views[1].take_turn(0.016) == Vector2.ZERO, "once")
	Settings.set_value(&"controls", &"invert_y", true)
	views[1].drag(Vector2(0, 45))
	check_near(views[1].take_turn(0.016).y, -PI / 4.0, 0.001, "the other way round for those who like it so")
	Settings.set_value(&"controls", &"invert_y", false)
	views[1].next_mode()
	check_eq(views[1].get_mode(), &"cinema", "the next perspective")
	views[1].next_mode()
	check_eq(views[1].get_mode(), &"behind", "and round again")


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	add_child(body)
	return body


func test_nothing_comes_between_camera_and_player() -> void:
	var space := (get_tree().root.get_viewport().find_world_3d() as World3D).direct_space_state
	var boom := CameraBoom.new()
	boom.reset(4.0)
	var pivot := Vector3(0, 1.6, 0)
	await wait_physics(2)
	check_near(boom.place(space, pivot, Vector3.BACK, 0.016).z, 4.0, 0.01, "in the open it is all the way out")
	var wall := _wall(Vector3(0, 1.5, 2.5), Vector3(6, 3, 0.2))
	await wait_physics(2)
	var at := boom.place(space, pivot, Vector3.BACK, 0.016)
	check(at.z < 2.4 and at.z > 1.9, "a wall brings it in at once: %.2f" % at.z)
	wall.queue_free()
	await wait_physics(2)
	var next := boom.place(space, pivot, Vector3.BACK, 0.1)
	check(next.z > at.z and next.z < 3.0, "and it goes out again slowly: %.2f" % next.z)
	for i in 60:
		next = boom.place(space, pivot, Vector3.BACK, 0.1)
	check_near(next.z, 4.0, 0.05, "until it is there")
	at = boom.place(space, pivot, Vector3(0, -0.9, 0.44).normalized(), 0.1)
	check(at.y >= boom.clearance - 0.01, "never under the ground: %.2f" % at.y)


func test_a_session_builds_the_player_of_its_mode() -> void:
	Game.on_test_ground = true
	for mode: Game.Mode in [Game.Mode.HUMAN, Game.Mode.TRIPOD]:
		Game.mode = mode
		Game.chapter = &"free_roam" if mode == Game.Mode.HUMAN else &"quiet"
		var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
		add_child(session)
		if not session.is_ready:
			await Events.session_ready
		await wait_physics(3)
		var ready := ResourceLoader.exists(GameSession.PARTS[mode][&"player"])
		check_eq(Game.mode, mode if ready else Game.Mode.HUMAN, "the mode it was started in")
		check(Game.player is MachinePlayer if Game.mode == Game.Mode.TRIPOD else Game.player is PlayerBody, "the right player")
		check(Game.player.is_in_group(&"player") and Game.view != null and Game.view.camera.current, "who sees")
		check(Game.interiors != null and Game.vehicles != null, "houses and cars are there, or their stand-ins")
		var state := session.save_state()
		check(int(state.mode) == Game.mode and state.has("interiors") and state.has("vehicles"), "and all of it is kept")
		session.queue_free()
		await wait_physics(2)
		check(Game.view == null and Game.player == null, "nothing stays behind")
	Game.on_test_ground = false
	Game.chapter = &"prologue"
	Game.set_phase(Game.Phase.MENU)
