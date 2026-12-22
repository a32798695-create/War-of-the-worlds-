class_name UiChapters
extends UiScreen
## Where to begin. Moving through the list changes the weather over the valley
## behind the page, so each chapter shows its own sky before it is chosen. A
## finger picks first and begins with the button; keys and mouse begin at once.

signal chapter_focused(id: StringName)
signal begun(id: StringName)

const CHAPTERS: Array[Dictionary] = [
	{"id": &"prologue", "name": "Prologue", "time": "15:12", "text": "A quiet afternoon above Fennick. The county wants to know why the ground is humming."},
	{"id": &"storm", "name": "The Storm", "time": "15:37", "text": "Black cloud from a clear sky, and something yellow turning inside it."},
	{"id": &"wait", "name": "The Wait", "time": "16:02", "text": "Twenty-six strikes in one place. Then nothing at all, for three minutes."},
	{"id": &"emergence", "name": "The Emergence", "time": "16:24", "text": "The green opens. Do not stand and look."},
	{"id": &"invasion", "name": "Invasion", "time": "16:38", "text": "Hide, warn whoever will listen, and find a way out of the valley."},
	{"id": &"free_roam", "name": "Free Roam", "time": "Any time", "text": "The valley as it was. Nothing happens until you ask for it from the pause menu."},
]

var _words: Label
var _begin: UiEntry
var _picked: StringName = &"prologue"


func _ready() -> void:
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	frame.add_child(page)
	page.add_child(UiHeader.make("Begin", cancel))
	var list := GridContainer.new()
	list.columns = 2
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	list.add_theme_constant_override(&"h_separation", UiStyle.space(&"l"))
	list.add_theme_constant_override(&"v_separation", UiStyle.space(&"xs"))
	page.add_child(list)
	# Down the first column, then down the second.
	for i in CHAPTERS.size():
		var chapter := CHAPTERS[(i >> 1) + (i & 1) * 3]
		var entry := UiEntry.make(chapter.name, _choose.bind(chapter.id), chapter.time)
		entry.is_pick = true
		entry.custom_minimum_size.x = 570.0
		entry.focus_entered.connect(_show.bind(chapter))
		list.add_child(entry)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	var foot := UiStyle.row(&"xl")
	page.add_child(foot)
	_words = UiStyle.halo(UiStyle.text("", &"UiBody", true), 0.7)
	_words.custom_minimum_size = Vector2(1100.0, 150.0)
	_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_words)
	var apart := UiStyle.gap(0)
	apart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(apart)
	_begin = UiEntry.make("Begin", func() -> void: begun.emit(_picked))
	_begin.framed = true
	_begin.focus_mode = Control.FOCUS_NONE
	_begin.custom_minimum_size.x = 440.0
	foot.add_child(_begin)
	page.add_child(UiHints.make([[&"ui_accept", "Begin"], [&"ui_cancel", "Back"]]))


func _show(chapter: Dictionary) -> void:
	_picked = chapter.id
	_words.text = chapter.text
	chapter_focused.emit(chapter.id)


func _choose(id: StringName) -> void:
	if not UiDevice.is_touch():
		begun.emit(id)


func _process(delta: float) -> void:
	super(delta)
	_begin.visible = UiDevice.is_touch()
