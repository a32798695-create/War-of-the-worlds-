class_name WeatherLens
extends CanvasLayer
## Everything the eye adds to the picture: grain, soft corners, the burn of the
## beam, water over the face, and the ghost a bolt leaves on the retina.

const GHOSTS := 3
const GHOST_SECONDS := 2.6
const GHOST_POINTS := 26

@export var rect: ColorRect

## How far the player has dissolved into light, set by whoever ends the session.
var dissolve := 0.0
## 0..1, eased. Water in front of the eyes.
var underwater := 0.0

var _material: ShaderMaterial
var _burn := 0.0
var _burn_target := 0.0
var _clock := 0.0
var _ghosts: Array[Line2D] = []
var _ages := PackedFloat32Array()
var _next := 0


func _ready() -> void:
	_material = rect.material as ShaderMaterial
	Events.player_exposure_changed.connect(func(ratio: float) -> void: _burn_target = ratio)
	Events.game_phase_changed.connect(_on_phase_changed)
	for i in GHOSTS:
		var line := Line2D.new()
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.visible = false
		add_child(line)
		_ghosts.append(line)
		_ages.append(INF)


func _on_phase_changed(phase: int, _previous: int) -> void:
	if phase == Game.Phase.PROLOGUE or phase == Game.Phase.MENU:
		_burn_target = 0.0
		_burn = 0.0
		dissolve = 0.0


func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, 100.0)
	underwater = move_toward(underwater, _depth_of_eye(), delta * 7.0)
	_burn = lerpf(_burn, _burn_target, 1.0 - exp(-delta * (9.0 if _burn_target > _burn else 2.2)))
	var size := get_viewport().get_visible_rect().size
	_material.set_shader_parameter(&"burn", _burn if _burn > 0.003 else 0.0)
	_material.set_shader_parameter(&"dissolve", dissolve)
	_material.set_shader_parameter(&"underwater", underwater)
	_material.set_shader_parameter(&"clock", _clock)
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	for i in GHOSTS:
		if _ages[i] == INF:
			continue
		_ages[i] += delta
		var t := _ages[i] / GHOST_SECONDS
		if t >= 1.0:
			_ages[i] = INF
			_ghosts[i].visible = false
			continue
		# A green-white trace that sinks to violet, as eyes do.
		var strength := smoothstep(0.0, 0.05, t) * pow(1.0 - t, 1.8)
		_ghosts[i].default_color = Color(0.42, 0.52, 0.62).lerp(Color(0.32, 0.12, 0.42), smoothstep(0.05, 0.45, t)) * Color(1, 1, 1, 0.42 * strength)
		_ghosts[i].width = lerpf(5.0, 9.0, t)


## 1 when the camera is below the surface of a lake or river.
func _depth_of_eye() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var at := camera.global_position
	return smoothstep(0.03, -0.05, at.y - Game.world.get_water_height(at.x, at.z))


## Burn the shape of a bolt into the view, where it stood on the screen.
func add_ghost(channel: PackedVector3Array, power: float, distance: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or channel.size() < 2 or distance > 2600.0:
		return
	var points := PackedVector2Array()
	for i in GHOST_POINTS:
		var at := channel[roundi(float(i) / (GHOST_POINTS - 1) * (channel.size() - 1))]
		if camera.is_position_behind(at):
			return
		points.append(camera.unproject_position(at))
	var line := _ghosts[_next]
	line.points = points
	line.visible = true
	line.default_color = Color.TRANSPARENT
	line.scale = Vector2.ONE
	_ages[_next] = 0.12 / maxf(power, 0.3)
	_next = (_next + 1) % GHOSTS
