class_name HarrowRig
extends RefCounted
## Exact mechanical solver: HarrowPose in, bone transforms out.
##
## All dimensions come from the skeleton's rest pose, so the model file is the
## only source of geometry. Two-bone legs are solved analytically with the knee
## above the hip; every piston is aimed pivot to pivot; the ankle is a real
## universal joint with a swivel collar on the shin.

const LEGS := 3
const LEG_BONES: PackedStringArray = [
	"coxa", "femur", "shin", "collar", "cross", "foot", "blade_a", "blade_b", "blade_c",
	"hip_barrel", "hip_rod", "knee_barrel", "knee_rod",
	"ankle_barrel_l", "ankle_rod_l", "ankle_barrel_r", "ankle_rod_r",
]
enum { COXA, FEMUR, SHIN, COLLAR, CROSS, FOOT, BLADE_A, BLADE_B, BLADE_C, HIP_B, HIP_R, KNEE_B, KNEE_R, ANKLE_BL, ANKLE_RL, ANKLE_BR, ANKLE_RR }

const RING_RATIO := 96.0 / 11.0
## Rotation that folds a ploughshare from its planted angle into a spear point.
const BLADE_FOLD := deg_to_rad(-42.0)
const SHUTTER_OPEN := deg_to_rad(128.0)
const MOUNT_TRAVEL := 1.9
const CAP_OPEN := deg_to_rad(-72.0)

var femur_length := 0.0
var shin_length := 0.0
## Ankle height over the ground when planted.
var ankle_height := 0.0
## Rest height of the yoke and radius of the planted feet.
var rest_height := 0.0
var foot_radius := 0.0
var leg_yaw := PackedFloat32Array()
## Shortest and longest usable hinge-to-ankle distance.
var reach := Vector2.ZERO

## Results of the last solve, in world space, for effects, sound and collision.
var knee: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var hip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
## How far each leg was from reaching its ankle target, metres. 0 when solvable.
var miss := PackedFloat32Array([0.0, 0.0, 0.0])
## Femur elevation per leg, radians. Drives servo sound and limits.
var femur_angle := PackedFloat32Array([0.0, 0.0, 0.0])
var bell_basis := Basis.IDENTITY
var pivot := Vector3.ZERO
var emitter_tip := Vector3.ZERO

var _skeleton: Skeleton3D
var _leg_id: Array[PackedInt32Array] = []
var _leg_basis: Array[Basis] = []
var _id: Dictionary[StringName, int] = {}
var _origin: Dictionary[StringName, Vector3] = {}

# Planar constants of a leg (leg space, x outward, y up), relative to the pin.
var _pin_r := 0.0
var _pin_y := 0.0
var _hinge_x := 0.0
var _femur_rest := 0.0
var _shin_rest := 0.0
var _hip_a := Vector2.ZERO
var _hip_b := Vector2.ZERO
var _hip_rest := 0.0
var _knee_a := Vector2.ZERO
var _knee_b := Vector2.ZERO
var _knee_rest := 0.0
var _collar_rest_inv := Basis.IDENTITY
var _blade_origin: Array[Vector3] = []
var _blade_yaw: Array[Basis] = []
var _ankle_top: Array[Vector3] = []
var _ankle_foot: Array[Vector3] = []
var _ankle_tangent: Array[Vector3] = []
var _ankle_rest_inv: Array[Basis] = []
var _cap_axis: Array[Vector3] = []
var _shutter_axis: Array[Vector3] = []


