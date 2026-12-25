class_name UiLessons
extends Control
## First steps for fingers: a few words beside the place where the thumb goes, until each thing has
## been done once. Somebody on foot, a driver and a machine each have their own. They never come
## back after that.

enum Lesson { WALK, LOOK, RUN, CLOSER, GO, STEER, MARCH, GAZE, RAY, HORN }

## A sign with words under it, or none: then the words stand above the walking hand.
const WORDS: Array[Array] = [
	[&"", "Push to walk"],
	[&"drag", "Drag to look around"],
	[&"", "Push past the ring to run.\nThen you can let go."],
	[&"pinch", "Pull two fingers apart\nto look closer"],
	[&"go", "Hold to drive"],
	[&"", "Hold an arrow to steer"],
	[&"", "Push up to walk,\nsideways to turn"],
	[&"drag", "Drag to look.\nThe weapon goes where you look."],
	[&"ray", "Hold to fire,\nlet go to end it"],
	[&"crown", "Sound the horn"],
]
## Steering in the other two ways.
const STEERING: Dictionary[int, String] = {UiTouchWheel.Way.WHEEL: "Turn the wheel to steer", UiTouchWheel.Way.TILT: "Tilt the phone to steer"}
## In this order, for each UiTouchLayouts.Kind.
const COURSES: Array[Array] = [[Lesson.WALK, Lesson.LOOK, Lesson.RUN], [Lesson.GO, Lesson.STEER], [Lesson.MARCH, Lesson.GAZE, Lesson.RAY, Lesson.HORN]]
## What can wait until the first steps are done, and for how many seconds of them.
const LATER: Dictionary[int, float] = {Lesson.RUN: 6.0, Lesson.RAY: 7.0, Lesson.HORN: 12.0}
## Seconds or degrees after which a lesson counts as understood.
const ENOUGH := [1.6, 70.0, 0.7, 0.4, 1.0, 0.5, 2.0, 70.0, 0.4, 0.05]
const KEY := &"lessons"
const LINE := 50.0

var _player: Node3D
var _touch: UiTouch
var _current := -1
var _alpha := 0.0
var _did := 0.0
var _wait := 1.5
## Seconds this kind of player has been on the way.
var _walked := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func watch(player: Node3D, touch: UiTouch) -> void:
	_player = player
	_touch = touch
	touch.looked.connect(func(by: Vector2) -> void: _practise(Lesson.GAZE if _kind() == UiTouchLayouts.Kind.MACHINE else Lesson.LOOK, by.length()))
	touch.pinched.connect(func(by: float) -> void: _practise(Lesson.CLOSER, absf(by)))
	touch.changed_kind.connect(func(_now: UiTouchLayouts.Kind) -> void:
		_walked = 0.0
		_wait = 1.5)


static func is_learned(lesson: Lesson) -> bool:
	return int(Settings.get_value(&"controls", KEY)) & (1 << lesson) != 0


func _kind() -> UiTouchLayouts.Kind:
	return _touch.kind


func _practise(lesson: Lesson, amount: float) -> void:
	if is_learned(lesson):
		return
	if lesson == _current:
		_did += amount
		if _did >= ENOUGH[lesson]:
			_learn(lesson)
	elif lesson != Lesson.WALK and lesson != Lesson.LOOK and lesson != Lesson.CLOSER and amount > 0.0:
		# Who finds it alone needs no lesson.
		_learn(lesson)


func _learn(lesson: Lesson) -> void:
	Settings.set_value(&"controls", KEY, int(Settings.get_value(&"controls", KEY)) | (1 << lesson))
	_wait = 1.2


