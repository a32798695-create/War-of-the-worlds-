class_name UiLines
extends VBoxContainer
## A short stack of messages that come and go by themselves. Notices and captions
## both use it.

## Never more than this many: a new line takes the place of the one that matters least, and of those the oldest.
@export var most := 4
@export var align := HORIZONTAL_ALIGNMENT_LEFT


class Line:
	extends RefCounted
	var label: Control
	var left := 0.0
	var content := ""
	var weight := 1


var _lines: Array[Line] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)


func count() -> int:
	return _lines.size()


## Add a finished control as a line. Repeating a line only renews it. One of less weight than all that
## stand there already is left out.
func push(content: String, label: Control, seconds: float, weight := 1) -> void:
	for line in _lines:
		if line.content == content and line.left > 0.0:
			line.left = seconds
			label.queue_free()
			return
	while _lines.size() >= most:
		var weakest := 0
		for i in _lines.size():
			if _worth(_lines[i]) < _worth(_lines[weakest]):
				weakest = i
		if _worth(_lines[weakest]) > weight:
			label.queue_free()
			return
		_lines[weakest].label.queue_free()
		remove_child(_lines[weakest].label)
		_lines.remove_at(weakest)
	var line := Line.new()
	line.label = label
	line.left = seconds
	line.content = content
	line.weight = weight
	label.modulate.a = 0.0
	add_child(label)
	_lines.append(line)


## A line that is on its way out matters no more.
func _worth(line: Line) -> int:
	return line.weight if line.left > 0.0 else -1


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
