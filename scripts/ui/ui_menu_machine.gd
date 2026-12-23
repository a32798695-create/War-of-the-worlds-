class_name UiMenuMachine
extends Node3D
## The machine that stands in the field behind the menu: its true model on its own
## rig, weight moving slowly from leg to leg, furnace and searchlights lit.
##
## It simulates nothing and needs no game world: whoever places it says how high
## the ground is.

const SEED := 5
## Smoke that is already in the air when the menu opens, in seconds.
const SMOKE_BEFORE := 9.0
## Puffs a second, and how thick they are. Many thin ones hang together as a plume
## in the wind of the storm.
const SMOKE_RATE := 11.0
const SMOKE_THICK := 0.34
const STACKS: Array[StringName] = [&"cap_0", &"cap_1", &"cap_2", &"cap_3", &"cap_4", &"cap_5", &"cap_6"]
## Seconds between two looks at the level of detail.
const LOOK_EVERY := 0.5

@export var config: HarrowConfig
@export var model: HarrowModel
@export var fx: MachineFx

## Height of the ground, (x, z) -> metres. Set before the node enters the tree.
var ground: Callable
## Where the viewer stands. The bell keeps turning back to it.
var viewer := Vector3.ZERO

var _rig: HarrowRig
var _lamps: HarrowLamps
var _breath: HarrowBreath
var _pose := HarrowPose.new()
var _middle := Vector3.ZERO
var _yaw := 0.0
var _clock := 0.0
var _next_look := 0.0
var _next_puff := 0.0


func _ready() -> void:
	_middle = global_position
	_yaw = global_basis.get_euler().y
	# The rig turns every part itself and wants a skeleton that is never turned.
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, _middle)
	# Beams and smoke are written in world places.
	fx.top_level = true
	fx.global_transform = Transform3D.IDENTITY
	model.setup()
	_rig = HarrowRig.new(model.skeleton)
	_lamps = HarrowLamps.new(config, SEED)
	_breath = HarrowBreath.new(config, SEED)
	for leg in HarrowRig.LEGS:
		_pose.feet[leg] = _foothold(leg)
	_lamps.reset(_yaw)
	_lamps.light_now()
	_stand()
	_rig.apply(_pose, model.skeleton.global_position)
	# The plume is drawn here; the breath only keeps the fire flickering.
	_breath.smoke = 0.0
	for i in roundi(SMOKE_BEFORE * SMOKE_RATE):
		_puff(i / SMOKE_RATE)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_stand()
	_lamps.ahead = _yaw + _pose.ring
	_lamps.advance(delta, _pose)
	_rig.apply(_pose, model.skeleton.global_position)
	_breath.advance(delta, _rig, fx, _middle.y, Harrow.Tier.MIDDLE)
	_breath.light(model, _lamps)
	_next_puff -= delta * SMOKE_RATE
	if _next_puff <= 0.0:
		_next_puff += 1.0
		_puff(0.0)
	_shine()
	_next_look -= delta
	if _next_look <= 0.0:
		_next_look = LOOK_EVERY
		model.update_lod(viewer)


## The ankle over a foot that carries weight, the sole on the ground.
func _foothold(leg: int) -> Transform3D:
	var bearing := _rig.leg_yaw[leg] + _yaw
	var out := Vector3(cos(bearing), 0.0, -sin(bearing))
	var spot := _middle + out * _rig.foot_radius
	spot.y = ground.call(spot.x, spot.z)
	return Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), spot + Vector3.UP * _rig.ankle_height)


## Slow waves that never quite repeat: the body leans over one leg after another,
## the bell follows late and looks from side to side.
func _stand() -> void:
	var lean := Vector2(sin(_clock * 0.31), cos(_clock * 0.23 + 0.7))
	var middle := _middle + Vector3(lean.x * 1.1, sin(_clock * 0.41 + 1.0) * 0.35, lean.y * 0.9)
	var up := Vector3(lean.x * 0.02, 1.0, lean.y * 0.018).normalized()
	_pose.yoke = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _yaw), middle + Vector3.UP * _rig.rest_height)
	_pose.swing = Vector2(sin(_clock * 0.31 - 0.6), cos(_clock * 0.23 + 0.1)) * 0.028
	_pose.ring = sin(_clock * 0.113) * 0.42 + sin(_clock * 0.047 + 2.0) * 0.2


## One puff that left its stack some seconds ago.
func _puff(age: float) -> void:
	var stack := _rig.bone_transform(STACKS.pick_random())
	fx.puff(fx.crown_smoke, stack.origin, stack.basis.y * randf_range(3.0, 5.0), _middle.y, randf_range(1.1, 1.8), age, SMOKE_THICK)


## Beams, the glare of the glass and the patch each lamp lays on the field.
func _shine() -> void:
	var haze := 0.10 + 0.22 * Game.weather.get_darkness()
	for i in HarrowLamps.LAMPS:
		var pod := _rig.bone_transform(HarrowLamps.PODS[i])
		var aim := -pod.basis.z
		var at := pod.origin + aim
		var reach := _reach(at, aim)
		var length := minf(reach * 1.06, config.beam_length)
		fx.show_beam(at, pod.basis, length, length * config.beam_spread, config.lamp_color * 1.5, haze)
		var facing := maxf(aim.dot((viewer - at).normalized()), 0.0)
		fx.show_glow(at, 1.6 + 5.0 * pow(facing, 24.0), config.lamp_color * (0.45 + 2.2 * pow(facing, 10.0)), 0.4)
		if reach < config.beam_length:
			fx.show_glow(at + aim * reach, reach * config.beam_spread * 1.5, config.lamp_color * 0.34, 0.6, 1.0)


## Distance along a beam to the ground.
func _reach(at: Vector3, aim: Vector3) -> float:
	if aim.y > -0.04:
		return config.lamp_range
	var far := 40.0
	for k in 3:
		var p := at + aim * far
		far = clampf((at.y - float(ground.call(p.x, p.z))) / -aim.y, 5.0, config.lamp_range)
	return far
