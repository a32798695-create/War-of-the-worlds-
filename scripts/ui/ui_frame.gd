class_name UiFrame
extends MarginContainer
## Page margins. On very wide screens the content stays in a comfortable middle
## band instead of spreading to the far corners.

@export var max_width := 1760.0
@export var top_margin := 72.0
@export var bottom_margin := 54.0


static func make(width := 1760.0) -> UiFrame:
	var frame := UiFrame.new()
	frame.max_width = width
	return frame


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)


func _ready() -> void:
	_fit()


func _fit() -> void:
	var side := int(maxf(UiStyle.space(&"edge"), (size.x - max_width) * 0.5))
	add_theme_constant_override(&"margin_left", side)
	add_theme_constant_override(&"margin_right", side)
	add_theme_constant_override(&"margin_top", int(top_margin))
	add_theme_constant_override(&"margin_bottom", int(bottom_margin))
