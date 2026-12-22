class_name HarrowPose
extends RefCounted
## Everything that defines how the machine stands at one instant.
##
## Locomotion and the emergence both produce this; HarrowRig turns it into bone
## transforms. Feet and yoke are world transforms, so a planted foot is exact by
## construction and blending two poses never makes it slide.

const LEGS := 3

## Centre of the carriage. Y is its up axis; legs sit at fixed angles around it.
var yoke := Transform3D.IDENTITY
## Ankle centres. Y points away from the ground, X is the first blade.
var feet: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
## Per foot: 0 blades folded to a point .. 1 spread and biting.
var blades := PackedFloat32Array([1.0, 1.0, 1.0])
## Angle of the toothed ring (and bell, crown) relative to the yoke.
var ring := 0.0
## Horizontal lean of the bell axis in world space, metres per metre.
var swing := Vector2.ZERO
## 0 shut .. 1 petals fully raised.
var shutters := 0.0
## 0 stowed .. 1 emitter lowered out of the bell.
var mount := 0.0
## World direction of the emitter.
var aim := Vector3.DOWN
var rotor := 0.0
## Lamp carriage angles on the rail, and world directions of the beams.
var lamp_rail := PackedFloat32Array([0.0, 0.0])
var lamp_aim: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
## 0 shut .. 1 crown dampers open.
var caps := 0.0


func copy_from(o: HarrowPose) -> void:
	yoke = o.yoke
	for i in LEGS:
		feet[i] = o.feet[i]
		blades[i] = o.blades[i]
	ring = o.ring
	swing = o.swing
	shutters = o.shutters
	mount = o.mount
	aim = o.aim
	rotor = o.rotor
	for i in 2:
		lamp_rail[i] = o.lamp_rail[i]
		lamp_aim[i] = o.lamp_aim[i]
	caps = o.caps


## Blend a towards b into this pose. Unchanged feet are copied bit for bit.
func set_between(a: HarrowPose, b: HarrowPose, t: float) -> void:
	yoke = a.yoke.interpolate_with(b.yoke, t)
	for i in LEGS:
		feet[i] = b.feet[i] if a.feet[i] == b.feet[i] else a.feet[i].interpolate_with(b.feet[i], t)
		blades[i] = lerpf(a.blades[i], b.blades[i], t)
	ring = lerpf(a.ring, b.ring, t)
	swing = a.swing.lerp(b.swing, t)
	shutters = lerpf(a.shutters, b.shutters, t)
	mount = lerpf(a.mount, b.mount, t)
	aim = _toward(a.aim, b.aim, t)
	rotor = lerpf(a.rotor, b.rotor, t)
	for i in 2:
		lamp_rail[i] = lerpf(a.lamp_rail[i], b.lamp_rail[i], t)
		lamp_aim[i] = _toward(a.lamp_aim[i], b.lamp_aim[i], t)
	caps = lerpf(a.caps, b.caps, t)


static func _toward(a: Vector3, b: Vector3, t: float) -> Vector3:
	var v := a.lerp(b, t)
	return v.normalized() if v.length_squared() > 0.0001 else b
