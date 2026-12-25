class_name UiMainMenu
extends Node
## The front of the game: a list of entries over a live view of the valley under
## the storm, then the two sides to play, then their chapters. Root of main_menu.tscn.

@export var backdrop: UiBackdrop
@export var layer: CanvasLayer

var stack := UiStack.new()
var home := UiHome.new()
var modes := UiModes.new()
var chapters := UiChapters.new()
var settings := UiSettings.new()
var credits := UiCredits.new()
var question := UiQuestion.new()

var _veil: Tween


func _ready() -> void:
	Emergence.reset()
	Game.set_phase(Game.Phase.MENU)
	layer.add_child(stack)
	home.chosen.connect(_on_chosen)
	modes.resumed.connect(_resume)
	modes.begun.connect(_on_begun)
	modes.chapters_asked.connect(func() -> void: stack.push(chapters))
	modes.covering.connect(_on_covering)
	chapters.chapter_focused.connect(backdrop.show_chapter)
	chapters.begun.connect(_on_begun)
	stack.depth_changed.connect(_on_depth_changed)
	backdrop.thundered.connect(home.trace_jolt)
	stack.keep([modes, chapters, settings, credits, question])
	stack.push(home)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## The back gesture closes a page like Escape, and asks at the first one.
func go_back() -> void:
	if stack.depth() > 1:
		stack.top().cancel()
	elif stack.top() == home and UiHome.can_exit():
		question.ask("Leave the game?", "", "Stay", "Leave", _leave)
		stack.push(question)


func _on_chosen(id: StringName) -> void:
	match id:
		&"continue":
			_resume()
		&"play":
			stack.push(modes)
		&"settings":
			settings.start_page = &"graphics"
			stack.push(settings)
		&"controls":
			settings.start_page = &"controls"
			stack.push(settings)
		&"credits":
			stack.push(credits)
		&"exit":
			_leave()


func _resume() -> void:
	Sfx.play_ui(&"ui_start")
	UiLoading.resume(get_tree())


## The valley behind the mode page need not be drawn once the page has come up in front of it.
func _on_covering(on: bool) -> void:
	backdrop.rest(on)
	if _veil:
		_veil.kill()
	if not on:
		get_viewport().disable_3d = false
		return
	_veil = create_tween()
	_veil.tween_callback(func() -> void: get_viewport().disable_3d = true).set_delay(UiStyle.seconds(&"page"))


func _exit_tree() -> void:
	get_viewport().disable_3d = false


## Beginning a chapter gives up the day that was interrupted, so ask first.
func _on_begun(chapter: StringName) -> void:
	var begin := func() -> void:
		Sfx.play_ui(&"ui_start")
		UiLoading.begin(get_tree(), chapter)
	if Game.has_saved_session():
		question.ask("Begin a new day?", "You left one unfinished: %s. It will be lost." % UiHome.saved_moment(SavedSession.read(Game.mode)),
				"Keep it", "Begin anew", begin)
		stack.push(question)
	else:
		begin.call()


func _leave() -> void:
	Settings.save_settings()
	get_tree().quit()


func _on_depth_changed(_depth: int) -> void:
	if stack.top() == home:
		backdrop.show_chapter(&"")
