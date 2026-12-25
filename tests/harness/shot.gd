extends Node
## Renders still images of any scene. Use through tools/common/shot.sh.
##
## Options after `--`:
##   --scene=res://path.tscn   scene to show (default: the full game)
##   --chapter=storm           Game.chapter to use with the full game
##   --shots=/abs/file.json    list of shots, or a single shot from
##   --cam=x,y,z --look=x,y,z [--fov=60] [--name=shot]
##   --out=/abs/dir            output folder
##   --quality=0..3            Settings preset (default 1, Medium: the phone the
##                             budgets are written for)
##   --touch                   behave like a phone: touch controls on screen
##   --mode=human|tripod       who the player is (default: human)
##
## Shot keys: name, cam and look ([x,y,z] or an expression that gives a Vector3), fov, frames (rendered before the
## capture, default 10), advance (seconds simulated first without rendering),
## ground (true: cam/look heights are above the terrain), hud (default false),
## run (expression evaluated first with Game, Events, Emergence, Settings, scene, tree,
## RenderingServer, Input, ResourceLoader), press (list of actions held down until the picture is taken),
## tell (expression evaluated and printed after the picture was taken),
## stand (put the player this many metres from the event, with a free view of it),
## at ("event" or "machine"), aim (metres above its foot to look at, default 14),
## view (without cam: which of the player's perspectives, see GameView.get_modes(); a
## person's is "eyes" unless told otherwise),
## guest ([house, number]: with cam, look at one of the people at home there after the advance).

var _options: Dictionary[String, String] = {}
var _scene: Node
var _camera := Camera3D.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--"):
			_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 0) if not argument.contains("=") else argument.substr(argument.find("=") + 1)
	_run.call_deferred()


func _run() -> void:
	# What a tool sets is nobody's own choice.
	Settings.path = "user://tool_settings.cfg"
	if not _options.has("mode"):
		Game.mode = Game.Mode.HUMAN
	Settings.set_quality(int(_options.get("quality", "1")) as Settings.Quality)
	# Software rendering is slow; the governor would shrink every picture.
	Settings.set_value(&"graphics", &"auto_resolution", false)
	var path: String = _options.get("scene", Game.SESSION_SCENE)
	Game.chapter = StringName(_options.get("chapter", "free_roam"))
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("shot: cannot load %s" % path)
		get_tree().quit(2)
		return
	await ViewPoint.first_frame(self)
	ViewPoint.draw(false)
	_scene = packed.instantiate()
	get_tree().root.add_child(_scene)
	if _scene is GameSession and not (_scene as GameSession).is_ready:
		await Events.session_ready
	if get_tree().root.find_children("*", "WorldEnvironment", true, false).is_empty():
		_add_daylight()
	_camera.far = 9000.0
	_camera.near = 0.08
	get_tree().root.add_child(_camera)
	for shot: Dictionary in _shots():
		await _take(shot)
		print("SHOT programs built so far %s, this process held %.0f MB at most" % [PhoneBudget.programs(), SystemFile.memory("VmHWM")])
	get_tree().quit()


## Neutral light for scenes that bring none of their own.
func _add_daylight() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.glow_enabled = true
	var holder := WorldEnvironment.new()
	holder.environment = environment
	get_tree().root.add_child(sun)
	get_tree().root.add_child(holder)


func _shots() -> Array:
	if _options.has("shots"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_options["shots"]))
		if parsed is Array:
			return parsed
		push_error("shot: bad shot list %s" % _options["shots"])
		return []
	return [{
		"name": _options.get("name", "shot"), "fov": float(_options.get("fov", "65")),
		"cam": Array(_options.get("cam", "0,30,80").split_floats(",")),
		"look": Array(_options.get("look", "0,5,0").split_floats(",")),
		"frames": int(_options.get("frames", "10")), "advance": float(_options.get("advance", "0")),
		"ground": _options.get("ground", "false") == "true", "run": _options.get("run", ""),
	}]


func _evaluate(text: String) -> Variant:
	var expression := Expression.new()
	if expression.parse(text, ["Game", "Events", "Emergence", "Settings", "scene", "tree", "RenderingServer", "Input", "ResourceLoader"]) != OK:
		push_error("shot: %s" % expression.get_error_text())
		return null
	var result: Variant = expression.execute([Game, Events, Emergence, Settings, _scene, get_tree(), RenderingServer, Input, ResourceLoader], self)
	if expression.has_execute_failed():
		push_error("shot: run failed: %s" % expression.get_error_text())
		return null
	return result


func _take(shot: Dictionary) -> void:
	if not str(shot.get("run", "")).is_empty():
		var result: Variant = _evaluate(shot["run"])
		if result is Signal:
			await result
	var from := _vector(shot.get("cam", [0, 30, 80]))
	var to := _vector(shot.get("look", [0, 5, 0]))
	if shot.get("ground", false):
		from.y += Game.world.get_height(from.x, from.z)
		to.y += Game.world.get_height(to.x, to.z)
	if shot.has("cam"):
		_camera.global_position = from
		_camera.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD)
		_camera.fov = shot.get("fov", 65.0)
		_camera.make_current()
		Game.world.set_focus(_camera)
		Game.population.set_focus(_camera)
		Game.machines.set_focus(_camera)
		Game.weather.set_focus(_camera)
	elif Game.view:
		var perspective := StringName(shot.get("view", "eyes" if Game.mode == Game.Mode.HUMAN else "behind"))
		if Game.view.get_modes().has(perspective) and Game.view.get_mode() != perspective:
			Game.view.set_mode(perspective)
	_set_hud_visible(shot.get("hud", false))
	if shot.has("stand"):
		ViewPoint.stand(float(shot["stand"]), str(shot.get("at", "event")), float(shot.get("aim", 14.0)))
	for action: String in shot.get("press", []):
		Input.action_press(action)
	await ViewPoint.play(float(shot.get("advance", 0.0)))
	if shot.has("guest"):
		ViewPoint.visit(_camera, int(shot["guest"][0]), int(shot["guest"][1]))
	var guard := Time.get_ticks_msec() + 45000
	if not shot.has("cam"):
		# Ground nobody goes to never gets ready, and the story would run on while waiting for it.
		from = Game.get_focus_position()
	if shot.has("stand"):
		ViewPoint.face(str(shot.get("at", "event")), float(shot.get("aim", 14.0)))
	while not Game.world.is_ready_at(from) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	ViewPoint.draw(true)
	for i in int(shot.get("frames", 10)):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if shot.has("tell"):
		print("SHOT %s tells %s" % [shot.get("name", "shot"), _evaluate(shot["tell"])])
	for action: String in shot.get("press", []):
		Input.action_release(action)
	var image := get_viewport().get_texture().get_image()
	ViewPoint.draw(false)
	var file := "%s/%s.png" % [_options.get("out", OS.get_user_data_dir()), shot.get("name", "shot")]
	image.save_png(file)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
	var memory := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var view := get_viewport()
	print("SHOT %s  draws=%d prims=%.2fM vram=%.0fMB ram=%.0fMB  (shadows: %d draws, %.2fM)  %s; %s" % [
		file, draws, triangles, memory, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000000.0,
		PhoneBudget.verdict(int(_options.get("quality", "1")), draws, triangles, memory), ViewPoint.company(view.get_camera_3d())])


## Three numbers, or an expression for a place that is only known when the game runs.
func _vector(place: Variant) -> Vector3:
	if place is String:
		var found: Variant = _evaluate(place)
		return found if found is Vector3 else Vector3.ZERO
	return Vector3(place[0], place[1], place[2])


func _set_hud_visible(on: bool) -> void:
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = on
