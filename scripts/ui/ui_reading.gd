class_name UiReading
extends PanelContainer
## The gauge's own display while the surveyor takes a reading: the pen line, the
## strength of the tremor, and how much of the reading is done.

var _trace := UiTrace.new()
var _place: Label
var _value: Label
var _source: Object
var _alpha := 0.0


func _init() -> void:
	theme_type_variation = &"UiPlate"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(840, 210)
	modulate.a = 0.0


func _ready() -> void:
	var column := UiStyle.column(&"xs")
	add_child(column)
	var top := UiStyle.row(&"m")
	_place = UiStyle.text("", &"UiLabel")
	_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value = UiStyle.text("", &"UiReading")
	top.add_child(_place)
	top.add_child(_value)
	column.add_child(top)
	_trace.custom_minimum_size = Vector2(790, 120)
	_trace.line_width = 3.6
	_trace.span = 4.0
	column.add_child(_trace)


## source offers get_place() -> String and get_tremor() -> float in 0..1, and is
## null when no reading is being taken.
func update(delta: float, source: Object, progress: float) -> void:
	if source and source.has_method(&"get_tremor") and progress > 0.0:
		_source = source
	elif progress <= 0.0:
		_source = null
	_alpha = move_toward(_alpha, 1.0 if _source else 0.0, delta / UiStyle.seconds(&"normal"))
	modulate.a = _alpha
	visible = _alpha > 0.0
	if _source == null:
		return
	var tremor := float(_source.call(&"get_tremor"))
	_place.text = str(_source.call(&"get_place")).to_upper()
	_trace.unrest = 0.10 + 0.55 * tremor
	if randf() < delta * (0.6 + 3.0 * tremor):
		_trace.jolt(0.25 + 0.6 * tremor)
	# The needle settles as the reading goes on.
	var shiver := (1.0 - progress) * 0.35
	_value.text = "%5.2f mm/s   %.1f Hz" % [tremor * 4.0 * (1.0 + _trace.now() * shiver), 0.8 + 2.4 * tremor]
