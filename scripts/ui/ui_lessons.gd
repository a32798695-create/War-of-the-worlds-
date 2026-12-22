class_name UiLessons
extends Control
## First steps for fingers: a few words beside the place where the thumb goes,
## until each thing has been done once. They never come back after that.

enum Lesson { WALK, LOOK, RUN, CLOSER }

const WORDS: Array[Array] = [
	[&"", "Push to walk"],
	[&"drag", "Drag to look around"],
	[&"", "Push past the ring to run.\nThen you can let go."],
	[&"pinch", "Pull two fingers apart\nto look closer"],
]
## Seconds, metres and degrees after which a lesson counts as understood.
const ENOUGH := [1.6, 70.0, 0.7, 0.4]
const KEY := &"lessons"
const LINE := 50.0

var _player: PlayerBody
var _touch: UiTouch
var _current := -1
var _alpha := 0.0
var _did := 0.0
var _wait := 1.5
var _walked := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func watch(player: PlayerBody, touch: UiTouch) -> void:
	_player = player
	_touch = touch
	touch.looked.connect(func(by: Vector2) -> void: _practise(Lesson.LOOK, by.length()))
	touch.pinched.connect(func(by: float) -> void: _practise(Lesson.CLOSER, absf(by)))


static func is_learned(lesson: Lesson) -> bool:
	return int(Settings.get_value(&"controls", KEY)) & (1 << lesson) != 0


func _practise(lesson: Lesson, amount: float) -> void:
	if is_learned(lesson):
		return
	if lesson == _current:
		_did += amount
		if _did >= ENOUGH[lesson]:
			_learn(lesson)
	elif lesson == Lesson.RUN and amount > 0.0:
		_learn(lesson)


func _learn(lesson: Lesson) -> void:
	Settings.set_value(&"controls", KEY, int(Settings.get_value(&"controls", KEY)) | (1 << lesson))
	_wait = 1.2


func _process(delta: float) -> void:
	if _player == null or not _touch.is_active():
		return
	_wait -= delta
	if _touch.stick.held:
		_practise(Lesson.WALK, delta if _touch.stick.value() != Vector2.ZERO else 0.0)
		_walked += delta
	if _touch.stick.running:
		_practise(Lesson.RUN, delta)
	var next := _next()
	if next != _current:
		# Let the old words go before new ones come.
		_alpha = move_toward(_alpha, 0.0, delta / UiStyle.seconds(&"slow"))
		if _alpha <= 0.0:
			_current = next
			_did = 0.0
	elif _current >= 0:
		_alpha = move_toward(_alpha, 1.0, delta / UiStyle.seconds(&"slow"))
	if modulate.a != _alpha or _current >= 0:
		modulate.a = _alpha
		queue_redraw()


## What to show now, or -1.
func _next() -> int:
	if _touch.can_pinch:
		return Lesson.CLOSER if not is_learned(Lesson.CLOSER) else -1
	if _wait > 0.0:
		return -1
	if not is_learned(Lesson.WALK):
		return Lesson.WALK
	if not is_learned(Lesson.LOOK):
		return Lesson.LOOK
	# Running can wait until the first steps are done.
	if not is_learned(Lesson.RUN) and _walked > 6.0:
		return Lesson.RUN
	return -1


func _draw() -> void:
	if _current < 0 or _alpha <= 0.0:
		return
	var words: PackedStringArray = str(WORDS[_current][1]).split("\n")
	var left := _touch.left_handed
	var at := _touch.stick.home + Vector2(0, -UiTouchStick.RING * _touch.stick.grown - 70.0)
	if _current == Lesson.RUN:
		at.y -= 130.0
	if not WORDS[_current][0].is_empty():
		at = Vector2(size.x * (0.34 if left else 0.66), size.y * 0.50)
		UiSigns.draw(self, WORDS[_current][0], at - Vector2(0, 96), 74.0, UiStyle.color(&"paper"))
	var first := at.y - (words.size() - 1) * LINE if WORDS[_current][0].is_empty() else at.y
	var wide := 0.0
	for line in words:
		wide = maxf(wide, UiStyle.text_width(&"touch", line))
	# The same dark ground as under the captions, or a bright wall swallows them.
	draw_style_box(get_theme_stylebox(&"panel", &"UiPlate"),
			Rect2(at.x - wide * 0.5 - 26.0, first - LINE * 0.5 - 8.0, wide + 52.0, words.size() * LINE + 16.0))
	for i in words.size():
		UiStyle.draw_text(self, &"touch", Vector2(at.x - 400.0, first + i * LINE), words[i], UiStyle.color(&"paper"), HORIZONTAL_ALIGNMENT_CENTER, 800.0)
