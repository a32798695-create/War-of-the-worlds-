class_name LastRunPage
extends Control
## The report of a run that died, shown before anything heavy is loaded. So it can be
## copied even when the menu is what fails. It needs nothing but the theme.

signal finished

const THEME := "res://resources/ui/theme.tres"
const PAPER := Color(0.925, 0.902, 0.851)
const INK := Color(0.035, 0.04, 0.046)

var _copy: Button


func _ready() -> void:
	# Already in the tree: anchors alone would keep the size it has now, which is none.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(THEME):
		theme = load(THEME)
	var back := ColorRect.new()
	back.color = INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var edge := MarginContainer.new()
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		edge.add_theme_constant_override("margin_" + side, 150)
	for side: String in ["top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 60)
	add_child(edge)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 26)
	edge.add_child(column)
	column.add_child(_words("The last session stopped by itself", &"UiHeading"))
	column.add_child(_words("This report says what happened. Nothing has been sent. Copy it and pass it on, so that it can be put right.", &"UiSmall"))
	if Game.report.eased:
		column.add_child(_words("Graphics are one step lower now, so that this phone has it easier. You can change them under Settings.", &"UiSmall"))
	var pages := ScrollContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(pages)
	var report := _words(Game.report.text(), &"UiReading")
	report.add_theme_font_size_override(&"font_size", 28)
	pages.add_child(report)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 40)
	column.add_child(row)
	_copy = _button("Copy the report", func() -> void:
		DisplayServer.clipboard_set(report.text)
		_copy.text = "Copied")
	row.add_child(_copy)
	var go := _button("Go on", finished.emit)
	row.add_child(go)
	go.grab_focus()


func _words(content: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = content
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button(caption: String, then: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(520, 130)
	for state: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(PAPER, 0.18 if state == &"pressed" else 0.06)
		box.border_color = Color(PAPER, 0.9 if state in [&"hover", &"focus"] else 0.45)
		box.set_border_width_all(3)
		box.set_corner_radius_all(6)
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(then)
	return button
