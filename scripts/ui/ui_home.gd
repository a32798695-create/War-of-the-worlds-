class_name UiHome
extends UiScreen
## First page of the main menu: the title over its pen line, playing first and
## everything else in a row below it.

signal chosen(id: StringName)

const SMALL: Array[Array] = [
	[&"settings", "Settings"], [&"controls", "Controls"], [&"credits", "Credits"], [&"exit", "Exit"],
]

var _trace := UiTrace.new()
var _continue: UiEntry
var _play: UiEntry


func _ready() -> void:
	can_cancel = false
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 1000.0
	frame.add_child(page)
	page.add_child(UiStyle.gap(22))
	var title := UiStyle.text("HOLLOW GROUND", &"UiTitle")
	title.add_theme_constant_override(&"line_spacing", 0)
	page.add_child(title)
	_trace.custom_minimum_size = Vector2(980, 74)
	_trace.unrest = 0.07
	page.add_child(_trace)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	var first := UiStyle.row(&"m")
	_continue = UiEntry.make("Continue", chosen.emit.bind(&"continue"))
	_play = UiEntry.make("Play", chosen.emit.bind(&"play"))
	for entry: UiEntry in [_continue, _play]:
		entry.framed = true
		entry.custom_minimum_size.x = 460.0
		entry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		first.add_child(entry)
	page.add_child(first)
	var small := UiStyle.row(&"s")
	for entry in SMALL:
		if entry[0] == &"exit" and not can_exit():
			continue
		var button := UiEntry.make(entry[1], chosen.emit.bind(entry[0]))
		button.style = &"subheading"
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		small.add_child(button)
	page.add_child(small)
	page.add_child(UiHints.make([[&"ui_accept", "Choose"]]))


## Apps on an iPhone do not close themselves.
static func can_exit() -> bool:
	return not OS.has_feature("ios") and not OS.has_feature("web")


func _opened() -> void:
	_continue.visible = Game.has_saved_session()
	_play.quiet = _continue.visible
	if _continue.visible:
		_continue.note = saved_moment(SavedSession.read(Game.mode))


func _first_focus() -> Control:
	return _continue if _continue.visible else _play


## Chapter and hour of a stored day, e.g. "The Storm, 15:41".
static func saved_moment(state: Dictionary) -> String:
	var name_ := ""
	for chapter in UiChapters.CHAPTERS:
		if String(chapter.id) == str(state.get("chapter", "")):
			name_ = chapter.name
	var weather: Dictionary = state.get("weather", {})
	var hour := UiPause.clock(float(weather.get("hour", 15.2)))
	return hour if name_.is_empty() else "%s, %s" % [name_, hour]


func trace_jolt(power: float) -> void:
	_trace.jolt(power)
