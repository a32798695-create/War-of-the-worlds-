class_name UiKey
extends Control
## The key or gamepad button for an action, drawn as a small cap. It follows the
## device in use and any rebinding.

@export var action: StringName:
	set(value):
		action = value
		_revision = -1
## 0..1 around the edge, for actions that are held.
var progress := 0.0:
	set(value):
		if not is_equal_approx(progress, value):
			progress = value
			queue_redraw()

const HEIGHT := 50.0

var _label := ""
var _revision := -1


static func make(for_action: StringName) -> UiKey:
	var key := UiKey.new()
	key.action = for_action
	return key


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _process(_delta: float) -> void:
	if _revision == UiDevice.revision:
		return
	_revision = UiDevice.revision
	_label = UiDevice.name_of(action)
	custom_minimum_size = Vector2(maxf(UiStyle.text_width(&"label", _label) + 28.0, HEIGHT), HEIGHT)
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, Vector2(size.x, HEIGHT)).grow(-1.0)
	var round_ := UiDevice.is_pad() and _label.length() <= 2
	draw_style_box(_cap(round_), box)
	UiStyle.draw_text(self, &"label", Vector2(0, HEIGHT * 0.5), _label, UiStyle.color(&"paper"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if progress > 0.0:
		draw_rect(Rect2(4, HEIGHT - 7, (size.x - 8.0) * progress, 4), UiStyle.color(&"accent"))


static func _cap(round_: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = UiStyle.color(&"ink", 0.72)
	box.border_color = UiStyle.color(&"faint")
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(HEIGHT * 0.5) if round_ else 7)
	box.anti_aliasing_size = 0.8
	return box
