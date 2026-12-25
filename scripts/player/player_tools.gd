class_name PlayerTools
extends Node3D
## What the surveyor carries: lamp, field glasses, flares, spare cells, water,
## and a voice. Everything here is limited, and most of it can give you away.

signal supplies_changed
signal lamp_switched(on: bool)
signal shouted(heard: int)
## Something done with the arms: the name of a movement (PersonFigure.gesture).
signal acted(gesture: StringName)

const FLARE: PackedScene = preload("res://scenes/player/flare.tscn")
const MAX_FLARES := 6
const MAX_CELLS := 4
const MAX_WATER := 3

@export var body: PlayerBody
@export var view: PlayerView
@export var lamp: SpotLight3D
@export_group("Lamp")
@export var lamp_energy := 17.0
@export var cell_seconds := 420.0
@export_group("Voice")
@export var shout_radius := 48.0
@export var shout_cooldown := 3.5
@export_group("Flares")
@export var throw_speed := 13.5
@export var throw_lift := 4.2

var light_on := false
## Charge of the cell in the lamp, 0..1.
var charge := 1.0
var flares := 3
var cells := 1
var water := 1

var _swing := Vector2.ZERO
var _refreshed_for := 0.0
var _voice_ready_at := 0.0
var _clock := 0.0
var _flicker := 1.0
var _interference := 0.0
## The lamp before the eyes.
@onready var _lamp_at := lamp.transform


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lamp.visible = false
	Events.lightning_struck.connect(func(at: Vector3, _power: float) -> void:
		if at.distance_to(body.global_position) < 700.0:
			_interference = 0.5)


func _unhandled_input(event: InputEvent) -> void:
	if not body.can_move or not Game.is_in_session() or body.seat:
		return
	if event.is_action_pressed(&"flashlight"):
		set_lamp(not light_on)
	elif event.is_action_pressed(&"flare"):
		throw_flare()
	elif event.is_action_pressed(&"shout"):
		shout()
	elif event.is_action_pressed(&"drink"):
		drink()


func _process(delta: float) -> void:
	_clock += delta
	_refreshed_for = maxf(_refreshed_for - delta, 0.0)
	var glasses := Input.is_action_pressed(&"binoculars") and body.can_move and not body.swimming and body.seat == null
	if glasses != view.raising_glasses:
		view.raising_glasses = glasses
		Sfx.play_ui(&"binoculars")
	_shine(delta)


func set_lamp(on: bool) -> void:
	if on and charge <= 0.0:
		if cells <= 0:
			Events.notice.emit("The lamp is dead. Look for cells in a supply box.", 1)
			Sfx.play_ui(&"flashlight_off")
			return
		cells -= 1
		charge = 1.0
		supplies_changed.emit()
	light_on = on
	Sfx.play_ui(&"flashlight_on" if on else &"flashlight_off")
	lamp_switched.emit(on)


func save_state() -> Dictionary:
	return {"flares": flares, "cells": cells, "water": water, "charge": charge, "lamp": light_on, "refreshed": _refreshed_for}


func load_state(state: Dictionary) -> void:
	flares = state.get("flares", flares)
	cells = state.get("cells", cells)
	water = state.get("water", water)
	charge = state.get("charge", charge)
	_refreshed_for = state.get("refreshed", 0.0)
	light_on = state.get("lamp", false)
	supplies_changed.emit()
	lamp_switched.emit(light_on)


## The hand follows the eyes a little late, so the beam swings like a real one. Seen from behind, it comes out
## of the lamp in the figure's hand.
func _shine(delta: float) -> void:
	global_position = view.global_position
	_swing = _swing.lerp(-view.sway * 0.045, 1.0 - exp(-delta * 9.0)).limit_length(0.22)
	global_basis = view.global_basis * Basis(Vector3.UP, _swing.x) * Basis(Vector3.RIGHT, _swing.y)
	lamp.visible = light_on
	if not light_on:
		return
	if view.shows_player() and body.figure.get_figure():
		var held := body.figure.get_lamp()
		lamp.global_transform = held.translated_local(Vector3(0.0, 0.0, -0.13))
	else:
		lamp.transform = _lamp_at
	charge = maxf(charge - delta / cell_seconds, 0.0)
	if charge <= 0.0:
		set_lamp(false)
		Events.notice.emit("The lamp fades out." if cells <= 0 else "The cell is spent. Switch the lamp on again to change it.", 1)
		return
	_interference = maxf(_interference - delta, 0.0)
	var near := smoothstep(0.35, 0.9, Sfx.director.scene.threat)
	var trouble := maxf(near * 0.6, _interference)
	var goal := 1.0
	if randf() < trouble * 0.35:
		goal = randf_range(0.1, 0.8)
	_flicker = lerpf(_flicker, goal, 1.0 - exp(-delta * 38.0))
	lamp.light_energy = lamp_energy * _flicker * smoothstep(0.0, 0.10, charge + 0.02)


func throw_flare() -> void:
	if flares <= 0:
		Events.notice.emit("No flares left.", 0)
		Sfx.play_ui(&"ui_reject")
		return
	flares -= 1
	supplies_changed.emit()
	var flare := FLARE.instantiate() as PlayerFlare
	Game.session.add_child(flare)
	var forward := -view.global_basis.z
	flare.global_position = view.global_position + forward * 0.55 + view.global_basis.x * 0.22 - Vector3.UP * 0.12
	flare.launch(forward * throw_speed + Vector3.UP * throw_lift + body.velocity * 0.6)
	Sfx.play_ui(&"flare_throw")
	acted.emit(&"throw")
	if body.hands:
		body.hands.throw()


## Call to everyone in earshot. The more who hear, the more will leave in time.
func shout() -> void:
	if _clock < _voice_ready_at:
		return
	_voice_ready_at = _clock + shout_cooldown
	var at := body.get_eye_position()
	Sfx.play_ui(&"player_shout")
	acted.emit(&"call")
	var heard := Game.population.rally(at, shout_radius)
	Events.player_rallied.emit(at, shout_radius)
	shouted.emit(heard)
	if heard > 0:
		Events.notice.emit("%d %s you and start to move." % [heard, "person hears" if heard == 1 else "people hear"], 0)


func drink() -> void:
	if water <= 0:
		Events.notice.emit("The bottle is empty.", 0)
		return
	water -= 1
	body.stamina = 1.0
	_refreshed_for = 45.0
	supplies_changed.emit()
	acted.emit(&"drink")
	Events.notice.emit("You drink. Breath and nerves settle faster for a while.", 0)


## Faster recovery after a drink.
func refreshment() -> float:
	return 1.7 if _refreshed_for > 0.0 else 1.0


## Take what fits. Returns a sentence for the notice, or "" when nothing fits.
func collect(new_flares: int, new_cells: int, new_water: int) -> String:
	var got := PackedStringArray()
	var add := func(have: int, more: int, most: int, one: String, many: String) -> int:
		var took := clampi(more, 0, most - have)
		if took > 0:
			got.append("%d %s" % [took, one if took == 1 else many])
		return have + took
	flares = add.call(flares, new_flares, MAX_FLARES, "flare", "flares")
	cells = add.call(cells, new_cells, MAX_CELLS, "lamp cell", "lamp cells")
	water = add.call(water, new_water, MAX_WATER, "bottle of water", "bottles of water")
	if got.is_empty():
		return ""
	supplies_changed.emit()
	return "Took %s." % ", ".join(got)
