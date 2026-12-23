class_name UiReport
extends UiScreen
## How the game runs on this device, for testers to copy. It shows what Game.report
## wrote down; from here nothing goes anywhere but to the clipboard.

## How long the button says that it worked.
const SAID := 2.0

var _words: Label
var _scroll := UiScroll.new()
var _copy: UiEntry
var _said := 0.0


func _ready() -> void:
	add_child(UiStyle.shade(1.0, 0.92, 0.80))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	frame.add_child(page)
	var top := UiStyle.row(&"xl")
	page.add_child(top)
	var header := UiHeader.make("Test report", cancel)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(header)
	_copy = UiEntry.make("Copy", copy)
	_copy.framed = true
	_copy.custom_minimum_size.x = 420.0
	_copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	top.add_child(_copy)
	page.add_child(UiStyle.text("Shows how the game runs on this phone. Nothing is sent. Copy it and paste it wherever you like.", &"UiSmall", true))
	page.add_child(UiStyle.gap(12))
	page.add_child(_scroll)
	_words = UiStyle.text("", &"UiReading", true)
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.88))
	_scroll.add_child(_words)
	page.add_child(UiHints.make([[&"ui_accept", "Copy"], [&"ui_cancel", "Back"]]))


func _opened() -> void:
	_words.text = Game.report.text()
	_scroll.scroll_vertical = 0
	_said = 0.0
	_copy.caption = "Copy"


func _first_focus() -> Control:
	return _copy


func copy() -> void:
	DisplayServer.clipboard_set(_words.text)
	_copy.caption = "Copied"
	_said = SAID


## Keys and stick read on without a bar to grab.
func _process(delta: float) -> void:
	super(delta)
	if _said > 0.0:
		_said -= delta
		if _said <= 0.0:
			_copy.caption = "Copy"
	if is_open and not is_covered:
		_scroll.scroll_vertical += roundi(Input.get_axis(&"ui_up", &"ui_down") * delta * 900.0)
