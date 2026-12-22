class_name UiHints
extends HBoxContainer
## A line of button hints, e.g. [Enter] Choose  [Esc] Back.


## entries: pairs of action and text.
static func make(entries: Array) -> UiHints:
	var bar := UiHints.new()
	bar.add_theme_constant_override(&"separation", UiStyle.space(&"l"))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.fill(entries)
	return bar


func fill(entries: Array) -> void:
	for child in get_children():
		child.queue_free()
	for entry: Array in entries:
		var pair := UiStyle.row(&"s")
		pair.add_child(UiKey.make(entry[0]))
		pair.add_child(UiStyle.text(entry[1], &"UiSmall"))
		add_child(pair)
