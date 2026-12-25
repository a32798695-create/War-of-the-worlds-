class_name UiSigns
extends RefCounted
## The signs on buttons, from one picture drawn by tools/atmosphere/bake_signs.py.
## All of them share that picture, so a screen full of buttons is drawn in one go.

const PICTURE: Texture2D = preload("res://resources/ui/signs.png")
const CELL := 192.0
const COLUMNS := 8
## The circle of a button reaches this far into its cell.
const RIM := 0.885
## The straight part of the minus, and how wide its line is there. Around it lies the same soft shade as around
## every sign.
const BAR := Rect2(6 * 192 + 70, 2 * 192 + 85, 52, 22)
const BAR_LINE := 7.2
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


## A straight stroke with a soft dark edge, out of the same picture: strokes and signs are drawn in one go.
static func stroke(on: CanvasItem, from: Vector2, to: Vector2, width: float, tint: Color) -> void:
	var along := to - from
	var high := BAR.size.y * width / BAR_LINE
	on.draw_set_transform(from, along.angle())
	on.draw_texture_rect_region(PICTURE, Rect2(0.0, -high * 0.5, along.length(), high), BAR, tint)
	on.draw_set_transform(Vector2.ZERO)
