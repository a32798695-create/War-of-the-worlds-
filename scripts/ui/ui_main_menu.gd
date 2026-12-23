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
var question := UiQuestion.new()


func _ready() -> void:
	Emergence.reset()
	Game.set_phase(Game.Phase.MENU)
	layer.add_child(stack)
	home.chosen.connect(_on_chosen)
	chapters.chapter_focused.connect(backdrop.show_chapter)
	chapters.begun.connect(_on_begun)
	stack.depth_changed.connect(_on_depth_changed)
	backdrop.thundered.connect(home.trace_jolt)
	stack.keep([chapters, settings, credits, question])
	stack.push(home)
	if OS.has_feature("mobile"):
		tell_about_last_run()


## Once after a run that stopped by itself.
func tell_about_last_run() -> void:
	var report := Game.report
	if not report.ended_badly or report.told:
		return
	report.told = true
	var words := "The test report tells what happened."
	if report.eased:
		words = "Graphics are one step lower now, so that this phone has it easier. You can change them under Settings. " + words
	question.ask("The last game stopped by itself", words, "Go on", "Show the report", func() -> void:
		settings.start_page = &"report"
		stack.push(settings))
	stack.push(question)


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
			Sfx.play_ui(&"ui_start")
			UiLoading.resume(get_tree())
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
			_leave()


## Beginning a chapter gives up the day that was interrupted, so ask first.
func _on_begun(chapter: StringName) -> void:
	var begin := func() -> void:
		Sfx.play_ui(&"ui_start")
		UiLoading.begin(get_tree(), chapter)
	if Game.has_saved_session():
		question.ask("Begin a new day?", "You left one unfinished: %s. It will be lost." % UiHome.saved_moment(SavedSession.read()),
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
