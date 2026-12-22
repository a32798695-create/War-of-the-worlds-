class_name UiChoice
extends UiRow
## A setting with a few named options, including plain on and off.

var options: Array[Variant] = []
var names := PackedStringArray()
var index := 0
## Going past the last option starts again at the first.
var wraps := true


## pairs: [[value, "Name"], ...]
static func make(caption_: String, hint_: String, pairs: Array, start: Variant, on_change: Callable) -> UiChoice:
	var row := UiChoice.new()
	row.caption = caption_
	row.hint = hint_
	for pair: Array in pairs:
		row.options.append(pair[0])
		row.names.append(pair[1])
	row.index = maxi(row.options.find(start), 0)
	row.changed.connect(on_change)
	row.accessibility_name = caption_
	return row


static func toggle(caption_: String, hint_: String, start: bool, on_change: Callable) -> UiChoice:
	return make(caption_, hint_, [[false, "Off"], [true, "On"]], start, on_change)


func set_value_quietly(value: Variant) -> void:
	var found := options.find(value)
	if found >= 0:
		index = found
		queue_redraw()


func _step(direction: int) -> bool:
	var next := index + direction
	if wraps:
		next = posmod(next, options.size())
	if next < 0 or next >= options.size() or next == index:
		return false
	index = next
	changed.emit(options[index])
	return true


func _accept() -> void:
	if _step(1):
		Sfx.play_ui(&"ui_slide")


func _point(x: float, pressed_now: bool) -> void:
	if pressed_now and _step(-1 if x < VALUE_WIDTH * 0.5 else 1):
		Sfx.play_ui(&"ui_slide")


func _draw_value(area: Rect2, tint: Color) -> void:
	draw_arrows(area, wraps or index > 0, wraps or index < options.size() - 1)
	UiStyle.draw_text(self, &"body", Vector2(area.position.x, area.get_center().y), names[index], tint, HORIZONTAL_ALIGNMENT_CENTER, area.size.x)
	if options.size() < 3:
		return
	# Where in the list this option stands.
	var wide := minf(34.0, (area.size.x - 160.0) / options.size() - 6.0)
	var left := area.get_center().x - (wide + 6.0) * options.size() * 0.5
	for i in options.size():
		draw_rect(Rect2(left + i * (wide + 6.0), area.end.y - 32.0, wide, 4.0), UiStyle.color(&"accent", 0.9) if i == index else UiStyle.color(&"line"))
