extends Node
## First scene. Honours command-line options, then opens the main menu.
##
##   godot --path . -- --chapter=storm     start directly in a chapter


func _ready() -> void:
	await get_tree().process_frame
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--chapter="):
			Game.start_session(StringName(argument.get_slice("=", 1)))
			return
	if ResourceLoader.exists(Game.MENU_SCENE):
		get_tree().change_scene_to_file(Game.MENU_SCENE)
	else:
		Game.start_session(&"prologue")
