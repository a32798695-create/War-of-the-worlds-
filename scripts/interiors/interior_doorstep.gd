class_name InteriorDoorstep
extends Node3D
## A door that stays shut: a shop after hours, a house whose floor lies in the ground, a frame warped by the heat.
## Whoever tries the handle gets an answer.

const REACH := 1.9

var prompt := ""
var answer := ""

var _width := 1.0
var _height := 2.0


## `into` stands at the foot of the door, its -z looks out into the street.
func show_at(into: Transform3D, size: Vector2, p_prompt: String, p_answer: String) -> void:
	global_transform = into
	_width = size.x
	_height = size.y
	prompt = p_prompt
	answer = p_answer
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")


func put_away() -> void:
	prompt = ""
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")


func get_prompt() -> String:
	return prompt


func get_reach() -> float:
	return REACH


## The point of the leaf somebody looks at.
func get_aim(eye: Vector3, ahead: Vector3) -> Vector3:
	var from := to_local(eye)
	var way := global_basis.inverse() * ahead
	var t := -from.z / way.z if absf(way.z) > 0.01 and from.z * way.z < 0.0 else 0.7
	var at := from + way * minf(t, 2.5)
	return to_global(Vector3(clampf(at.x, -_width * 0.45, _width * 0.45), clampf(at.y, 0.5, _height - 0.2), 0.0))


func interact(_player: PlayerBody) -> void:
	Sfx.play_3d(&"door_locked", to_global(Vector3(_width * 0.4, 1.0, 0.0)), -3.0)
	Events.caption.emit(answer, 2.4)
