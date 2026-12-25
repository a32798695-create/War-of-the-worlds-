class_name UiSigns
extends RefCounted
## The signs on buttons, from one picture drawn by tools/atmosphere/bake_signs.py.
## All of them share that picture, so a screen full of buttons is drawn in one go.

const PICTURE: Texture2D = preload("res://resources/ui/signs.png")
const CELL := 192.0
const COLUMNS := 8
## The circle of a button reaches this far into its cell.
const RIM := 0.885
const ORDER: Array[StringName] = [
	&"ring", &"ring_lit", &"knob", &"jump", &"crouch", &"stand", &"run", &"use",
	&"glasses", &"lamp", &"flare", &"shout", &"drink", &"map", &"pause", &"back",
	&"close", &"shutter", &"tilt", &"up", &"down", &"plus", &"minus", &"here",
	&"lock", &"pinch", &"drag", &"quicker",
	# At the wheel.
	&"view", &"car", &"leave", &"steer_left", &"steer_right", &"go", &"brake", &"reverse",
	&"handbrake", &"headlights", &"klaxon", &"wheel",
	# As a machine.
	&"ray", &"crown", &"signal", &"searchlight", &"scan", &"stomp", &"stride", &"halt",
]


## A sign as large as a button of this radius.
static func draw(on: CanvasItem, sign_: StringName, at: Vector2, radius: float, tint: Color) -> void:
	var index := ORDER.find(sign_)
	if index < 0:
		return
	var half := radius / RIM
	on.draw_texture_rect_region(PICTURE, Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0),
			Rect2(Vector2(index % COLUMNS, index / COLUMNS) * CELL, Vector2(CELL, CELL)), tint)
