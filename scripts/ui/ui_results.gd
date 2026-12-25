class_name UiResults
extends UiScreen
## How the day ended, with the figures of the session counting up.

const WORDS: Dictionary[StringName, Array] = {
	&"escaped": ["Out of the valley", "The last bus climbs past the quarry and nobody speaks. Behind you, amber lamps go up and down the river, slowly, as if looking for something they dropped."],
	&"captured": ["Gone into the light", "Someone finds your lamp the next morning, still burning, standing upright in the grass."],
	&"done": ["The valley listens", "Four notes, and then the wind again. On the road out nobody looks back, and somewhere behind them the lamps walk on, slowly, from field to field."],
}
## Rows that fit below each other beside the title; more of them stand in two blocks.
const ROWS := 7

var _veil := ColorRect.new()
var _beam := Control.new()
var _title: Label
var _words: Label
var _table: GridContainer
var _trace := UiTrace.new()
var _figures: Array[Dictionary] = []
var _time := 0.0


func _ready() -> void:
	can_cancel = false
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_build_beam()
	add_child(_beam)
	add_child(UiStyle.shade(0.85, 0.75))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.custom_minimum_size.x = 1180.0
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.add_child(page)
	page.add_child(UiStyle.gap(12))
	_title = UiStyle.text("", &"UiHeading")
	page.add_child(_title)
	_words = UiStyle.text("", &"UiBody", true)
	page.add_child(_words)
	_trace.custom_minimum_size = Vector2(1180, 70)
	_trace.unrest = 0.03
	page.add_child(_trace)
	_table = GridContainer.new()
	_table.add_theme_constant_override(&"h_separation", 40)
	_table.add_theme_constant_override(&"v_separation", 2)
	page.add_child(_table)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	var list := UiStyle.row(&"m")
	for entry: Array in [["Play this chapter again", func() -> void: UiLoading.begin(get_tree(), Game.chapter)], ["Main menu", Game.return_to_menu]]:
		var button := UiEntry.make(entry[0], entry[1])
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		list.add_child(button)
	page.add_child(list)
	page.add_child(UiHints.make([[&"ui_accept", "Choose"]]))


## A shaft of the light at the right, for the ending inside it.
func _build_beam() -> void:
	_beam.anchor_left = 0.56
	_beam.anchor_right = 0.94
	_beam.anchor_bottom = 1.0
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fall := Gradient.new()
	fall.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	fall.offsets = PackedFloat32Array([0.0, 0.32, 0.5, 0.68, 1.0])
	fall.colors = PackedColorArray([Color(0.30, 0.48, 0.80, 0.0), Color(0.42, 0.62, 0.95, 0.30), Color(0.80, 0.90, 1.0, 0.92), Color(0.42, 0.62, 0.95, 0.30), Color(0.30, 0.48, 0.80, 0.0)])
	var light := GradientTexture2D.new()
	light.gradient = fall
	light.width = 1024
	light.height = 4
	var shaft := TextureRect.new()
	shaft.texture = light
	shaft.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shaft.set_anchors_preset(Control.PRESET_FULL_RECT)
	shaft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam.add_child(shaft)
	var motes := UiMotes.new()
	motes.count = 60
	motes.tint = Color(0.86, 0.94, 1.0, 0.75)
	_beam.add_child(motes)


func _opened() -> void:
	var inside := Game.outcome == &"captured"
	_veil.color = UiStyle.color(&"ink", 1.0 if inside else 0.30)
	_beam.visible = inside
	var words: Array = WORDS.get(Game.outcome, ["The day ends", ""])
	_title.text = words[0]
	_words.text = words[1]
	_time = 0.0
	_figures.clear()
	for child in _table.get_children():
		child.queue_free()
	var figures := march_rows(Game.stats) if Game.stats.has("steps") else rows(Game.stats, inside)
	var twice := figures.size() > ROWS
	_table.columns = 4 if twice else 2
	for row in figures:
		var name_ := UiStyle.text(row[0], &"UiBody")
		name_.add_theme_color_override(&"font_color", UiStyle.color(&"dim"))
		name_.custom_minimum_size.x = 380.0 if twice else 560.0
		var value := UiStyle.text("", &"UiSubheading")
		value.custom_minimum_size.x = 150.0
		_table.add_child(name_)
		_table.add_child(value)
		_figures.append({"label": value, "value": float(row[1]), "words": row[2]})
	_show_figures(0.0)


## [name, value, wording] for every figure worth showing. Rows about people are
## left out when the valley had none. The last time counts as an ending, not as
## having been let go.
static func rows(stats: Dictionary, ended_inside: bool) -> Array[Array]:
	var plain := func(v: float) -> String: return UiPeople.grouped(roundi(v))
	var out: Array[Array] = []
	if int(stats.get("people", 0)) > 0:
		out.append(["People who got out", stats.get("evacuated", 0), plain])
		out.append(["People you warned", stats.get("warned", 0), plain])
		out.append(["People taken", stats.get("taken", 0), plain])
	out.append(["Time in the valley", stats.get("time", 0.0), func(v: float) -> String: return UiPause.duration(v)])
	out.append(["Distance on foot", stats.get("distance", 0.0), func(v: float) -> String: return "%.2f km" % (v / 1000.0)])
	if int(stats.get("readings_total", 0)) > 0:
		var total := int(stats.readings_total)
		out.append(["Gauges read", stats.get("readings", 0), func(v: float) -> String: return "%d of %d" % [roundi(v), total]])
	var freed := int(stats.get("times_taken", 0)) - int(ended_inside)
	if freed > 0:
		out.append(["Times the light let you go", freed, plain])
	return out


## The same for a march. Read line by line: the people at the left, the machine at the right.
static func march_rows(stats: Dictionary) -> Array[Array]:
	var plain := func(v: float) -> String: return UiPeople.grouped(roundi(v))
	var length := func(v: float) -> String: return "%.1f km" % (v / 1000.0)
	var out: Array[Array] = []
	var people := int(stats.get("people", 0)) > 0
	var left: Array[Array] = [
		["People who got out", stats.get("evacuated", 0), plain], ["Heard you in time", stats.get("warned", 0), plain],
		["People taken", stats.get("taken", 0), plain], ["Still in the valley", stats.get("left", 0), plain],
	]
	var right: Array[Array] = [
		["Distance walked", stats.get("distance", 0.0), length], ["Steps", stats.get("steps", 0), plain],
		["Houses trodden down", stats.get("houses", 0), plain], ["Fires", stats.get("burnt", 0), plain],
	]
	for i in right.size():
		if people:
			out.append(left[i])
		out.append(right[i])
	out.append(["Time in the valley", stats.get("time", 0.0), func(v: float) -> String: return UiPause.duration(v)])
	out.append(["Others who came", stats.get("others", 0), plain])
	return out


func _process(delta: float) -> void:
	super(delta)
	if is_open and _time < 3.0:
		_time += delta
		_show_figures(_time)


func _show_figures(time: float) -> void:
	for i in _figures.size():
		var share := clampf((time - 0.25 - i * 0.16) / 1.1, 0.0, 1.0)
		share = 1.0 - pow(1.0 - share, 3.0)
		var label: Label = _figures[i].label
		label.text = (_figures[i].words as Callable).call(_figures[i].value * share)
		label.modulate.a = smoothstep(0.0, 0.15, share)
