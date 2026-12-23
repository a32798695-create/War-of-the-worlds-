class_name UiCapture
extends UiScreen
## After the light has taken the player: go on, or let the story end here. The
## page stands on the light itself, so it is written in ink.

signal chosen(id: StringName)


func _ready() -> void:
	can_cancel = false
	add_child(UiMotes.new())
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var column := UiStyle.column(&"s")
	column.custom_minimum_size.x = 1000.0
	holder.add_child(column)
	column.add_child(_ink(UiStyle.text("The light has you", &"UiHeading"), 1.0))
	column.add_child(_ink(UiStyle.text("For a moment there is no weight and no sound. Something lets go.", &"UiBody", true), 0.86))
	column.add_child(UiStyle.gap(20))
	for choice: Array in [["Go on from the last safe place", &"again"], ["Let the story end here", &"end"]]:
		var entry := UiEntry.make(choice[0], func() -> void: chosen.emit(choice[1]))
		entry.on_light = true
		entry.framed = true
		entry.quiet = choice[1] == &"end"
		column.add_child(entry)


func _ink(label: Label, alpha: float) -> Label:
	label.add_theme_color_override(&"font_color", UiStyle.color(&"ink", alpha))
	return label

