class_name PlayerHands
extends Node3D
## The tools in the player's grip. They trail behind the view, ride the steps,
## and drop out of sight when not in use.

@export var body: PlayerBody
@export var view: PlayerView
@export var tools: PlayerTools
@export var lamp_grip: Node3D
@export var glasses_grip: Node3D

const REST := Vector3(0.0, -0.42, 0.10)
## Things held this close are lit by the world but not by the lamp in the hand,
## and they throw no shadow on it.
const LAYER := 512
## The layer of the player's figure (CivWardrobe.LAYER_PLAYER).
const FIGURE := 32

var _lamp_up := 0.0
var _swing := Vector2.ZERO
var _throw := 1.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.layers = LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Nor is the player's own body in the way of it.
	var own := LAYER | FIGURE
	tools.lamp.light_cull_mask &= ~own
	tools.lamp.shadow_caster_mask &= ~own


## The free arm flings something: the shoulder turns and the lamp dips with it.
func throw() -> void:
	_throw = 0.0
	view.roll(-0.045)


func _process(delta: float) -> void:
	_lamp_up = move_toward(_lamp_up, 1.0 if tools.light_on and view.zoom < 0.1 else 0.0, delta * 3.6)
	_throw = minf(_throw + delta * 1.8, 1.0)
	_swing = _swing.lerp(Vector2(clampf(view.sway.x, -5, 5), clampf(view.sway.y, -5, 5)) * 0.012, 1.0 - exp(-delta * 8.0))
	global_transform = view.global_transform
	var cycle := body.feet.cycle * PI
	var push := body.feet.effort
	var ride := Vector3(cos(cycle) * 0.010, -absf(sin(cycle)) * 0.014, 0.0) * push
	var up := smoothstep(0.0, 1.0, _lamp_up)
	var fling := sin(_throw * PI) * (1.0 - _throw)
	var behind := view.shows_player()
	lamp_grip.visible = up > 0.01 and (not behind or body.figure.get_figure() != null)
	if behind:
		# Seen from behind, the player's own figure holds the lamp.
		if lamp_grip.visible:
			lamp_grip.global_transform = body.figure.get_lamp()
		glasses_grip.visible = false
		return
	lamp_grip.position = Vector3(0.215, -0.245, -0.36) + REST * (1.0 - up) + ride + Vector3(-_swing.x, _swing.y, 0.0) * 0.8 + Vector3(0.05, -0.08, 0.10) * fling
	lamp_grip.rotation = Vector3(deg_to_rad(5.0) - _swing.y * 1.4 - 0.5 * (1.0 - up), deg_to_rad(5.0) + _swing.x * 1.6, deg_to_rad(-6.0) + ride.x * 2.0 - 0.5 * fling)
	var raise := smoothstep(0.0, 0.55, view.zoom)
	glasses_grip.visible = raise > 0.01 and view.zoom < 0.55
	glasses_grip.position = Vector3(0.0, lerpf(-0.36, -0.02, raise), lerpf(-0.30, -0.13, raise))
