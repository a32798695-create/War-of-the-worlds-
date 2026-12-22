class_name UiQuestion
extends UiScreen
## Asks before something that cannot be taken back. Going back always means no.

var _then: Callable

var _title: Label
var _words: Label
var _yes: UiEntry
var _no: UiEntry


func _ready() -> void:
	var veil := ColorRect.new()
	veil.color = UiStyle.color(&"ink", 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var column := UiStyle.column(&"m")
	column.custom_minimum_size.x = 960.0
	holder.add_child(column)
	_title = UiStyle.text("", &"UiHeading", true)
	column.add_child(_title)
	_words = UiStyle.text("", &"UiBody", true)
	_words.add_theme_color_override(&"font_color", UiStyle.color(&"dim"))
	column.add_child(_words)
	column.add_child(UiStyle.gap(12))
	var answers := UiStyle.row(&"l")
	column.add_child(answers)
	_no = UiEntry.make("", _answer.bind(false))
	_yes = UiEntry.make("", _answer.bind(true))
	_yes.quiet = true
	for answer: UiEntry in [_no, _yes]:
		answer.framed = true
		answer.size_flags_stretch_ratio = 1.0
		answers.add_child(answer)


## `then` is called for yes. The harmless answer comes first and has the focus.
func ask(title: String, words: String, no: String, yes: String, then: Callable) -> void:
	_then = then
	_title.text = title
	_words.text = words
	_words.visible = not words.is_empty()
	_no.caption = no
	_yes.caption = yes


func _answer(yes: bool) -> void:
	close_requested.emit()
	if yes:
		_then.call()


func cancel() -> void:
	Sfx.play_ui(&"ui_back")
	_answer(false)
