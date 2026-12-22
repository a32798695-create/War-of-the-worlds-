class_name UiScroll
extends ScrollContainer
## A list that follows the finger, glides on after a flick and eases to a stop.
## What the finger came down on counts as pressed only if the list did not move.

## Distance in pixels before a touch becomes a pull.
const SLOP := 22.0
## How quickly a flick runs out, per second.
const FADE := 3.4
const FASTEST := 5200.0

var _finger := -1
var _from := Vector2.ZERO
var _pulling := false
var _at := 0.0
var _speed := 0.0
## Pulled since the last picture.
var _pulled := 0.0


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Only this script moves the list under a finger, on every system alike.
	scroll_deadzone = 1000000


func _process(delta: float) -> void:
	# Keys walk through the list and take the view along; fingers must not.
	follow_focus = not UiDevice.is_touch()
	if _pulling:
		_speed = clampf(lerpf(_speed, _pulled / maxf(delta, 0.001), 0.35), -FASTEST, FASTEST)
		_pulled = 0.0
	elif absf(_speed) > 8.0:
		_glide_to(_at + _speed * delta)
		_speed *= exp(-delta * FADE)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		_finger = -1
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger < 0 and get_global_rect().has_point(touch.position):
			_finger = touch.index
			_from = touch.position
			_pulling = false
			_pulled = 0.0
			_speed = 0.0
			_at = scroll_vertical
		elif not touch.pressed and touch.index == _finger:
			_finger = -1
			if _pulling:
				_pulling = false
				propagate_notification(NOTIFICATION_SCROLL_END)
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _finger:
		var drag := event as InputEventScreenDrag
		var way := drag.position - _from
		if not _pulling:
			if absf(way.x) > SLOP and absf(way.x) > absf(way.y):
				# A pull to the side belongs to the row below the finger.
				_finger = -1
			elif absf(way.y) > SLOP:
				_pulling = true
				propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		if _pulling:
			_pulled -= drag.relative.y
			_glide_to(_at - drag.relative.y)


func _glide_to(place: float) -> void:
	var most := maxf(get_v_scroll_bar().max_value - get_v_scroll_bar().page, 0.0)
	_at = clampf(place, 0.0, most)
	if _at != place and not _pulling:
		_speed = 0.0
	scroll_vertical = roundi(_at)
