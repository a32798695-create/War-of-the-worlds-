class_name UiPeople
extends VBoxContainer
## How many are still in the valley, below the goal. Stays away while there is
## nobody to count, and before anything has happened to them.

var _remaining: Label
var _detail: Label
var _shown := 0.0
var _last := Vector3i(-1, -1, -1)
var _counted := 0.0
var _ground := UiStyle.ground(0.5)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_BEGIN
	add_theme_constant_override(&"separation", 0)
	modulate.a = 0.0
	visible = false


func _ready() -> void:
	_remaining = UiStyle.text("", &"UiSubheading")
	_detail = UiStyle.text("", &"UiSmall")
	for label: Label in [_remaining, _detail]:
		add_child(UiStyle.halo(label, 0.6))
	resized.connect(queue_redraw)


func _draw() -> void:
	draw_style_box(_ground, Rect2(Vector2.ZERO, Vector2(minf(size.x, 420.0), size.y)))


static func grouped(number: int) -> String:
	var digits := str(absi(number))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-" if number < 0 else "") + out


func _process(delta: float) -> void:
	var people := Game.population
	var now := Vector3i(people.get_active_count(), people.get_evacuated_count(), people.get_captured_count())
	var anyone := people.get_initial_count() > 0 and (now.y > 0 or now.z > 0 or Game.phase == Game.Phase.INVASION)
	if now != _last:
		if _last.x < 0:
			_counted = now.x
		_last = now
		_shown = 6.0
		_detail.text = "%s safe   %s taken" % [grouped(now.y), grouped(now.z)]
	_counted = lerpf(_counted, now.x, 1.0 - exp(-delta * 4.0))
	if absf(_counted - now.x) < 0.5:
		_counted = now.x
	if anyone:
		var words := "%s in the valley" % grouped(roundi(_counted))
		if _remaining.text != words:
			_remaining.text = words
	_shown -= delta
	modulate.a = move_toward(modulate.a, 0.0 if not anyone else (1.0 if _shown > 0.0 else 0.55), delta * 1.6)
	visible = modulate.a > 0.0
	_detail.visible = _shown > 0.0
