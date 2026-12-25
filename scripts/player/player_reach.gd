class_name PlayerReach
extends Node
## Finds the thing in front of the player that can be used.
##
## Anything in the group "interactable" works if it has
##   get_prompt() -> String            text for the HUD, "" when not usable now
##   interact(player: PlayerBody)      called on press, or when a hold completes
## and optionally get_hold_seconds() -> float and get_reach() -> float.

signal used(thing: Node3D)

@export var body: PlayerBody
@export var view: PlayerView
@export var reach := 2.4

## What the HUD shows.
var prompt := ""
var target: Node3D
## 0..1 while a hold is in progress.
var progress := 0.0

var _scan := 0.0
var _used := false


func _physics_process(delta: float) -> void:
	if not body.can_move or body.exposure.is_taken or body.seat:
		_clear()
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.1
		_look()
	if target == null or not is_instance_valid(target):
		_clear()
		return
	if not Input.is_action_pressed(&"interact"):
		_used = false
		progress = 0.0
		return
	if _used:
		return
	var hold := float(target.call(&"get_hold_seconds")) if target.has_method(&"get_hold_seconds") else 0.0
	progress = 1.0 if hold <= 0.0 else minf(progress + delta / hold, 1.0)
	if progress >= 1.0:
		_used = true
		progress = 0.0
		used.emit(target)
		target.call(&"interact", body)
		_scan = 0.0


func _look() -> void:
	var eye := view.global_position
	var ahead := -view.global_basis.z
	var best: Node3D = null
	var best_score := 0.80
	for node: Node in get_tree().get_nodes_in_group(&"interactable"):
		var thing := node as Node3D
		if thing == null or not thing.is_inside_tree():
			continue
		var point := thing.global_position + Vector3.UP * 0.5
		var limit := float(thing.call(&"get_reach")) if thing.has_method(&"get_reach") else reach
		if gap_to(point) > limit:
			continue
		var score := ahead.dot((point - eye).normalized())
		if score > best_score and not str(thing.call(&"get_prompt")).is_empty():
			best_score = score
			best = thing
	if best != target:
		progress = 0.0
	target = best
	prompt = str(best.call(&"get_prompt")) if best else ""


## Distance from the standing body, not from the eye: on a slope, what lies at the feet is at hand.
func gap_to(point: Vector3) -> float:
	var feet := body.global_position
	return point.distance_to(Vector3(feet.x, clampf(point.y, feet.y, maxf(view.global_position.y, feet.y)), feet.z))


func _clear() -> void:
	target = null
	prompt = ""
	progress = 0.0
