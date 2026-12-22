class_name UiSupplies
extends Control
## Lamp charge and spare cells, flares and water at the lower right, for keys and
## gamepad. Under fingers the buttons say the same. Shown while the lamp burns and
## for a few seconds after anything changes.

const HOLD := 6.0
const STEP := 150.0

var _shown := 0.0
var _alpha := 0.0
var _tools: PlayerTools
var _drawn := Vector4(-1, -1, -1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(STEP * 3.0, 90)


func watch(tools: PlayerTools) -> void:
	_tools = tools
	tools.supplies_changed.connect(recall)
	tools.lamp_switched.connect(func(_on: bool) -> void: recall())


func recall() -> void:
	_shown = HOLD


func _process(delta: float) -> void:
	if not is_instance_valid(_tools):
		return
	_shown -= delta
	var before := _alpha
	_alpha = move_toward(_alpha, 1.0 if _shown > 0.0 else (0.75 if _tools.light_on else 0.0), delta * 3.0)
	var now := Vector4(snappedf(_tools.charge, 0.01), _tools.cells, _tools.flares, _tools.water)
	if now != _drawn or before != _alpha:
		_drawn = now
		modulate.a = _alpha
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_tools):
		return
	var middle := size.y * 0.5
	var from := size.x - STEP * 3.0
	var pairs: Array[Array] = [[&"lamp", _tools.cells], [&"flare", _tools.flares], [&"drink", _tools.water]]
	for i in pairs.size():
		var there := int(pairs[i][1]) > 0 or (i == 0 and _tools.charge > 0.0)
		var tint := UiStyle.color(&"paper", 0.95 if there else 0.35)
		if i == 0 and _tools.charge < 0.18:
			tint = UiStyle.color(&"alert")
		var at := Vector2(from + i * STEP + 46.0, middle)
		UiSigns.draw(self, pairs[i][0], at, 52.0, tint)
		UiStyle.draw_text(self, &"reading", at + Vector2(48, 0), str(pairs[i][1]), tint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.6)
		if i == 0 and _tools.charge > 0.0:
			draw_arc(at, 42.0, -PI * 0.5, -PI * 0.5 + TAU * _tools.charge, 40, tint, 4.0, true)
