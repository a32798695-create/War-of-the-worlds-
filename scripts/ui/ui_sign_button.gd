class_name UiSignButton
extends Button
## A round button with a sign on a page: back, close, closer, wider. The circle is
## smaller than the area that answers to a finger.

const RADIUS := 58.0

var sign_: StringName

var _lit := 0.0


static func make(sign_name: StringName, words: String, on_press: Callable, size_ := Vector2(150, 150)) -> UiSignButton:
	var button := UiSignButton.new()
	button.sign_ = sign_name
	button.accessibility_name = words
	button.custom_minimum_size = size_
	button.pressed.connect(on_press)
	return button


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


## A thumb may miss by a little.
func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(20.0).has_point(point)


func _process(delta: float) -> void:
	var lit := move_toward(_lit, 1.0 if button_pressed or is_pressed() or (is_hovered() and not UiDevice.is_touch()) else 0.0, delta / UiStyle.seconds(&"fast"))
	if lit != _lit:
		_lit = lit
		queue_redraw()


func _draw() -> void:
	var tint := UiStyle.color(&"paper").lerp(UiStyle.color(&"accent"), _lit)
	UiSigns.draw(self, &"ring_lit" if _lit > 0.5 else &"ring", size * 0.5, RADIUS, tint)
	UiSigns.draw(self, sign_, size * 0.5, RADIUS, tint)
