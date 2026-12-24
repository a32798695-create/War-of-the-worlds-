class_name PlayerFeet
extends Node
## Steps and breath. One walking cycle drives both the sound of each foot and
## the movement of the head, so the two can never drift apart.

const SURFACES: Dictionary[int, StringName] = {
	WorldProvider.Surface.GRASS: &"grass", WorldProvider.Surface.DIRT: &"dirt", WorldProvider.Surface.FOREST: &"forest",
	WorldProvider.Surface.ROCK: &"concrete", WorldProvider.Surface.SAND: &"dirt", WorldProvider.Surface.GRAVEL: &"gravel",
	WorldProvider.Surface.ASPHALT: &"asphalt", WorldProvider.Surface.CONCRETE: &"concrete", WorldProvider.Surface.FIELD: &"grass",
	WorldProvider.Surface.WATER: &"water", WorldProvider.Surface.WOOD: &"wood", WorldProvider.Surface.METAL: &"concrete",
	WorldProvider.Surface.CARPET: &"dirt", WorldProvider.Surface.TILE: &"concrete",
}
## Length of one step in metres at a stroll and at a run.
const STEP_SLOW := 0.62
const STEP_FAST := 1.32

@export var body: PlayerBody

## Counts steps; the fraction is the way through the current one.
var cycle := 0.0
## 0 at rest .. 1 walking .. 1.6 running: how hard the head moves.
var effort := 0.0
var steps := 0

var _inhale := true
var _next_breath := 3.0


func _ready() -> void:
	body.landed.connect(_on_landed)
	body.jumped.connect(func() -> void: _play(&"jump", 0.0))
	body.stance_changed.connect(func(_crouched: bool) -> void: _play(&"cloth", 0.0))


func _physics_process(delta: float) -> void:
	var speed := body.get_ground_speed()
	var walking := body.has_footing() or body.swimming
	var goal := clampf(speed / body.walk_speed, 0.0, 1.0) + 0.6 * smoothstep(body.walk_speed, body.run_speed, speed) if walking else 0.0
	effort = lerpf(effort, goal, 1.0 - exp(-delta * 9.0))
	if walking and speed > 0.35:
		var stride := lerpf(STEP_SLOW, STEP_FAST, clampf((speed - 1.2) / (body.run_speed - 1.2), 0.0, 1.0))
		if body.swimming:
			stride = 1.9
		var before := floori(cycle)
		cycle += speed * delta / stride
		if floori(cycle) != before:
			_step(speed)
	else:
		# Feet come together when standing.
		cycle = lerpf(cycle, roundf(cycle), 1.0 - exp(-delta * 6.0))
	_breathe(delta)


func surface_name() -> StringName:
	if body.water_depth > 0.06:
		return &"water"
	return SURFACES.get(body.surface, &"grass")


func _step(speed: float) -> void:
	steps += 1
	var side := 0.13 if steps % 2 else -0.13
	var at := body.global_position + Basis(Vector3.UP, body.view.yaw).x * side
	var running := speed > (body.walk_speed + body.run_speed) * 0.5
	var quiet := 0.0
	if body.pace == PlayerBody.Pace.CROUCH:
		quiet = -11.0
	elif body.pace == PlayerBody.Pace.STROLL:
		quiet = -5.0
	Sfx.play_3d(StringName(("run_" if running else "footstep_") + surface_name()), at, quiet)
	if running and steps % 2 == 0:
		_play(&"cloth", -3.0)


func _on_landed(speed: float) -> void:
	_play(&"land_hard" if speed > 7.0 else &"land", clampf((speed - 4.0) * 1.5, -8.0, 3.0))
	Sfx.play_3d(StringName("run_" + surface_name()), body.global_position, clampf((speed - 4.0) * 1.2, -6.0, 3.0))


## Breath is only heard when it is working hard, or when the world is silent.
func _breathe(delta: float) -> void:
	_next_breath -= delta
	if _next_breath > 0.0 or not body.can_move:
		return
	var tired := 1.0 - body.stamina
	var hush := Sfx.director.scene.hush if Sfx.director else 0.0
	var kind := "calm"
	var gap := Vector2(1.6, 2.6)
	var loud := -8.0 + 9.0 * hush
	if body.pace == PlayerBody.Pace.RUN and tired > 0.12:
		kind = "run"
		gap = Vector2(0.40, 0.46)
		loud = lerpf(-12.0, 0.0, tired)
	elif tired > 0.35:
		kind = "tired"
		gap = Vector2(0.75, 1.0)
		loud = lerpf(-12.0, 0.0, tired)
	elif hush < 0.2 and body.exposure.ratio < 0.1:
		_next_breath = 1.0
		return
	Sfx.play_ui(StringName("breath_%s_%s" % [kind, "in" if _inhale else "out"]), loud)
	_next_breath = gap.x if _inhale else gap.y
	_inhale = not _inhale


func _play(id: StringName, volume: float) -> void:
	Sfx.play_ui(id, volume)
