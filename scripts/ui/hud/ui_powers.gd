class_name UiPowers
extends Control
## What the machine can do, as a row of signs at the lower edge, for keys and gamepad. Each has its
## key below it and a rim that fills while it rests. Under fingers the buttons say the same.

const STEP := 118.0
const HALF := 46.0
const HIGH := 168.0
## Sign of each ability, in the order of the row.
const SIGNS: Dictionary[StringName, StringName] = {
	&"horn": &"crown", &"signal": &"signal", &"lamps": &"searchlight", &"scan": &"scan", &"stomp": &"stomp", &"stride": &"stride",
}

var player: MachinePlayer

var _keys: Array[UiKey] = []
var _shown: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(STEP * SIGNS.size(), HIGH)
	custom_minimum_size = size


func fit(area: Rect2) -> void:
	position = area.end - size - Vector2(0.0, 16.0)


func update(_delta: float) -> void:
	visible = not UiDevice.is_touch() and player != null and player.is_in_control()
	if not visible:
		return
	_shown = player.get_abilities()
	if _keys.is_empty() and not _shown.is_empty():
		for one in _shown:
			var key := UiKey.make(one.action as StringName)
			_keys.append(key)
			add_child(key)
	for i in _keys.size():
		_keys[i].position = Vector2(STEP * (i + 0.5) - _keys[i].size.x * 0.5, HALF * 2.0 + 14.0)
	queue_redraw()


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	var accent := UiStyle.color(&"accent")
	for i in _shown.size():
		var one := _shown[i]
		var id: StringName = one.id
		if not SIGNS.has(id):
			continue
		var ready: bool = one.ready
		var active: bool = one.active
		var share: float = one.share
		var at := Vector2(STEP * (i + 0.5), HALF)
		UiSigns.draw(self, &"ring_lit" if active else &"ring", at, HALF, accent if active else Color(paper, 0.9 if ready else 0.5))
		UiSigns.draw(self, SIGNS[id], at, HALF, Color(accent if active else paper, 1.0 if ready else 0.42))
		if share < 0.995:
			draw_arc(at, HALF + 5.0, -PI * 0.5, -PI * 0.5 + TAU * share, 40, accent, 4.0, true)
