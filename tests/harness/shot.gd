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
##
## Shot keys: name, cam [x,y,z], look [x,y,z], fov, frames (rendered before the
## capture, default 10), advance (seconds simulated first without rendering),
## ground (true: cam/look heights are above the terrain), hud (default false),
## run (expression evaluated first with Game, Events, Emergence, Settings, scene).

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
	await _first_frame()
	RenderingServer.render_loop_enabled = false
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
	get_tree().quit()


## Neutral light for scenes that bring none of their own.
## The renderer builds some tables during its very first 3D frame and runs waiting commands in the
## middle of it. The game's menu draws that frame long before the valley exists; so does this.
func _first_frame() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	await RenderingServer.frame_post_draw
	camera.queue_free()
	await get_tree().process_frame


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


func _take(shot: Dictionary) -> void:
	if not str(shot.get("run", "")).is_empty():
		var expression := Expression.new()
		if expression.parse(shot["run"], ["Game", "Events", "Emergence", "Settings", "scene", "tree"]) == OK:
			var result: Variant = expression.execute([Game, Events, Emergence, Settings, _scene, get_tree()], self)
			if expression.has_execute_failed():
				push_error("shot: run failed: %s" % expression.get_error_text())
			elif result is Signal:
				await result
		else:
			push_error("shot: %s" % expression.get_error_text())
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
	_set_hud_visible(shot.get("hud", false))
	if shot.has("stand"):
		_stand(float(shot["stand"]), str(shot.get("at", "event")), float(shot.get("aim", 14.0)))
	var until := float(shot.get("advance", 0.0))
	var simulated := 0.0
	while simulated < until:
		await get_tree().physics_frame
		simulated += get_physics_process_delta_time()
	var guard := Time.get_ticks_msec() + 45000
	if shot.has("stand"):
		from = (Game.player as Node3D).global_position
		_face(str(shot.get("at", "event")), float(shot.get("aim", 14.0)))
	while not Game.world.is_ready_at(from) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in int(shot.get("frames", 10)):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	var file := "%s/%s.png" % [_options.get("out", OS.get_user_data_dir()), shot.get("name", "shot")]
	image.save_png(file)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
	var memory := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var view := get_viewport()
	print("SHOT %s  draws=%d prims=%.2fM vram=%.0fMB ram=%.0fMB  (shadows: %d draws, %.2fM)  %s" % [
		file, draws, triangles, memory, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000000.0,
		PhoneBudget.verdict(int(_options.get("quality", "1")), draws, triangles, memory)])


## Where the event or the nearest machine is.
func _subject(what: String) -> Vector3:
	if what == "machine" and not Game.machines.get_machines().is_empty():
		return Game.machines.get_machines()[0].global_position
	return Emergence.primary.position() if Emergence.primary else Vector3.ZERO


## Put the player on open ground, this far from the event or machine and with a free view of it.
func _stand(far: float, what: String, aim: float) -> void:
	var goal := _subject(what)
	var best := goal + Vector3(far, 0.0, 0.0)
	var best_score := -INF
	for ring: float in [1.0, 0.88, 1.12, 0.76, 1.24]:
		for k in 40:
			var p := goal + Vector3(cos(TAU * k / 40.0), 0.0, sin(TAU * k / 40.0)) * far * ring
			p.y = Game.world.get_height(p.x, p.z)
			if Game.world.get_water_depth(p.x, p.z) > 0.05 or Game.world.is_sheltered(p):
				continue
			var score := -absf(ring - 1.0) * 6.0
			for up: float in [3.0, 12.0, 28.0]:
				if Game.world.has_line_of_sight(p + Vector3.UP * 1.7, Vector3(goal.x, Game.world.get_height(goal.x, goal.z) + up, goal.z)):
					score += 5.0
			if Game.world.get_surface(p.x, p.z) == WorldProvider.Surface.ASPHALT:
				score += 2.0
			if score > best_score:
				best_score = score
				best = p
	(Game.player as PlayerBody).place(best + Vector3.UP * 0.1, 0.0)
	_face(what, aim)


func _face(what: String, aim: float) -> void:
	var view := (Game.player as PlayerBody).view
	var goal := _subject(what)
	var away := Vector3(goal.x, Game.world.get_height(goal.x, goal.z) + aim, goal.z) - view.global_position
	view.yaw = atan2(-away.x, -away.z)
	view.pitch = asin(clampf(away.normalized().y, -1.0, 1.0))


func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _set_hud_visible(on: bool) -> void:
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = on
