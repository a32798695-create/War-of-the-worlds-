class_name Harrow
extends Node3D
## One walking machine: owns its parts and passes a pose from the simulation to
## the model.
##
## The simulation runs in physics ticks and leaves two poses; every rendered
## frame blends them and solves the rig, so feet stay exact at any frame rate.
## The node itself sits on the ground under the yoke and is never rotated.

enum Tier { NEAR, MIDDLE, FAR }

const RAY := preload("res://effects/tripod/machine_ray.tscn")
const PLUME := preload("res://effects/tripod/machine_plume.tscn")

## Physics ticks per simulation step and rendered frames per rig solve, by tier. Two
## ticks are one picture on a phone: a step more would only be blended away. Blending
## over four ticks moves a swinging foot by millimetres from its true way.
const TICKS: PackedInt32Array = [2, 4, 4]
const FRAMES: PackedInt32Array = [1, 1, 3]

@export var config: HarrowConfig
@export var model: HarrowModel
@export var seed_value := 1

## Shared effects and map. Set before the node enters the tree.
var fx: MachineFx
var nav: MachineNav
var rig: HarrowRig
var walk: HarrowSteered
var lamps: HarrowLamps
var breath: HarrowBreath
var brain: HarrowBrain
var voice: HarrowVoice
var shins: HarrowShins
## Set to false to steer the walk by hand, as tests and pictures do.
var thinking := true
## The player's hand on this machine, or null for one with a will of its own.
var driver: MachineDriver
var tier := Tier.NEAR
## True for the few machines whose lamps are true light sources.
var real_lamps := false
## Shown pose: what the last rendered frame looks like.
var shown := HarrowPose.new()
## False while somebody else (the emergence) provides the pose.
var operating := false

var _before := HarrowPose.new()
var _after := HarrowPose.new()
var _elapsed := 0.0
var _tick := 0
var _frame := 0
var _step_seconds := 1.0 / 60.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.setup()
	rig = HarrowRig.new(model.skeleton)
	walk = HarrowSteered.new(config, rig, seed_value)
	walk.foot_landed.connect(_on_foot_landed)
	lamps = HarrowLamps.new(config, seed_value)
	breath = HarrowBreath.new(config, seed_value)
	breath.plume = PLUME.instantiate() as MachinePlume
	add_child(breath.plume)
	var ray := RAY.instantiate() as MachineRay
	add_child(ray)
	brain = HarrowBrain.new(self, nav, ray)
	voice = HarrowVoice.new(self)
	shins = HarrowShins.new(self)
	_tick = seed_value


## Stand at a point, fully operational.
func start_at(at: Vector3, yaw: float) -> void:
	walk.place(at, yaw)
	lamps.reset(yaw)
	lamps.light_now()
	_begin()


## Continue from a pose the emergence left behind.
func start_from(pose: HarrowPose) -> void:
	walk.adopt(pose)
	_begin()


func _begin() -> void:
	operating = true
	_before.copy_from(walk.pose)
	_after.copy_from(walk.pose)
	_elapsed = 0.0
	_move_node()
	show_pose(walk.pose)


## Place the model exactly like this. Used by the emergence and the menu.
func show_pose(pose: HarrowPose) -> void:
	if shown != pose:
		shown.copy_from(pose)
	rig.apply(shown, model.skeleton.global_position, tier != Tier.FAR)
	model.footing.follow(shown.feet, rig.ankle_height, Game.get_focus_position().distance_to(global_position))


## World yaw of the bell's front.
func get_facing() -> float:
	return walk.face_yaw


func _physics_process(delta: float) -> void:
	if not operating:
		return
	_elapsed += delta
	_tick += 1
	if _tick % TICKS[tier] != 0:
		return
	_before.copy_from(_after)
	if thinking:
		brain.advance(_elapsed)
	elif driver:
		driver.advance(_elapsed)
	walk.tick(_elapsed)
	brain.weapon.advance(_elapsed)
	lamps.ahead = walk.face_yaw
	lamps.advance(_elapsed, walk.pose)
	_after.copy_from(walk.pose)
	_step_seconds = _elapsed
	_elapsed = 0.0
	_move_node()
	shins.advance()


func _move_node() -> void:
	global_position = Vector3(walk.body.x, walk.ground, walk.body.y)


func _process(delta: float) -> void:
	if not operating:
		return
	_frame += 1
	if _frame % FRAMES[tier] == 0:
		var t := (_elapsed + Engine.get_physics_interpolation_fraction() * get_physics_process_delta_time()) / _step_seconds
		shown.set_between(_before, _after, clampf(t, 0.0, 1.0))
		show_pose(shown)
	show_effects(delta)


## Lamps, smoke and furnace light for this frame, from the pose on show.
func show_effects(delta: float) -> void:
	lamps.show(rig, fx, self, Game.get_focus_position(), real_lamps)
	brain.weapon.show(delta)
	voice.advance(delta)
	breath.advance(delta, rig, fx, global_position.y, tier)
	if tier != Tier.FAR or _frame % 6 == 0:
		breath.light(model, lamps)


## Middle of the crown, where smoke and voice come from.
func get_crown() -> Vector3:
	return shown.yoke.origin + Vector3.UP * 14.0


## The call that carries over the whole valley.
func sound_horn() -> void:
	Sfx.play_3d(&"machine_horn", get_crown())
	Events.machine_horn.emit(self, get_crown())


func _on_foot_landed(leg: int, strength: float) -> void:
	walk.steps[leg].sink(land(walk.steps[leg].foot, strength))


## Everything the world notices when a foot comes down. Returns how far the ground gave
## way below it: the sole has to follow or it would hang above its own print.
func land(foot: Transform3D, strength: float) -> float:
	var at := foot.origin - foot.basis.y * rig.ankle_height
	var world := Game.world
	fx.footfall(at, strength, world.get_surface(at.x, at.z), world.get_water_depth(at.x, at.z), tier == Tier.NEAR)
	voice.step(at, strength)
	model.shed_soil(0.02)
	Events.machine_footfall.emit(self, at, strength)
	Events.ground_impact.emit(at, 5.5, strength)
	Events.camera_shake.emit(at, strength, 170.0, 0.8)
	var level := world.get_height(at.x, at.z)
	world.apply_impact(at, 4.2, strength, &"foot")
	return maxf(level - world.get_height(at.x, at.z), 0.0)
