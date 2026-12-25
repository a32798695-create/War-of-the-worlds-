class_name UiTouchPad
extends Control
## Fingers on the glass: a stick on one side, looking around on the other, buttons
## on top of both. Every finger is followed by its own number, so all of them work
## at the same time. What the controls do is up to whoever owns the pad.

## The view was dragged this far, in degrees: x to the right, y down.
signal looked(by: Vector2)
## Two fingers moved apart; 1 is twice as far as before, -1 half as far.
signal pinched(by: float)

enum Role { STICK, LOOK, SPARE, BUTTON }

## Share of the width that belongs to the stick.
const STICK_SIDE := 0.40
## A finger that slides this far off a button looks around as well.
const SLIDE := 30.0
## A tap counts as long as the finger stays this close to its button.
const NEAR := 48.0
## Degrees per design pixel for a slow and for a quick finger, and the speeds in
## pixels a second that count as slow and quick. A slow finger moves the picture
## about as far as it goes itself; a quick swipe turns half around.
const TURN := Vector2(0.078, 0.172)
const PACE := Vector2(260.0, 3400.0)


class Finger:
	extends RefCounted
	var role := Role.SPARE
	var at := Vector2.ZERO
	var start := Vector2.ZERO
	var button: UiTouchButton
	var slid := false


## What the walking hand holds. A pad with several exchanges them with `take_stick`.
var stick := UiTouchStick.new()
## Whether the pad may be used now. It also waits until fingers are used at all.
var open := false:
	set(value):
		if open != value:
			open = value
			if not value:
				let_go()
## Two fingers on the looking side pinch instead of looking.
var can_pinch := false
var has_stick := true
var left_handed := false
## Factor from the settings.
var look_speed := 1.0
## Seconds since the last touch.
var idle := 0.0

var _buttons: Array[UiTouchButton] = []
var _fingers: Dictionary[int, Finger] = {}
var _dragged := Vector2.ZERO
var _speed := 0.0
var _left := Vector2.ZERO


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stick)


func add_button(button: UiTouchButton) -> UiTouchButton:
	_buttons.append(button)
	add_child(button)
	return button


## Put another stick under the walking hand. It must be a child of the pad already.
func take_stick(other: UiTouchStick) -> void:
	if other == stick:
		return
	let_go()
	stick.visible = false
	other.visible = true
	stick = other


func is_active() -> bool:
	return open and UiDevice.is_touch()


## Fingers on the glass right now.
func count_fingers() -> int:
	return _fingers.size()


## Take every finger off. Nothing stays pressed, whatever happens to the app.
func let_go() -> void:
	for index: int in _fingers.keys():
		_up(index, false)
	stick.reset()
	_dragged = Vector2.ZERO
	_left = Vector2.ZERO
	_speed = 0.0


