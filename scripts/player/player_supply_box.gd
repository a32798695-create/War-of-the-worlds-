class_name PlayerSupplyBox
extends Node3D
## A county emergency box: flares, lamp cells and water, once each.

@export var lid: Node3D
@export var lamp: OmniLight3D
@export var flares := 2
@export var cells := 1
@export var water := 1

const LID_OPEN := deg_to_rad(-104.0)

var _opened := false


func _ready() -> void:
	add_to_group(&"interactable")


func is_open() -> bool:
	return _opened


## Emptied before the day was interrupted.
func stand_open() -> void:
	_opened = true
	lid.rotation.x = LID_OPEN
	lamp.light_energy = 0.0


func get_prompt() -> String:
	return "" if _opened else "Open the supply box"


func get_hold_seconds() -> float:
	return 0.45


func interact(player: PlayerBody) -> void:
	var took := player.tools.collect(flares, cells, water)
	if took.is_empty():
		Events.notice.emit("You are carrying all you can.", 0)
		Sfx.play_ui(&"ui_reject")
		return
	_opened = true
	Sfx.play_ui(&"pick_up")
	Events.notice.emit(took, 1)
	var swing := create_tween()
	swing.tween_property(lid, "rotation:x", LID_OPEN, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	swing.parallel().tween_property(lamp, "light_energy", 0.0, 0.7)
