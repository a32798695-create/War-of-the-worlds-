class_name StoryExit
extends Node3D
## A way out of the valley: the county's barrier with its beacon, and the choice
## to leave once there is a reason to.

signal left(exit: StoryExit)

@export var beacon: OmniLight3D
@export var glass: MeshInstance3D

var site: SiteInfo
## Set by the story when the road is open.
var is_open := false:
	set(value):
		is_open = value
		set_process(value)
		beacon.visible = false

var _clock := 0.0
var _shine: StandardMaterial3D


func _ready() -> void:
	add_to_group(&"interactable")
	_shine = (glass.get_active_material(0) as StandardMaterial3D).duplicate()
	glass.material_override = _shine
	_shine.emission_energy_multiplier = 0.0
	is_open = false


func get_prompt() -> String:
	return "Leave the valley" if is_open else ""


func get_hold_seconds() -> float:
	return 1.4


func get_reach() -> float:
	return 4.5


func interact(_player: PlayerBody) -> void:
	left.emit(self)


## A slow double flash that can be found from far away.
func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, 1.7)
	var on := _clock < 0.12 or (_clock > 0.26 and _clock < 0.38)
	beacon.visible = on
	_shine.emission_energy_multiplier = 9.0 if on else 0.15
