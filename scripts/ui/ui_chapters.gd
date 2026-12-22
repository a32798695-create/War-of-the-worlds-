class_name UiChapters
extends UiScreen
## Where to begin. Moving through the list changes the weather over the valley
## behind the page, so each chapter shows its own sky before it is chosen.

signal chapter_focused(id: StringName)

const CHAPTERS: Array[Dictionary] = [
	{"id": &"prologue", "name": "Prologue", "time": "15:12", "text": "A quiet afternoon above Fennick. The county wants to know why the ground is humming."},
	{"id": &"storm", "name": "The Storm", "time": "15:37", "text": "Black cloud from a clear sky, and something yellow turning inside it."},
	{"id": &"wait", "name": "The Wait", "time": "16:02", "text": "Twenty-six strikes in one place. Then nothing at all, for three minutes."},
	{"id": &"emergence", "name": "The Emergence", "time": "16:24", "text": "The green opens. Do not stand and look."},
	{"id": &"invasion", "name": "Invasion", "time": "16:38", "text": "Hide, warn whoever will listen, and find a way out of the valley."},
	{"id": &"free_roam", "name": "Free Roam", "time": "Any time", "text": "The valley as it was. Nothing happens until you ask for it from the pause menu."},
]

var _words: Label


func _ready() -> void:
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"m")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 780.0
	frame.add_child(page)
	page.add_child(UiStyle.text("Begin", &"UiHeading"))
	page.add_child(UiStyle.gap(8))
	for chapter in CHAPTERS:
		var entry := UiEntry.make(chapter.name, _begin.bind(chapter.id), chapter.time)
		entry.focus_entered.connect(_show.bind(chapter))
		page.add_child(entry)
	page.add_child(UiStyle.gap(12))
	_words = UiStyle.text("", &"UiBody", true)
	_words.custom_minimum_size = Vector2(700, 110)
	page.add_child(_words)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	page.add_child(UiHints.make([[&"ui_accept", "Begin"], [&"ui_cancel", "Back"]]))


func _show(chapter: Dictionary) -> void:
	_words.text = chapter.text
	chapter_focused.emit(chapter.id)


func _begin(id: StringName) -> void:
	Sfx.play_ui(&"ui_start")
	UiLoading.begin(get_tree(), id)
