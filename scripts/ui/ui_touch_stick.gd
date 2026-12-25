class_name UiTouchStick
extends Control
## A stick that appears where the thumb lands. The further it is pushed, the
## faster the walk. Pushed forward past its ring it locks into a run, so that the
## thumb can rest; the next tap ends the run.

## The run locked or ended.
signal run_changed(on: bool)

const RING := 132.0
## Share of the ring in which nothing happens yet, so a resting thumb stands still.
const REST := 0.13
## Shares of the ring where the run locks, and where pulling back ends it.
const LOCK := 1.42
const UNLOCK := 0.80
## The run locks only when pushed roughly ahead (cosine of the angle).
const AHEAD := 0.72

## Where the ring waits while nobody touches it.
var home := Vector2(260, 800):
	set(value):
		home = value
		if not held:
			_middle = value
		queue_redraw()
## Size of the whole stick, from the settings.
var grown := 1.0
## Sign above the ring for going on without the thumb.
var lasting := &"run"
var held := false
var running := false:
	set(value):
		if running != value:
			running = value
			run_changed.emit(value)
			queue_redraw()

var _middle := Vector2(260, 800)
var _push := Vector2.ZERO


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Direction and speed of the walk: x to the right, y back, length 0..1.
func value() -> Vector2:
	if running and not held:
		return Vector2.UP
	var far := _push.length()
	if running:
		# Swerve as the thumb swerves, but always onwards.
		var angle := clampf(Vector2.UP.angle_to(_push), -0.9, 0.9)
		return Vector2.UP.rotated(angle)
	if far <= REST:
		return Vector2.ZERO
	return _push / far * clampf(inverse_lerp(REST, 1.0, far), 0.0, 1.0)


func press(at: Vector2) -> void:
	held = true
	running = false
	_middle = at
	_push = Vector2.ZERO
	queue_redraw()


func move(at: Vector2) -> void:
	var size_ := RING * grown
	_push = (at - _middle) / size_
	var far := _push.length()
	var ahead := far > 0.0 and -_push.y / far > AHEAD
	if running:
		if far < UNLOCK or _push.y > 0.0:
			running = false
	elif ahead and far >= LOCK:
		running = true
	# The ring comes along when the thumb wanders off, so turning back is quick.
	var most := LOCK if ahead or running else 1.0
	if far > most:
		_middle += _push / far * (far - most) * size_
		_push = _push / far * most
	queue_redraw()


func release() -> void:
	held = false
	_push = Vector2.ZERO
	if not running:
		_middle = home
	queue_redraw()


## Let go of everything, also of a locked run.
func reset() -> void:
	held = false
	running = false
	_push = Vector2.ZERO
	_middle = home
	queue_redraw()


func _draw() -> void:
	var size_ := RING * grown
	var paper := UiStyle.color(&"paper")
	var accent := UiStyle.color(&"accent")
	if not held and not running:
		UiSigns.draw(self, &"ring", home, size_, Color(paper, 0.62))
		UiSigns.draw(self, &"knob", home, size_ * 0.36, Color(paper, 0.55))
		return
	UiSigns.draw(self, &"ring", _middle, size_, Color(accent if running else paper, 0.95))
	var knob := _middle + _push * size_
	if running and not held:
		knob = _middle + Vector2.UP * size_
	# The run waits above the ring and lights up as the thumb comes near.
	var gate := _middle + Vector2.UP * size_ * (LOCK + 0.50)
	var near := 1.0 if running else smoothstep(0.55, LOCK, _push.length()) * smoothstep(0.3, AHEAD, -_push.normalized().y)
	if near > 0.02:
		UiSigns.draw(self, lasting, gate, size_ * 0.44, Color(accent if running else paper, near))
	UiSigns.draw(self, &"knob", knob, size_ * 0.40, Color(accent if running else paper, 1.0))
