class_name UiMainMenu
extends Node
## The front of the game: a list of entries over a live view of the valley under
## the storm. Root of main_menu.tscn.

@export var backdrop: UiBackdrop
@export var layer: CanvasLayer

var stack := UiStack.new()
var home := UiHome.new()
var chapters := UiChapters.new()
var settings := UiSettings.new()
var credits := UiCredits.new()


func _ready() -> void:
	Emergence.reset()
	Game.set_phase(Game.Phase.MENU)
	layer.add_child(stack)
	home.chosen.connect(_on_chosen)
	chapters.chapter_focused.connect(backdrop.show_chapter)
	stack.depth_changed.connect(_on_depth_changed)
	backdrop.thundered.connect(home.trace_jolt)
	stack.keep([chapters, settings, credits])
	stack.push(home)


func _on_chosen(id: StringName) -> void:
	match id:
		&"play":
			stack.push(chapters)
		&"settings":
			settings.start_page = &"graphics"
			stack.push(settings)
		&"controls":
			settings.start_page = &"controls"
			stack.push(settings)
		&"credits":
			stack.push(credits)
		&"exit":
			Settings.save_settings()
			get_tree().quit()


func _on_depth_changed(_depth: int) -> void:
	if stack.top() == home:
		backdrop.show_chapter(&"")
