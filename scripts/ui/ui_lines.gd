class_name UiLines
extends VBoxContainer
## A short stack of messages that come and go by themselves. Notices and captions
## both use it.

## Newest lines push the oldest out beyond this number.
@export var most := 4
@export var align := HORIZONTAL_ALIGNMENT_LEFT


class Line:
	extends RefCounted
	var label: Control
	var left := 0.0
	var content := ""


var _lines: Array[Line] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)


func count() -> int:
	return _lines.size()


## Add a finished control as a line. Repeating a line only renews it.
func push(content: String, label: Control, seconds: float) -> void:
	for line in _lines:
		if line.content == content and line.left > 0.0:
			line.left = seconds
			label.queue_free()
			return
	var line := Line.new()
	line.label = label
	line.left = seconds
	line.content = content
	label.modulate.a = 0.0
	add_child(label)
	_lines.append(line)
	if _lines.size() > most:
		_lines[0].left = minf(_lines[0].left, 0.0)


func clear() -> void:
	for line in _lines:
		line.left = 0.0


func _process(delta: float) -> void:
	var fade := delta / UiStyle.seconds(&"normal")
	for i in range(_lines.size() - 1, -1, -1):
		var line := _lines[i]
		line.left -= delta
		line.label.modulate.a = move_toward(line.label.modulate.a, 1.0 if line.left > 0.0 else 0.0, fade)
		if line.left <= 0.0 and line.label.modulate.a <= 0.0:
			line.label.queue_free()
			_lines.remove_at(i)
