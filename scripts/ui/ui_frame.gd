class_name UiFrame
extends MarginContainer
## Page margins. They keep everything on the free part of the glass, and on very
## wide screens in a comfortable middle band.

@export var max_width := 2160.0
@export var top_margin := 34.0
@export var bottom_margin := 34.0

var _safe := -1


static func make(width := 2160.0) -> UiFrame:
	var frame := UiFrame.new()
	frame.max_width = width
	return frame


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)


func _ready() -> void:
	_fit()


func _process(_delta: float) -> void:
	if _safe != UiSafe.revision:
		_fit()


func _fit() -> void:
	_safe = UiSafe.revision
	var covered := UiSafe.margins
	var edge := float(UiStyle.space(&"edge"))
	var side := (size.x - max_width) * 0.5
	add_theme_constant_override(&"margin_left", int(maxf(maxf(edge, side), covered.x + edge * 0.5)))
	add_theme_constant_override(&"margin_right", int(maxf(maxf(edge, side), covered.z + edge * 0.5)))
	add_theme_constant_override(&"margin_top", int(maxf(top_margin, covered.y + 12.0)))
	add_theme_constant_override(&"margin_bottom", int(maxf(bottom_margin, covered.w + 8.0)))
