extends Node
## First scene. Honours command-line options, then opens the main menu.
##
##   godot --path . -- --chapter=storm     start directly in a chapter
##   godot --path . -- --quality=0         use a graphics preset, 0..3, this time
##   godot --path . -- --test-ground       the flat test ground instead of the valley
##   godot --path . -- --stay=6            close the game that long after a chapter stands


func _ready() -> void:
	await get_tree().process_frame
	var chapter := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--chapter="):
			chapter = argument.get_slice("=", 1)
		elif argument.begins_with("--quality="):
			Settings.set_quality(clampi(argument.get_slice("=", 1).to_int(), 0, 3) as Settings.Quality)
		elif argument == "--test-ground":
			Game.on_test_ground = true
		elif argument.begins_with("--stay="):
			_leave_after(argument.get_slice("=", 1).to_float())
	if Game.report.ended_badly:
		var page := LastRunPage.new()
		add_child(page)
		await page.finished
		page.queue_free()
	if not chapter.is_empty():
		Game.start_session(StringName(chapter))
	elif ResourceLoader.exists(Game.MENU_SCENE):
		get_tree().change_scene_to_file(Game.MENU_SCENE)
	else:
		Game.start_session(&"prologue")


## For tests of the finished package. Static, because this scene is gone by then.
static func _leave_after(seconds: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await Events.session_ready
	await tree.create_timer(seconds).timeout
	tree.quit()
