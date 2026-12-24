class_name GameView
extends Node3D
## What the player sees through: the eyes of somebody on foot, the camera behind a car, the
## view of a machine. One of them is in charge at a time: Game.view.
##
## Finger, mouse and gamepad turn whichever it is through this class, so no control needs to
## know who the player is at the moment.

signal mode_changed(mode: StringName)

@export var camera: Camera3D

## Where the gaze goes, radians.
var yaw := 0.0
var pitch := 0.0

var _mouse := Vector2.ZERO
var _finger := Vector2.ZERO


## From now on the picture is taken from here, and the controls turn this view.
func take_over() -> void:
	if Game.view == self:
		return
	Game.view = self
	_mouse = Vector2.ZERO
	_finger = Vector2.ZERO
	if camera:
		camera.make_current()
	Events.view_changed.emit(self)


func is_in_charge() -> bool:
	return Game.view == self


# --- Modes -----------------------------------------------------------------------------------

## The perspectives this view offers, in the order the camera button goes through them:
## &"eyes" from inside, &"behind" from outside, &"cinema" from places by the way.
func get_modes() -> Array[StringName]:
	return [&"eyes"]


func get_mode() -> StringName:
	return get_modes()[0]


## Implementations store the choice in Settings, so that it is the same next time.
func set_mode(_mode: StringName) -> void:
	pass


func next_mode() -> void:
	var modes := get_modes()
	if modes.size() > 1:
		set_mode(modes[(modes.find(get_mode()) + 1) % modes.size()])


## Whether whoever is played is in the picture.
func shows_player() -> bool:
	return get_mode() != &"eyes"


# --- Turning ---------------------------------------------------------------------------------

## Turn by an angle in degrees, as a finger does it: x to the right, y down.
func drag(by: Vector2) -> void:
	_finger += by


## Two fingers or the wheel: nearer up to 1, farther away down to -1.
func magnify(_by: float) -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_in_charge():
		# Fingers also arrive as a made-up mouse. They turn the view through drag().
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.device != InputEvent.DEVICE_ID_EMULATION:
			_mouse += (event as InputEventMouseMotion).screen_relative


## How far to turn now, from finger, mouse and stick together: x to the right, y down, radians.
## Call once per picture; `slow` below 1 calms the hand, as field glasses need it.
func take_turn(delta: float, slow := 1.0) -> Vector2:
	var mouse := _mouse * deg_to_rad(float(Settings.get_value(&"controls", &"mouse_sensitivity"))) * 0.55
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	stick *= stick.length() * float(Settings.get_value(&"controls", &"stick_sensitivity")) * delta
	var turn := (mouse + stick + Vector2(deg_to_rad(_finger.x), deg_to_rad(_finger.y))) * slow
	_mouse = Vector2.ZERO
	_finger = Vector2.ZERO
	if Settings.get_value(&"controls", &"invert_y"):
		turn.y = -turn.y
	return turn
