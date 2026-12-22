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

var _lamp_up := 0.0
var _swing := Vector2.ZERO
var _throw := 1.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func throw() -> void:
	_throw = 0.0


func _process(delta: float) -> void:
	_lamp_up = move_toward(_lamp_up, 1.0 if tools.light_on and view.zoom < 0.1 else 0.0, delta * 3.6)
	_throw = minf(_throw + delta * 1.8, 1.0)
	_swing = _swing.lerp(Vector2(clampf(view.sway.x, -5, 5), clampf(view.sway.y, -5, 5)) * 0.012, 1.0 - exp(-delta * 8.0))
	global_transform = view.global_transform
	var cycle := body.feet.cycle * PI
	var push := body.feet.effort
	var ride := Vector3(cos(cycle) * 0.010, -absf(sin(cycle)) * 0.014, 0.0) * push
	var up := smoothstep(0.0, 1.0, _lamp_up)
	lamp_grip.visible = up > 0.01
	lamp_grip.position = Vector3(0.235, -0.215, -0.40) + REST * (1.0 - up) + ride + Vector3(-_swing.x, _swing.y, 0.0) * 0.8
	lamp_grip.rotation = Vector3(deg_to_rad(-3.0) - _swing.y * 1.4 - 0.5 * (1.0 - up), deg_to_rad(5.0) + _swing.x * 1.6, deg_to_rad(-6.0) + ride.x * 2.0)
	var raise := smoothstep(0.0, 0.55, view.zoom)
	glasses_grip.visible = raise > 0.01 and view.zoom < 0.55
	glasses_grip.position = Vector3(0.0, lerpf(-0.36, -0.02, raise), lerpf(-0.30, -0.13, raise))
