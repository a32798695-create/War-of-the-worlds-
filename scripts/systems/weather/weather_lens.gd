class_name WeatherLens
extends CanvasLayer
## Everything the eye adds to the picture: grain, soft corners, the burn of the
## beam, water over the face, and the ghost a bolt leaves on the retina.

const GHOSTS := 3
const GHOST_SECONDS := 2.6
## The eye shows the trace of a bolt only when the bolt itself has gone out.
const GHOST_DELAY := 0.6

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
	var across := GradientTexture2D.new()
	across.width = 4
	across.height = 32
	across.fill_to = Vector2(0.0, 1.0)
	across.gradient = Gradient.new()
	across.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	across.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	for i in GHOSTS:
		var line := Line2D.new()
		line.joint_mode = Line2D.LINE_JOINT_BEVEL
		line.texture = across
		line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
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
		if _ages[i] < 0.0:
			continue
		_ghosts[i].visible = true
		var t := _ages[i] / GHOST_SECONDS
		if t >= 1.0:
			_ages[i] = INF
			_ghosts[i].visible = false
			continue
		# A green-white trace that sinks to violet, as eyes do.
		var strength := smoothstep(0.0, 0.12, t) * pow(1.0 - t, 1.8)
		_ghosts[i].default_color = Color(0.42, 0.52, 0.62).lerp(Color(0.32, 0.12, 0.42), smoothstep(0.05, 0.45, t)) * Color(1, 1, 1, 0.55 * strength)
		_ghosts[i].width = lerpf(16.0, 26.0, t)


## 1 when the camera is below the surface of a lake or river.
func _depth_of_eye() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var at := camera.global_position
	return smoothstep(0.03, -0.05, at.y - Game.world.get_water_height(at.x, at.z))


## Burn the shape of a bolt into the view, where it stood on the screen.
func add_ghost(channel: PackedVector3Array, distance: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or channel.size() < 2 or distance > 2600.0:
		return
	var view := get_viewport().get_visible_rect().grow(200.0)
	var points := PackedVector2Array()
	for at in channel:
		if camera.is_position_behind(at):
			continue
		var point := camera.unproject_position(at)
		if view.has_point(point) and (points.is_empty() or points[-1].distance_squared_to(point) > 64.0):
			points.append(point)
	if points.size() < 2:
		return
	_ghosts[_next].points = points
	_ghosts[_next].visible = false
	_ages[_next] = -GHOST_DELAY
	_next = (_next + 1) % GHOSTS