func _process(delta: float) -> void:
	if _player == null or not _touch.is_active():
		return
	_wait -= delta
	_watch_thumbs(delta)
	var next := _next()
	if next != _current:
		# Let the old words go before new ones come.
		_alpha = move_toward(_alpha, 0.0, delta / UiStyle.seconds(&"slow"))
		if _alpha <= 0.0:
			_current = next
			_did = 0.0
	elif _current >= 0:
		_alpha = move_toward(_alpha, 1.0, delta / UiStyle.seconds(&"slow"))
	_touch.teaches = _current >= 0
	if modulate.a != _alpha or _current >= 0:
		modulate.a = _alpha
		queue_redraw()


func _watch_thumbs(delta: float) -> void:
	var push := _touch.stick.value()
	match _kind():
		UiTouchLayouts.Kind.FOOT:
			if _touch.stick.held:
				_practise(Lesson.WALK, delta if push != Vector2.ZERO else 0.0)
				_walked += delta
			if _touch.stick.running:
				_practise(Lesson.RUN, delta)
		UiTouchLayouts.Kind.DRIVE:
			if _touch.get_button(&"go").held:
				_practise(Lesson.GO, delta)
				_walked += delta
			if absf(push.x) > 0.1:
				_practise(Lesson.STEER, delta)
		UiTouchLayouts.Kind.MACHINE:
			if _touch.stick.held or _touch.stick.running:
				# A single push shows nothing yet: it takes a while until so much iron moves.
				if _current == Lesson.MARCH and push != Vector2.ZERO:
					_practise(Lesson.MARCH, delta)
				_walked += delta
			if _touch.get_button(&"fire").held:
				_practise(Lesson.RAY, delta)
			if _touch.get_button(&"horn").held:
				_practise(Lesson.HORN, delta)


## What to show now, or -1.
func _next() -> int:
	if _touch.is_raised():
		return Lesson.CLOSER if not is_learned(Lesson.CLOSER) else -1
	var machine := _player as MachinePlayer
	if _wait > 0.0 or (machine and not machine.is_in_control()):
		return -1
	for lesson: Lesson in COURSES[_kind()]:
		if not is_learned(lesson):
			return lesson if _walked >= LATER.get(lesson, 0.0) else -1
	return -1


func _words() -> PackedStringArray:
	var words: String = WORDS[_current][1]
	if _current == Lesson.STEER:
		words = STEERING.get(int(Settings.get_value(&"controls", &"drive_controls")), words)
	return words.split("\n")


func _draw() -> void:
	if _current < 0 or _alpha <= 0.0:
		return
	var words := _words()
	var left := _touch.left_handed
	var shown: StringName = WORDS[_current][0]
	var first := 0.0
	var at := _touch.stick.home + Vector2(0, -UiTouchStick.RING * _touch.stick.grown - 70.0)
	if shown.is_empty():
		if _current == Lesson.RUN:
			at.y -= 130.0
		first = at.y - (words.size() - 1) * LINE
	else:
		# Buttons have the lower corner; the words stand between the hands.
		var beside := shown != &"drag" and shown != &"pinch"
		at = Vector2(size.x * (0.5 if beside else (0.34 if left else 0.66)), size.y * 0.50)
		first = at.y
		if beside:
			UiSigns.draw(self, &"ring", at - Vector2(0, 96), 74.0, UiStyle.color(&"paper"))
		UiSigns.draw(self, shown, at - Vector2(0, 96), 74.0, UiStyle.color(&"paper"))
	var wide := 0.0
	for line in words:
		wide = maxf(wide, UiStyle.text_width(&"touch", line))
	at.x = clampf(at.x, wide * 0.5 + 40.0, size.x - wide * 0.5 - 40.0)
	# The same dark ground as under the captions, or a bright wall swallows them.
	draw_style_box(get_theme_stylebox(&"panel", &"UiPlate"),
			Rect2(at.x - wide * 0.5 - 26.0, first - LINE * 0.5 - 8.0, wide + 52.0, words.size() * LINE + 16.0))
	for i in words.size():
		UiStyle.draw_text(self, &"touch", Vector2(at.x - 400.0, first + i * LINE), words[i], UiStyle.color(&"paper"), HORIZONTAL_ALIGNMENT_CENTER, 800.0)
