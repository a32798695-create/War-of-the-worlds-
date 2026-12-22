extends "res://tests/harness/shot.gd"
## A shot harness that stays open: it loads the game once, then waits for jobs in a folder,
## so that shaders can be tuned without starting the game for every picture.
## Use through tools/world/kit/studio.sh. A job is a JSON file:
##   {"out": "/abs/dir", "shots": [...]}      shots as in tests/harness/shot.gd
## Shader files are read again before every job.

const IDLE_MS := 150


func _run() -> void:
	Settings.set_quality(int(_options.get("quality", "2")) as Settings.Quality)
	Game.chapter = StringName(_options.get("chapter", "free_roam"))
	RenderingServer.render_loop_enabled = false
	_scene = (load(Game.SESSION_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(_scene)
	if not (_scene as GameSession).is_ready:
		await Events.session_ready
	if get_tree().root.find_children("*", "WorldEnvironment", true, false).is_empty():
		_add_daylight()
	_camera.far = 9000.0
	_camera.near = 0.08
	get_tree().root.add_child(_camera)
	var folder: String = _options["jobs"]
	print("STUDIO ready")
	while true:
		var job := folder.path_join("job.json")
		if not FileAccess.file_exists(job):
			OS.delay_msec(IDLE_MS)
			await get_tree().process_frame
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(job))
		DirAccess.remove_absolute(job)
		if parsed is Dictionary:
			_reload_shaders()
			_options["out"] = parsed["out"]
			for shot: Dictionary in parsed["shots"]:
				await _take(shot)
		FileAccess.open(folder.path_join("done"), FileAccess.WRITE).store_string("ok")


func _reload_shaders() -> void:
	var dir := "res://shaders/world/"
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "gdshader":
			var shader := load(dir + file) as Shader
			var code := _inline(FileAccess.get_file_as_string(dir + file), dir)
			if shader.code != code:
				shader.code = code


func _inline(code: String, dir: String) -> String:
	var out := PackedStringArray()
	for line: String in code.split("\n"):
		if line.begins_with("#include"):
			out.append(_inline(FileAccess.get_file_as_string(dir + line.get_slice("\"", 1).get_file()), dir))
		else:
			out.append(line)
	return "\n".join(out)
