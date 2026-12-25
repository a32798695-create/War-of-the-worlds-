class_name UiTouchHand
extends RefCounted
## What the thumbs can do in one of the layouts: which buttons have a use right now, what they
## show, and what the stick steers. One of these belongs to every kind in UiTouchLayouts.

## A shorter press on a button of this kind switches; a longer one works while it is held.
const TAP_SECONDS := 0.32

var pad: UiTouch


func _init(of: UiTouch) -> void:
	pad = of


## Every eighth of a second: what is there to do?
func choose() -> void:
	pass


## Every picture: hand on what the stick says.
func steer(_delta: float) -> void:
	pass


## All fingers are off.
func let_go() -> void:
	pass


## Four actions of a stick, without the dead zone that they keep for the gamepad.
func push(way: Vector2, left: StringName, right: StringName, ahead: StringName, back: StringName) -> void:
	if way != Vector2.ZERO:
		way = way.normalized() * lerpf(InputMap.action_get_deadzone(ahead), 1.0, way.length())
	pad.press(left, -way.x)
	pad.press(right, way.x)
	pad.press(ahead, -way.y)
	pad.press(back, way.y)
