extends Node
## First scene. Honours command-line options, then opens the main menu.
##
##   godot --path . -- --chapter=storm     start directly in a chapter
##   godot --path . -- --quality=0         use a graphics preset, 0..3, this time


func _ready() -> void:
	await get_tree().process_frame
	var chapter := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--chapter="):
			chapter = argument.get_slice("=", 1)
		elif argument.begins_with("--quality="):
			Settings.set_quality(clampi(argument.get_slice("=", 1).to_int(), 0, 3) as Settings.Quality)
	if not chapter.is_empty():
		Game.start_session(StringName(chapter))
	elif ResourceLoader.exists(Game.MENU_SCENE):
		get_tree().change_scene_to_file(Game.MENU_SCENE)
	else:
		Game.start_session(&"prologue")
