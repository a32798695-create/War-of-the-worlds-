extends Node
## Does the game keep the memory it needs, or does it need more and more? Plays with the picture
## on, walks through the valley and notes the memory of the whole process. Use through
## tools/common/growth.sh.
##
##   --chapter=prologue   Game.chapter to start in
##   --seconds=300        how long to play, in seconds of the game
##   --every=20           how often to note it
##   --quality=0..3       Settings preset (default 0, Low)

var _options: Dictionary[String, String] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.set_quality(int(_options.get("quality", "0")) as Settings.Quality)
	Game.chapter = StringName(_options.get("chapter", "prologue"))
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	var ends := float(_options.get("seconds", "300"))
	var every := float(_options.get("every", "20"))
	var clock := 0.0
	var next := 0.0
	var turn := 0.0
	var player := Game.player as PlayerBody
	while clock < ends:
		if clock >= next:
			next += every
			_note(clock)
		# Wander: always on, a little to one side, and turn back at the edge of the towns.
		turn -= get_physics_process_delta_time()
		if turn <= 0.0:
			turn = 6.0
			var from_centre := Vector2(player.global_position.x, player.global_position.z)
			player.view.yaw += 0.5 if from_centre.length() < 900.0 else 2.4
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_note(clock)
	get_tree().quit()


func _note(clock: float) -> void:
	var now := {
		"process": _resident(), "engine": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
	}
	var at := (Game.player as Node3D).global_position
	print("GROWTH %5.0f s  process %5.0f MB  engine %4.0f MB  video %4.0f MB  objects %6d  resources %5d  orphans %3d   at (%.0f, %.0f) %s" % [
		clock, now.process, now.engine, now.video, now.objects, now.resources, now.orphans, at.x, at.z, Game.Phase.keys()[Game.phase]])


## Memory of the process in megabytes, everything included.
func _resident() -> float:
	for line: String in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if line.begins_with("VmRSS"):
			return line.get_slice(":", 1).to_float() / 1024.0
	return 0.0
