class_name UiSupplies
extends Control
## Lamp charge, spare cells, flares and water at the lower right. Shown while the
## lamp burns and for a few seconds after anything changes.

const HOLD := 6.0

var _shown := 0.0
var _alpha := 0.0
var _tools: PlayerTools
var _drawn := Vector4(-1, -1, -1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(330, 48)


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
	var x := size.x
	x = _count(x, _tools.water, _draw_bottle)
	x = _count(x, _tools.flares, _draw_flare)
	_draw_cell(Vector2(x - 104.0, 24.0), _tools.charge, _tools.cells)


func _count(right: float, amount: int, icon: Callable) -> float:
	var tint := UiStyle.color(&"paper", 0.95 if amount > 0 else 0.35)
	UiStyle.draw_text(self, &"reading", Vector2(right - 30.0, 24.0), str(amount), tint, HORIZONTAL_ALIGNMENT_RIGHT, 30.0)
	icon.call(Vector2(right - 46.0, 24.0), tint)
	return right - 82.0


func _draw_bottle(at: Vector2, tint: Color) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-3, -15), at + Vector2(-3, -9), at + Vector2(-7, -4), at + Vector2(-7, 14), at + Vector2(7, 14), at + Vector2(7, -4), at + Vector2(3, -9), at + Vector2(3, -15), at + Vector2(-3, -15)]), tint, 2.0, true)
	draw_line(at + Vector2(-7, 4), at + Vector2(7, 4), Color(tint, tint.a * 0.7), 2.0)


func _draw_flare(at: Vector2, tint: Color) -> void:
	draw_line(at + Vector2(-6, 14), at + Vector2(3, -5), tint, 5.0, true)
	for ray: Vector2 in [Vector2(0, -9), Vector2(8, -5), Vector2(9, 3), Vector2(-7, -5)]:
		var from := at + Vector2(5, -9)
		draw_line(from + ray * 0.45, from + ray, tint, 2.0, true)


func _draw_cell(at: Vector2, charge: float, spare: int) -> void:
	var low := charge < 0.18
	var tint := UiStyle.color(&"alert") if low else UiStyle.color(&"paper")
	draw_rect(Rect2(at - Vector2(26, 10), Vector2(52, 20)), tint, false, 2.0)
	draw_rect(Rect2(at + Vector2(27, -5), Vector2(4, 10)), tint)
	draw_rect(Rect2(at - Vector2(22, 6), Vector2(44.0 * charge, 12)), tint)
	for i in spare:
		draw_rect(Rect2(at + Vector2(-26 + i * 12, 15), Vector2(8, 3)), UiStyle.color(&"paper", 0.8))