func _init(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	for b in skeleton.get_bone_count():
		var n := StringName(skeleton.get_bone_name(b))
		_id[n] = b
		_origin[n] = skeleton.get_bone_rest(b).origin
	rest_height = _origin[&"yoke"].y
	for i in LEGS:
		var ids := PackedInt32Array()
		for n: String in LEG_BONES:
			ids.append(_id[StringName("%s_%d" % [n, i])])
		_leg_id.append(ids)
		var basis := skeleton.get_bone_rest(ids[COXA]).basis
		_leg_basis.append(basis)
		leg_yaw.append(basis.get_euler().y)
	_read_leg_rest()
	for i in 4:
		_shutter_axis.append(Basis(Vector3.UP, i * PI * 0.5) * Vector3.BACK)
	for i in 7:
		var at := _origin[StringName("cap_%d" % i)]
		var yaw := atan2(-at.z, at.x) if i > 0 else 0.0
		_cap_axis.append(Basis(Vector3.UP, yaw) * Vector3.BACK)


func _read_leg_rest() -> void:
	var inv := _leg_basis[0].inverse()
	var ids := _leg_id[0]
	var at := func(bone: int) -> Vector3: return inv * _skeleton.get_bone_rest(ids[bone]).origin
	var pin: Vector3 = at.call(COXA)
	var hinge: Vector3 = at.call(FEMUR)
	var knee_at: Vector3 = at.call(SHIN)
	var ankle: Vector3 = at.call(FOOT)
	_pin_r = pin.x
	_pin_y = pin.y - rest_height
	_hinge_x = hinge.x - pin.x
	var f := Vector2(knee_at.x - hinge.x, knee_at.y - hinge.y)
	var s := Vector2(ankle.x - knee_at.x, ankle.y - knee_at.y)
	femur_length = f.length()
	shin_length = s.length()
	reach = Vector2(shin_length - femur_length + 0.35, shin_length + femur_length - 2.5)
	_femur_rest = f.angle()
	_shin_rest = s.angle()
	ankle_height = ankle.y
	foot_radius = ankle.x
	var flat := func(v: Vector3, o: Vector3) -> Vector2: return Vector2(v.x - o.x, v.y - o.y)
	_hip_a = flat.call(at.call(HIP_B), pin)
	_hip_b = (flat.call(at.call(HIP_R), hinge) as Vector2).rotated(-_femur_rest)
	_hip_rest = (flat.call(at.call(HIP_R), at.call(HIP_B)) as Vector2).angle()
	_knee_a = (flat.call(at.call(KNEE_B), hinge) as Vector2).rotated(-_femur_rest)
	_knee_b = (flat.call(at.call(KNEE_R), knee_at) as Vector2).rotated(-_shin_rest)
	_knee_rest = (flat.call(at.call(KNEE_R), at.call(KNEE_B)) as Vector2).angle()
	var up := -Vector3(cos(_shin_rest), sin(_shin_rest), 0.0)
	var collar_rest := Basis(up.cross(Vector3.BACK), up, Vector3.BACK)
	_collar_rest_inv = collar_rest.inverse()
	for bone: int in [BLADE_A, BLADE_B, BLADE_C]:
		var o: Vector3 = at.call(bone) - ankle
		_blade_origin.append(o)
		_blade_yaw.append(Basis(Vector3.UP, atan2(-o.z, o.x)))
	for pair: Vector2i in [Vector2i(ANKLE_BL, ANKLE_RL), Vector2i(ANKLE_BR, ANKLE_RR)]:
		var top: Vector3 = at.call(pair.x)
		var foot: Vector3 = at.call(pair.y)
		_ankle_top.append(_collar_rest_inv * (top - ankle))
		_ankle_foot.append(foot - ankle)
		var radial := foot - ankle
		radial.y = 0.0
		var tangent := Vector3.UP.cross(radial).normalized()
		_ankle_tangent.append(_collar_rest_inv * tangent)
		_ankle_rest_inv.append(_aim_basis(foot - top, tangent).inverse())


## Height of the yoke over an ankle `flat` metres away from its axis at which the
## femur stands exactly at `angle` radians.
func highest_yoke(flat: float, angle: float) -> float:
	var out := flat - _pin_r - _hinge_x - femur_length * cos(angle)
	return sqrt(maxf(shin_length * shin_length - out * out, 1.0)) - femur_length * sin(angle) - _pin_y


## Lowest the yoke may stand over an ankle `flat` metres away from its axis before
## the leg is folded as far as it goes.
func lowest_yoke(flat: float) -> float:
	var h := flat - _pin_r - _hinge_x
	return sqrt(maxf(reach.x * reach.x - h * h, 0.0)) - _pin_y


## Where the coxa of a leg turns, in the world.
func pin_of(leg: int, yoke: Transform3D) -> Vector3:
	return yoke.origin + yoke.basis * _leg_basis[leg] * Vector3(_pin_r, _pin_y, 0.0)


## How far beside that pin an ankle has to stay that hangs `fall` metres below it, or the leg
## would fold past its limit.
func least_beside(fall: float) -> float:
	return sqrt(maxf(reach.x * reach.x - fall * fall, 0.0)) + _hinge_x


## World position of a hip hinge for a yoke and an ankle: the coxa always faces
## the ankle.
func hinge_of(leg: int, yoke: Transform3D, ankle: Vector3) -> Vector3:
	var frame := yoke.basis * _leg_basis[leg]
	var pin := yoke.origin + frame * Vector3(_pin_r, _pin_y, 0.0)
	var out := ankle - pin
	return pin + (out - frame.y * out.dot(frame.y)).normalized() * _hinge_x


## A raised ankle close under its hip would fold the leg past its limit: slide it
## outwards, away from the coxa pin, just far enough. Smooth, and without effect
## where the leg has room.
func clear_of_hip(leg: int, yoke: Transform3D, ankle: Vector3) -> Vector3:
	var frame := yoke.basis * _leg_basis[leg]
	var off := ankle - (yoke.origin + frame * Vector3(_pin_r, _pin_y, 0.0))
	var fall := off.dot(frame.y)
	var room := reach.x * reach.x - fall * fall
	if room <= 0.0:
		return ankle
	var out := off - frame.y * fall
	var have := out.length()
	var need := sqrt(room) + _hinge_x
	var soft := minf(3.0, sqrt(room))
	if have > need + soft:
		return ankle
	var x := clampf(0.5 + 0.5 * (have - need) / soft, 0.0, 1.0)
	var far := lerpf(need, have, x) + soft * x * (1.0 - x)
	return ankle + (out / have if have > 0.01 else frame.x) * (far - have)


static func _aim_basis(along: Vector3, side: Vector3) -> Basis:
	var z := along.normalized()
	var x := (side - z * side.dot(z)).normalized()
	return Basis(x, z.cross(x), z)


## Solve the pose. `offset` is the world position of the skeleton (which is never
## rotated). fine = false skips parts nobody can see from far away.
func apply(pose: HarrowPose, offset: Vector3, fine := true) -> void:
	var yoke := pose.yoke
	yoke.origin -= offset
	_apply_body(pose, yoke, offset, fine)
	for i in LEGS:
		var foot := pose.feet[i]
		foot.origin -= offset
		_apply_leg(i, yoke, foot, pose.blades[i], offset, fine)


func _apply_leg(i: int, yoke: Transform3D, foot: Transform3D, blades: float, offset: Vector3, fine: bool) -> void:
	var sk := _skeleton
	var ids := _leg_id[i]
	var ankle := foot.origin
	var q := _leg_basis[i].inverse() * (yoke.basis.inverse() * (ankle - yoke.origin))
	var dx := q.x - _pin_r
	var turn := atan2(-q.z, dx)
	var h := sqrt(dx * dx + q.z * q.z) - _hinge_x
	var dy := q.y - _pin_y
	var raw := sqrt(h * h + dy * dy)
	var d := clampf(raw, shin_length - femur_length + 0.01, shin_length + femur_length - 0.01)
	miss[i] = absf(raw - d)
	var a := acos(clampf((femur_length * femur_length + d * d - shin_length * shin_length) / (2.0 * femur_length * d), -1.0, 1.0))
	var fa := atan2(dy, h) + a
	femur_angle[i] = fa
	var fdir := Vector2(cos(fa), sin(fa))
	var k2 := Vector2(_hinge_x, 0.0) + fdir * femur_length
	var goal := Vector2(_hinge_x, 0.0) + Vector2(h, dy) * (d / maxf(raw, 0.001))
	var sa := (goal - k2).angle()

	var leg := yoke.basis * _leg_basis[i] * Basis(Vector3.UP, turn)
	var pin := yoke.origin + yoke.basis * (_leg_basis[i] * Vector3(_pin_r, _pin_y, 0.0))
	var hinge := pin + leg.x * _hinge_x
	var knee_at := pin + leg.x * k2.x + leg.y * k2.y
	hip[i] = hinge + offset
	knee[i] = knee_at + offset
	var df := fa - _femur_rest
	var ds := sa - _shin_rest
	var fb := leg * Basis(Vector3.BACK, df)
	var sb := leg * Basis(Vector3.BACK, ds)
	sk.set_bone_pose(ids[COXA], Transform3D(leg, pin))
	sk.set_bone_pose(ids[FEMUR], Transform3D(fb, hinge))
	sk.set_bone_pose(ids[SHIN], Transform3D(sb, knee_at))

	# Pistons that work in the plane of the leg.
	var ha := _hip_a
	var hb := Vector2(_hinge_x, 0.0) + _hip_b.rotated(fa)
	var hbasis := leg * Basis(Vector3.BACK, (hb - ha).angle() - _hip_rest)
	sk.set_bone_pose(ids[HIP_B], Transform3D(hbasis, pin + leg.x * ha.x + leg.y * ha.y))
	sk.set_bone_pose(ids[HIP_R], Transform3D(hbasis, pin + leg.x * hb.x + leg.y * hb.y))
	var ka := Vector2(_hinge_x, 0.0) + _knee_a.rotated(fa)
	var kb := k2 + _knee_b.rotated(sa)
	var kbasis := leg * Basis(Vector3.BACK, (kb - ka).angle() - _knee_rest)
	sk.set_bone_pose(ids[KNEE_B], Transform3D(kbasis, pin + leg.x * ka.x + leg.y * ka.y))
	sk.set_bone_pose(ids[KNEE_R], Transform3D(kbasis, pin + leg.x * kb.x + leg.y * kb.y))

	# Universal joint: the collar swivels so both joint axes stay square.
	var up := (knee_at - ankle).normalized()
	var fx := foot.basis.x
	var side := foot.basis.z
	var c1 := fx.cross(up)
	# A shin lying flat has no unique joint axis and would flip the collar by half a
	# turn (the emergence does that): stay with the side axis of the foot there.
	var upright := c1.dot(side)
	var firm := sqrt(upright * upright + 0.02)
	c1 = side * firm + (c1 - side * upright) * (upright / firm)
	c1 = (c1 - up * c1.dot(up)).normalized()
	var collar := Basis(up.cross(c1), up, c1)
	var collar_pose := collar * _collar_rest_inv
	sk.set_bone_pose(ids[COLLAR], Transform3D(collar_pose, ankle))
	sk.set_bone_pose(ids[CROSS], Transform3D(Basis(fx, c1.cross(fx).normalized(), c1), ankle))
	sk.set_bone_pose(ids[FOOT], foot)
	var fold := Basis(Vector3.BACK, BLADE_FOLD * (1.0 - blades))
	for b in 3:
		var turned := _blade_yaw[b] * fold * _blade_yaw[b].inverse()
		sk.set_bone_pose(ids[BLADE_A + b], Transform3D(foot.basis * turned, foot * _blade_origin[b]))
	if not fine:
		return
	for s in 2:
		var top := ankle + collar * _ankle_top[s]
		var low := foot * _ankle_foot[s]
		var basis := _aim_basis(low - top, collar * _ankle_tangent[s]) * _ankle_rest_inv[s]
		sk.set_bone_pose(ids[ANKLE_BL + s * 2], Transform3D(basis, top))
		sk.set_bone_pose(ids[ANKLE_RL + s * 2], Transform3D(basis, low))


func _apply_body(pose: HarrowPose, yoke: Transform3D, offset: Vector3, fine: bool) -> void:
	var sk := _skeleton
	var rise := Vector3(0.0, -rest_height, 0.0)
	sk.set_bone_pose(_id[&"yoke"], yoke)
	var ring := yoke.basis * Basis(Vector3.UP, pose.ring)
	sk.set_bone_pose(_id[&"ring"], Transform3D(ring, yoke * (_origin[&"ring"] + rise)))

	# The bell hangs along gravity plus its swing; the gimbal splits that into
	# two hinge angles in the frame of the turning ring.
	var down := Vector3(pose.swing.x, -1.0, pose.swing.y).normalized()
	var local := ring.inverse() * down
	var rz := asin(clampf(local.x, -0.6, 0.6))
	var rx := atan2(-local.z, -local.y)
	var gimbal := ring * Basis(Vector3.RIGHT, rx)
	var bell := gimbal * Basis(Vector3.BACK, rz)
	var hang := yoke * (_origin[&"bell"] + rise)
	bell_basis = bell
	pivot = hang + offset
	sk.set_bone_pose(_id[&"gimbal"], Transform3D(gimbal, hang))
	sk.set_bone_pose(_id[&"bell"], Transform3D(bell, hang))
	var from_pivot := -_origin[&"bell"]
	for i in 4:
		var n := _SHUTTERS[i]
		sk.set_bone_pose(_id[n], Transform3D(bell * Basis(_shutter_axis[i], SHUTTER_OPEN * pose.shutters), hang + bell * (_origin[n] + from_pivot)))
	var drop := Vector3(0.0, -MOUNT_TRAVEL * pose.mount, 0.0)
	sk.set_bone_pose(_id[&"mount"], Transform3D(bell, hang + bell * (_origin[&"mount"] + from_pivot + drop)))
	var head := hang + bell * (_origin[&"emitter"] + from_pivot + drop)
	var aim := Basis(Quaternion(-bell.y, pose.aim)) * bell if (-bell.y).dot(pose.aim) > -0.999 else bell
	sk.set_bone_pose(_id[&"emitter"], Transform3D(aim, head))
	emitter_tip = head - aim.y * 3.0 + offset
	sk.set_bone_pose(_id[&"rotor"], Transform3D(bell * Basis(Vector3.UP, pose.rotor), hang + bell * (_origin[&"rotor"] + from_pivot)))

	for i in 2:
		_apply_lamp(i, pose, yoke, rise)
	if not fine:
		return
	var spin := yoke.basis * Basis(Vector3.UP, -pose.ring * RING_RATIO)
	for i in 3:
		sk.set_bone_pose(_id[_PINIONS[i]], Transform3D(spin, yoke * (_origin[_PINIONS[i]] + rise)))
	var ring_at := yoke * (_origin[&"ring"] + rise)
	for i in 7:
		var o := _origin[_CAPS[i]] - _origin[&"ring"]
		sk.set_bone_pose(_id[_CAPS[i]], Transform3D(ring * Basis(_cap_axis[i], CAP_OPEN * pose.caps), ring_at + ring * o))


func _apply_lamp(i: int, pose: HarrowPose, yoke: Transform3D, rise: Vector3) -> void:
	var sk := _skeleton
	var cart := yoke.basis * Basis(Vector3.UP, pose.lamp_rail[i])
	var center := yoke * (_origin[_LAMPS[i * 3]] + rise)
	sk.set_bone_pose(_id[_LAMPS[i * 3]], Transform3D(cart, center))
	var rail := _origin[_LAMPS[i * 3]]
	var d := yoke.basis.inverse() * pose.lamp_aim[i]
	var pan := atan2(-d.x, -d.z)
	var tilt := asin(clampf(d.y, -1.0, 1.0))
	var fork := yoke.basis * Basis(Vector3.UP, pan)
	sk.set_bone_pose(_id[_LAMPS[i * 3 + 1]], Transform3D(fork, center + cart * (_origin[_LAMPS[i * 3 + 1]] - rail)))
	sk.set_bone_pose(_id[_LAMPS[i * 3 + 2]], Transform3D(fork * Basis(Vector3.RIGHT, tilt), center + cart * (_origin[_LAMPS[i * 3 + 2]] - rail)))


## World transform of a bone after the last solve.
func bone_transform(bone: StringName) -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_id[bone])


## Point given in the model's rest space, carried along by a bone.
func attached(bone: StringName, rest_point: Vector3) -> Vector3:
	var id := _id[bone]
	return _skeleton.global_transform * (_skeleton.get_bone_global_pose(id) * (_skeleton.get_bone_rest(id).affine_inverse() * rest_point))


const _SHUTTERS: Array[StringName] = [&"shutter_0", &"shutter_1", &"shutter_2", &"shutter_3"]
const _PINIONS: Array[StringName] = [&"pinion_0", &"pinion_1", &"pinion_2"]
const _CAPS: Array[StringName] = [&"cap_0", &"cap_1", &"cap_2", &"cap_3", &"cap_4", &"cap_5", &"cap_6"]
const _LAMPS: Array[StringName] = [&"lamp_a_cart", &"lamp_a_fork", &"lamp_a_pod", &"lamp_b_cart", &"lamp_b_fork", &"lamp_b_pod"]
