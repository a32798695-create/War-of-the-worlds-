class_name UiSlider
extends UiRow
## A setting on a scale, with its value written out beside it.

var minimum := 0.0
var maximum := 1.0
var step := 0.05
var value := 0.0
## Turns the value into words, e.g. 0.85 into "85 %".
var wording: Callable = func(v: float) -> String: return "%d %%" % roundi(v * 100.0)

const TRACK := 440.0


static func make(caption_: String, hint_: String, from: float, to: float, by: float, start: float, on_change: Callable, words := Callable()) -> UiSlider:
	var row := UiSlider.new()
	row.caption = caption_
	row.hint = hint_
	row.minimum = from
	row.maximum = to
	row.step = by
	row.value = start
	if words.is_valid():
		row.wording = words
	row.changed.connect(on_change)
	row.accessibility_name = caption_
	return row


func set_value_quietly(new_value: float) -> void:
	value = clampf(new_value, minimum, maximum)
	queue_redraw()


func _step(direction: int) -> bool:
	return _move_to(value + step * direction)


func _accept() -> void:
	pass


func _slides() -> bool:
	return true


func _point(x: float, _pressed: bool) -> void:
	_move_to(lerpf(minimum, maximum, clampf(x / TRACK, 0.0, 1.0)))


func _move_to(wanted: float) -> bool:
	var next := clampf(snappedf(wanted, step), minimum, maximum)
	if is_equal_approx(next, value):
		return false
	value = next
	changed.emit(value)
	return true


func _draw_value(area: Rect2, tint: Color) -> void:
	var middle := area.get_center().y
	var left := area.position.x
	var share := inverse_lerp(minimum, maximum, value)
	draw_line(Vector2(left, middle), Vector2(left + TRACK, middle), UiStyle.color(&"faint"), 3.0)
	# Graduated like a levelling staff.
	for i in 11:
		var x := left + TRACK * i / 10.0
		var tall := 13.0 if i % 5 == 0 else 8.0
		draw_line(Vector2(x, middle - tall), Vector2(x, middle + tall), UiStyle.color(&"faint", 0.5), UiStyle.hair(self) * 1.5)
	var accent := UiStyle.color(&"accent", 0.7 + 0.3 * _lit)
	draw_line(Vector2(left, middle), Vector2(left + TRACK * share, middle), accent, 6.0)
	draw_rect(Rect2(left + TRACK * share - 9.0, middle - 26.0, 18.0, 52.0), UiStyle.color(&"paper") if _lit > 0.5 else accent)
	UiStyle.draw_text(self, &"body", Vector2(left + TRACK, middle), wording.call(value), tint, HORIZONTAL_ALIGNMENT_RIGHT, area.end.x - left - TRACK)
