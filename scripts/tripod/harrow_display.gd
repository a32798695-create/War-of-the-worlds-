class_name HarrowDisplay
extends Node3D
## The machine as the menu shows it: standing on its three feet, shifting its
## weight, looking about, lamps and furnace lit. It decides nothing and needs
## neither a world nor a session.
##
## Its place and direction come from its parent. When a node above it offers
## height_at(x, z) in its own space, the feet stand on that ground, otherwise on a
## plane.

const LEGS := 3

@export var model: HarrowModel
@export var fx: MachineFx
@export var config: HarrowConfig
@export var seed_value := 4

var rig: HarrowRig
var lamps: HarrowLamps
var breath: HarrowBreath
var pose := HarrowPose.new()

var _middle := Vector3.ZERO
var _yaw := 0.0
var _clock := 0.0
var _smoking := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.setup()
	rig = HarrowRig.new(model.skeleton)
	lamps = HarrowLamps.new(config, seed_value)
	breath = HarrowBreath.new(config, seed_value)
	breath.silent = true
	breath.plume = Harrow.PLUME.instantiate() as MachinePlume
	add_child(breath.plume)
	_clock = seed_value * 7.3
	_yaw = global_basis.get_euler().y
	# Poses and particles are in world space, whatever the parent is turned to.
	for node: Node3D in [model, fx]:
		node.top_level = true
		node.global_transform = Transform3D.IDENTITY
	_plant_feet()
	model.global_position = _middle
	lamps.floor_level = _middle.y
	lamps.reset(_yaw)
	lamps.light_now()
	_take_pose(_clock)


## Set the feet down around the middle and find how high the machine stands.
func _plant_feet() -> void:
	var at := global_position
	var level := 0.0
	var spots: Array[Vector3] = []
	for i in LEGS:
		var a := rig.leg_yaw[i] + _yaw
		var spot := at + Vector3(cos(a), 0.0, -sin(a)) * rig.foot_radius
		spot.y = _ground_under(spot)
		spots.append(spot)
		level += spot.y / LEGS
	_middle = Vector3(at.x, level, at.z)
	for i in LEGS:
		var out := ((spots[i] - _middle) * Vector3(1.0, 0.0, 1.0)).normalized()
		pose.feet[i] = Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), spots[i] + Vector3.UP * rig.ankle_height)
		pose.blades[i] = 1.0


func _ground_under(at: Vector3) -> float:
	var node := get_parent()
	while node:
		if node is Node3D and node.has_method(&"height_at"):
			var space := (node as Node3D).global_transform
			var local := space.affine_inverse() * at
			local.y = node.call(&"height_at", local.x, local.z)
			return (space * local).y
		node = node.get_parent()
	return global_position.y


## Two slow waves that never quite repeat carry the weight from foot to foot; the
## bell follows late, the ring turns to look at something and rests there.
func _take_pose(t: float) -> void:
	var shift := Vector3(sin(t * 0.31) * 0.85 + sin(t * 0.127) * 0.5, sin(t * 0.53) * 0.2, cos(t * 0.23) * 0.8)
	var up := Vector3(shift.x * 0.011, 1.0, shift.z * 0.011).normalized()
	pose.yoke = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _yaw), _middle + Vector3.UP * rig.rest_height + shift)
	pose.swing = Vector2(sin(t * 0.31 - 0.9) * 0.026, cos(t * 0.23 - 0.9) * 0.022)
	var look := t / 13.0
	pose.ring = lerpf(_glance(floorf(look)), _glance(floorf(look) + 1.0), smoothstep(0.0, 0.42, fposmod(look, 1.0)))


## Where the bell looks during one spell, radians beside the front.
static func _glance(spell: float) -> float:
	return 0.55 * sin(spell * 2.4 + 0.6)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_take_pose(_clock)
	lamps.ahead = _yaw + pose.ring
	lamps.advance(delta, pose)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else global_position
	model.update_lod(eye)
	rig.apply(pose, model.skeleton.global_position, true)
	lamps.show(rig, fx, self, eye, true)
	if not _smoking:
		_smoking = true
		for k in 20:  # it has been standing there for a while
			breath.advance(0.25, rig, fx, _middle.y, Harrow.Tier.NEAR, 5.0 - k * 0.25)
	breath.advance(delta, rig, fx, _middle.y, Harrow.Tier.NEAR)
	breath.light(model, lamps)
