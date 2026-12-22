class_name UiMotes
extends Control
## Motes rising slowly through the light, the way everything goes that the beam
## touches.

@export var count := 80
@export var tint := Color(0.36, 0.56, 0.86, 0.36)
## Side to side drift as a share of the width.
@export var drift := 0.012

var _motes := PackedColorArray()
var _clock := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 40
	for i in count:
		# Place across, start, speed, size.
		_motes.append(Color(dice.randf(), dice.randf(), 0.016 + 0.036 * dice.randf(), 1.4 + 4.8 * pow(dice.randf(), 2.0)))


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock += delta
		queue_redraw()


func _draw() -> void:
	for i in _motes.size():
		var mote := _motes[i]
		var rise := fposmod(mote.g + _clock * mote.b, 1.0)
		var at := Vector2((mote.r + sin(_clock * 0.21 + i) * drift) * size.x, (1.05 - rise * 1.1) * size.y)
		draw_circle(at, mote.a, Color(tint, tint.a * sin(rise * PI)), true, -1.0, true)
