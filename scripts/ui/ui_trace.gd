class_name UiTrace
extends Control
## The pen line of the surveyor's tremor gauge. It is the mark of this game: it
## runs under the title, draws the loading bar, and shows each reading.

## Restlessness of the pen at rest, 0..1.
@export var unrest := 0.05
@export var line_width := 2.4
@export var ink: StringName = &"paper"
## Seconds of history across the full width.
@export var span := 7.0
## Below 1 only this share of the width has been written yet (loading bar).
@export_range(0.0, 1.0) var written := 1.0

const RATE := 60.0

var _samples := PackedFloat32Array()
var _head := 0
var _owed := 0.0
var _clock := 0.0
## Shocks still ringing: x start time, y strength, z pitch.
var _shocks := PackedVector3Array()
var _noise := FastNoiseLite.new()
var _points := PackedVector2Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_noise.frequency = 0.9
	_noise.fractal_octaves = 3


func _ready() -> void:
	_samples.resize(int(span * RATE))
	_samples.fill(0.0)
	# Start with a line that has been running for a while.
	for i in _samples.size():
		_advance()


## A shock such as a strike or a footfall. power about 1 fills the height.
func jolt(power: float) -> void:
	_shocks.append(Vector3(_clock, clampf(power, 0.0, 1.4), randf_range(4.2, 7.5)))
	if _shocks.size() > 8:
		_shocks.remove_at(0)


## Newest value, -1..1, for a lamp or a number beside the trace.
func now() -> float:
	return _samples[posmod(_head - 1, _samples.size())]


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_owed += delta * RATE
	while _owed >= 1.0:
		_owed -= 1.0
		_advance()
	queue_redraw()


func _advance() -> void:
	_clock += 1.0 / RATE
	var value := _noise.get_noise_1d(_clock * 7.0) * unrest * 1.6 + randf_range(-0.12, 0.12) * unrest
	for i in range(_shocks.size() - 1, -1, -1):
		var age := _clock - _shocks[i].x
		if age > 3.2:
			_shocks.remove_at(i)
			continue
		var ring := sin(age * TAU * _shocks[i].z) * 0.65 + sin(age * TAU * _shocks[i].z * 1.73 + 0.6) * 0.35
		value += ring * _shocks[i].y * exp(-age * 2.3) * smoothstep(0.0, 0.05, age)
	_samples[_head] = clampf(value, -1.0, 1.0)
	_head = (_head + 1) % _samples.size()


func _draw() -> void:
	var middle := size.y * 0.5
	draw_line(Vector2(0, middle), Vector2(size.x, middle), UiStyle.color(&"line"), UiStyle.hair(self))
	var count := _samples.size()
	var shown := maxi(int(count * written), 2)
	var step := size.x / float(count - 1)
	_points.resize(shown)
	for i in shown:
		var value := _samples[(_head + (count - shown if written < 1.0 else 0) + i) % count]
		_points[i] = Vector2(i * step, middle - value * middle * 0.94)
	draw_polyline(_points, UiStyle.color(ink), line_width, true)
	var pen := _points[shown - 1]
	draw_circle(pen, line_width * 1.7, UiStyle.color(&"accent"), true, -1.0, true)
