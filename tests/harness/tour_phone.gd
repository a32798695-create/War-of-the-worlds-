extends Node
## Looks at everything that lies over the game, on every shape of glass: the page with the two cards, the
## three layouts under the thumbs, the pages, and how a march ends. Prints how many draws each takes.
##
##   godot --path . --resolution 1024x460 --fixed-fps 10 res://tests/harness/tour_phone.tscn -- --touch --out=/abs/folder
##
## Options: --parts=modes,foot,drive,machine,result,settings (default: all); --sizes=1024x440,1024x768;
## --quality=0..3 (default 1); --still=/abs/picture.png stands behind the layouts, because the world itself
## is not drawn there: these pictures are about what lies over it. Run it through tools/common/heavy.sh
## and tools/common/on_display.sh. The page with the cards is the only part with 3D. Six steps of the physics
## fit into one picture, so with fewer than ten pictures a second cars and machines would live in slow motion.

const PAGES: Array[StringName] = [&"graphics", &"audio", &"touch", &"controls", &"camera", &"gameplay"]

var _out := ""
var _sizes: Array[Vector2i] = []
var _still := TextureRect.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _option(key: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % key):
			return argument.get_slice("=", 1)
	return fallback


func _run() -> void:
	Settings.path = "user://tool_settings.cfg"
	Settings.set_quality(int(_option("quality", "1")) as Settings.Quality)
	UiDevice.use(PlayerControls.Device.TOUCH)
	_out = _option("out", OS.get_user_data_dir())
	DirAccess.make_dir_recursive_absolute(_out)
	for size in _option("sizes", "1024x440,1024x768").split(","):
		_sizes.append(Vector2i(int(size.get_slice("x", 0)), int(size.get_slice("x", 1))))
	var under := CanvasLayer.new()
	under.layer = -10
	add_child(under)
	_still.set_anchors_preset(Control.PRESET_FULL_RECT)
	_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var picture := _option("still", "")
	if not picture.is_empty():
		_still.texture = ImageTexture.create_from_image(Image.load_from_file(picture))
	under.add_child(_still)
	get_tree().root.disable_3d = true
	for part in _option("parts", "modes,foot,drive,machine,result,settings").split(","):
		await call(&"_part_" + part)
	get_tree().quit()


## Let the interface run for a while.
func _wait(seconds: float) -> void:
	var clock := 0.0
	while clock < seconds:
		await get_tree().process_frame
		clock += get_process_delta_time()


func _shoot(what: String) -> void:
	for size in _sizes:
		if get_window().size != size:
			get_window().size = size
		await _wait(0.5)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%dx%d.png" % [_out, what, size.x, size.y])
		print("PHONE %s %s: %d draws" % [what, size, get_tree().root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])


func _part_modes() -> void:
	var menu := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as UiMainMenu
	add_child(menu)
	# The cards open long before the stage behind them is built; their pictures fade in then.
	for i in 2000:
		var stage := get_tree().root.find_children("*", "UiModeStage", true, false)
		if not stage.is_empty() and (stage[0] as UiModeStage).is_built:
			break
		await get_tree().process_frame
	menu.stack.push(menu.modes)
	for side in 2:
		menu.modes.choose(side)
		await _wait(1.5)
		await _shoot("modes_%s" % ["human", "tripod"][side])
	menu.queue_free()
	await _wait(0.2)


func _begin(mode: Game.Mode, chapter: StringName) -> UiGameHud:
	Game.on_test_ground = true
	Game.mode = mode
	Game.chapter = chapter
	Game.outcome = &""
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	await _wait(0.2)
	return session.find_children("*", "UiGameHud", true, false)[0] as UiGameHud


func _end(hud: UiGameHud) -> void:
	var session: Node = hud
	while not session is GameSession:
		session = session.get_parent()
	session.queue_free()
	await _wait(0.2)


func _part_foot() -> void:
	var hud := await _begin(Game.Mode.HUMAN, &"free_roam")
	await _wait(4.0)
	await _shoot("foot")
	await _end(hud)


## Steering by arrows, with the wheel, and by tilting.
func _part_drive() -> void:
	var hud := await _begin(Game.Mode.HUMAN, &"free_roam")
	var player := Game.player as PlayerBody
	player.place(Vector3(60, Game.world.get_floor_height(60, 200) + 0.02, 200), 0.0)
	(Game.vehicles as VehicleFleet).bring(-2, &"car_a", Transform3D(Basis.IDENTITY, Vector3(62.4, Game.world.get_floor_height(62.4, 200) + 0.02, 200)))
	await _wait(1.0)
	Game.vehicles.toggle_ride()
	await _wait(4.0)
	Input.action_press(&"drive_accelerate")
	await _wait(2.5)
	for way in 3:
		Settings.set_value(&"controls", &"drive_controls", way)
		await _shoot("drive_%s" % ["arrows", "wheel", "tilt"][way])
	Input.action_release(&"drive_accelerate")
	Settings.set_value(&"controls", &"drive_controls", 0)
	await _end(hud)


func _lead() -> UiGameHud:
	var hud := await _begin(Game.Mode.TRIPOD, &"quiet")
	for i in 100:
		if (Game.player as MachinePlayer).is_in_control():
			break
		await _wait(0.5)
	await _wait(3.0)
	return hud


func _part_machine() -> void:
	var hud := await _lead()
	await _shoot("machine")
	await _end(hud)


func _part_result() -> void:
	var hud := await _lead()
	Game.end_session(&"done")
	await _wait(9.0)
	await _shoot("result")
	await _end(hud)


func _part_settings() -> void:
	var hud := await _begin(Game.Mode.HUMAN, &"free_roam")
	for page in PAGES:
		var settings := UiSettings.new()
		settings.start_page = page
		hud.stack.push(settings)
		await _wait(1.0)
		await _shoot("settings_%s" % page)
		hud.stack.pop()
		await _wait(0.6)
	await _end(hud)
