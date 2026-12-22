class_name UiHome
extends UiScreen
## First page of the main menu: the title over its pen line, and the entries.

signal chosen(id: StringName)

const ENTRIES: Array[Array] = [
	[&"play", "Play"], [&"settings", "Settings"], [&"controls", "Controls"], [&"credits", "Credits"], [&"exit", "Exit"],
]

var _trace := UiTrace.new()
var _intro := 0.0


func _ready() -> void:
	can_cancel = false
	var frame := UiFrame.make(1820.0)
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 900.0
	frame.add_child(page)
	page.add_child(UiStyle.gap(26))
	var title := UiStyle.text("HOLLOW GROUND", &"UiTitle")
	title.add_theme_constant_override(&"line_spacing", 0)
	page.add_child(title)
	_trace.custom_minimum_size = Vector2(900, 74)
	_trace.unrest = 0.07
	page.add_child(_trace)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	var list := UiStyle.column(&"xs")
	list.custom_minimum_size.x = 460.0
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for entry in ENTRIES:
		list.add_child(UiEntry.make(entry[1], func() -> void: chosen.emit(entry[0])))
	page.add_child(list)
	page.add_child(UiStyle.gap(36))
	page.add_child(UiHints.make([[&"ui_accept", "Choose"]]))


func trace_jolt(power: float) -> void:
	_trace.jolt(power)