func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_down(touch.index, touch.position)
		else:
			_up(touch.index, not touch.canceled)
	elif event is InputEventScreenDrag:
		_move((event as InputEventScreenDrag).index, (event as InputEventScreenDrag).position)
	elif not (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		# The engine makes a mouse out of every finger, and a mouse button fires the ray: it ends here.
		return
	get_viewport().set_input_as_handled()


func _down(index: int, at: Vector2) -> void:
	# A number seen again without having left: its end got lost on the way.
	if _fingers.has(index):
		_up(index, false)
	idle = 0.0
	var finger := Finger.new()
	finger.at = at
	finger.start = at
	var button := _button_at(at)
	if button:
		finger.role = Role.BUTTON
		finger.button = button
	elif has_stick and _on_stick_side(at):
		finger.role = Role.SPARE if _first(Role.STICK) else Role.STICK
	else:
		finger.role = Role.SPARE if _first(Role.LOOK) else Role.LOOK
	_fingers[index] = finger
	match finger.role:
		Role.STICK:
			stick.press(at)
		Role.BUTTON:
			button.held = true
			button.pushed.emit()


func _move(index: int, at: Vector2) -> void:
	var finger: Finger = _fingers.get(index)
	if finger == null:
		return
	idle = 0.0
	var before := finger.at
	finger.at = at
	match finger.role:
		Role.STICK:
			stick.move(at)
		Role.LOOK:
			var partner := _partner(finger) if can_pinch else null
			if partner:
				_pinch(before, at, partner.at)
			else:
				_dragged += at - before
		Role.SPARE:
			var leader := _first(Role.LOOK)
			if can_pinch and leader and not _on_stick_side(finger.start):
				_pinch(before, at, leader.at)
		Role.BUTTON:
			if not finger.button.family.is_empty():
				_change_button(finger)
			elif finger.slid:
				_dragged += at - before
			elif at.distance_to(finger.start) > SLIDE:
				finger.slid = true


## A foot moves from one pedal to the other: so does a thumb. The old one holds until the new one is
## reached.
func _change_button(finger: Finger) -> void:
	if finger.button.distance_to(finger.at) <= 0.0:
		return
	var other := _button_at(finger.at)
	if other == null or other.family != finger.button.family:
		return
	finger.button.held = false
	finger.button.let_go.emit(false)
	finger.button = other
	other.held = true
	other.pushed.emit()


func _up(index: int, meant: bool) -> void:
	var finger: Finger = _fingers.get(index)
	if finger == null:
		return
	_fingers.erase(index)
	match finger.role:
		Role.STICK:
			stick.release()
		Role.LOOK:
			# Another finger that was already there takes over.
			for other: Finger in _fingers.values():
				if other.role == Role.SPARE and not (has_stick and _on_stick_side(other.start)):
					other.role = Role.LOOK
					break
		Role.BUTTON:
			finger.button.held = false
			finger.button.let_go.emit(meant and finger.button.distance_to(finger.at) < NEAR)


func _button_at(at: Vector2) -> UiTouchButton:
	var best: UiTouchButton = null
	var nearest := 14.0
	for button in _buttons:
		if not button.wanted or button.shown < 0.3 or button.held:
			continue
		var away := button.distance_to(at)
		if away < nearest:
			nearest = away
			best = button
	return best


func _on_stick_side(at: Vector2) -> bool:
	return at.x > size.x * (1.0 - STICK_SIDE) if left_handed else at.x < size.x * STICK_SIDE


func _first(role: Role) -> Finger:
	for finger: Finger in _fingers.values():
		if finger.role == role:
			return finger
	return null


## The second finger of a pinch.
func _partner(leader: Finger) -> Finger:
	for finger: Finger in _fingers.values():
		if finger != leader and finger.role == Role.SPARE and not (has_stick and _on_stick_side(finger.start)):
			return finger
	return null


func _pinch(from: Vector2, to: Vector2, other: Vector2) -> void:
	var before := maxf(from.distance_to(other), 40.0)
	var after := maxf(to.distance_to(other), 40.0)
	pinched.emit(log(after / before) / log(2.0))


## Turn what the finger did since the last picture into degrees. Most of it is
## used at once; the small rest smooths the steps between two pictures.
func _process(delta: float) -> void:
	if not _fingers.is_empty() and not is_active():
		let_go()
	idle += delta
	for button in _buttons:
		button.update(delta)
	if _dragged == Vector2.ZERO and _left == Vector2.ZERO:
		_speed = 0.0
		return
	var speed := _dragged.length() / maxf(delta, 0.001)
	_speed = lerpf(_speed, speed, 0.55)
	var turn := lerpf(TURN.x, TURN.y, smoothstep(PACE.x, PACE.y, _speed))
	_left += _dragged * turn * look_speed
	_dragged = Vector2.ZERO
	var now := _left * (1.0 - exp(-delta * 46.0))
	_left -= now
	if _left.length_squared() < 0.0004:
		now += _left
		_left = Vector2.ZERO
	looked.emit(now)
