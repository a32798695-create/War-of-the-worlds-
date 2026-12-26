class_name UiModePerson
extends Node3D
## Whoever is played in the human mode, standing in the street on the card of that mode: they have
## stopped, and look up at the machine and now and then away from it. The same figure as in the
## game, made without a crowd around it. Stands between the feet, looks to -Z.

@export var cast: CivCast
@export var body_material: ShaderMaterial
@export var head_material: ShaderMaterial
@export var hair_material: ShaderMaterial
## Where the machine is from here: turn to the left and up, in radians.
@export var towards := Vector2(-0.14, 0.24)

var _figure: PersonFigure
var _left := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_figure = CivWardrobe.new(cast, body_material, head_material, hair_material).make(-1)
	# Everybody else's clothes and heads leave the memory again.
	cast = null
	add_child(_figure)
	_figure.play(&"stand", 0.0)
	_figure.look(towards.x, towards.y)


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = randf_range(2.2, 5.0)
	# Most of the time the eyes stay on the machine, sometimes they look for a way to go.
	if randf() < 0.72:
		_figure.look(towards.x + randf_range(-0.10, 0.10), towards.y + randf_range(-0.05, 0.05))
	else:
		_figure.look([0.75, -0.8].pick_random(), 0.05)
