class_name UiGlasses
extends Control
## The view through the field glasses: the round rim, and a fine scale in
## thousandths of the distance, with which a surveyor judges heights. Something
## 50 m tall that covers 25 marks stands 2 km away.

const RIM: Shader = preload("res://scenes/ui/materials/glasses.gdshader")
const STEPS: Array[int] = [1, 2, 5, 10, 20, 50]
const MARKS := 4
const LEAST_GAP := 56.0
## The hint about zooming comes up the first few times only.
const HINTS := 3
const HINT_SECONDS := 5.0

var _rim := ColorRect.new()
var _scale := Control.new()
var _hint: UiHints
var _material := ShaderMaterial.new()
var _fov := 75.0
var _drawn := 0.0
var _raised := false
var _hints_left := HINTS
var _hint_time := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_material.shader = RIM
	for part: Control in [_rim, _scale]:
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)
	_rim.material = _material
	_scale.draw.connect(_draw_scale)


func _ready() -> void:
	_hint = UiHints.make([[&"zoom_in", "Closer"], [&"zoom_out", "Wider"]])
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 26)
	_hint.modulate.a = 0.0


## zoom is 0 for the naked eye and 1 with the glasses up; fov in degrees.
func update(delta: float, zoom: float, fov: float) -> void:
	visible = zoom > 0.3
	if visible != _raised:
		_raised = visible
		if _raised:
			_hint_time = HINT_SECONDS if _hints_left > 0 else 0.0
			_hints_left -= 1
	if not visible:
		return
	_fov = fov
	_material.set_shader_parameter(&"settled", smoothstep(0.40, 1.0, zoom))
	_material.set_shader_parameter(&"passing", 0.92 * (1.0 - smoothstep(0.0, 0.22, absf(zoom - 0.50))))
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_rim.modulate.a = smoothstep(0.30, 0.44, zoom)
	_scale.modulate.a = smoothstep(0.80, 1.0, zoom)
	_hint_time -= delta
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if _hint_time > 0.0 and zoom > 0.9 else 0.0, delta / UiStyle.seconds(&"normal"))
	if absf(_fov - _drawn) > 0.02:
		_drawn = _fov
		_scale.queue_redraw()


## Etched lines: dark on a bright sky, and lost in the dark like the real thing.
func _draw_scale() -> void:
	var middle := size * 0.5
	var mark := middle.y / tan(deg_to_rad(_fov) * 0.5) * 0.001
	var step := STEPS[-1]
	for one: int in STEPS:
		if one * mark >= LEAST_GAP:
			step = one
			break
	var gap := step * mark
	var ink := Color(0.01, 0.012, 0.015, 0.62)
	var width := UiStyle.hair(self) * 1.5
	var reach := gap * MARKS
	_scale.draw_line(middle - Vector2(reach, 0), middle - Vector2(gap * 0.5, 0), ink, width)
	_scale.draw_line(middle + Vector2(gap * 0.5, 0), middle + Vector2(reach, 0), ink, width)
	_scale.draw_line(middle - Vector2(0, gap * 0.5), middle - Vector2(0, reach), ink, width)
	for i in range(1, MARKS + 1):
		var long := 14.0 if i % 2 == 0 else 8.0
		var out := i * gap
		_scale.draw_line(middle + Vector2(out, -long), middle + Vector2(out, long), ink, width)
		_scale.draw_line(middle + Vector2(-out, -long), middle + Vector2(-out, long), ink, width)
		_scale.draw_line(middle + Vector2(-long, -out), middle + Vector2(long, -out), ink, width)
		if i % 2 == 0:
			UiStyle.draw_text(_scale, &"small", middle + Vector2(long + 8.0, -out), str(i * step), ink)
