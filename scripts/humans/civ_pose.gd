class_name CivPose
extends RefCounted
## The pose of one person as plain numbers: read from clips, laid over each other, and led by hand.
##
## Figures look to -Z, their left is -X, the origin lies between the feet. Bones do not turn in rest.

enum { PELVIS, SPINE_1, SPINE_2, SPINE_3, NECK, HEAD, CLAVICLE_L, UPPER_ARM_L, FOREARM_L, HAND_L, CLAVICLE_R, UPPER_ARM_R, FOREARM_R,
	HAND_R, THIGH_L, CALF_L, FOOT_L, BALL_L, THIGH_R, CALF_R, FOOT_R, BALL_R, BONES }

## In rest the fingers of the left hand point along the first and its thumb lies towards the second; the right one is
## the mirror of it.
const FINGERS := Vector3(-0.0114, -0.0157, -0.0271)
const THUMB := Vector3(0.0258, 0.0286, -0.0556)
## From the wrist to the middle of a closed hand, along the fingers.
const PALM := 0.085

## Turn of every bone relative to the one it hangs on.
var turns: Array[Quaternion] = []
## Where the pelvis is.
var hips := Vector3.ZERO
## After settle(): turn and place of every bone seen from between the feet.
var over: Array[Quaternion] = []
var at := PackedVector3Array()

var _parents: PackedInt32Array
var _offsets: PackedVector3Array


func _init(cast: CivCast) -> void:
	_parents = cast.bone_parents
	_offsets = cast.bone_offsets
	turns.resize(BONES)
	over.resize(BONES)
	at.resize(BONES)


func read(clip: Animation, time: float) -> void:
	for b in BONES:
		turns[b] = clip.rotation_track_interpolate(b, time)
	hips = clip.position_track_interpolate(BONES, time)


func copy(from: CivPose) -> void:
	for b in BONES:
		turns[b] = from.turns[b]
	hips = from.hips


## Go over to another pose by share 0 .. 1.
func lean_to(other: CivPose, share: float) -> void:
	for b in BONES:
		turns[b] = turns[b].slerp(other.turns[b], share)
	hips = hips.lerp(other.hips, share)


## The same for chest, head and arms only, whatever the legs do.
func lean_above(other: CivPose, share: float) -> void:
	turns[SPINE_1] = turns[SPINE_1].slerp(other.turns[SPINE_1], share * 0.4)
	turns[SPINE_2] = turns[SPINE_2].slerp(other.turns[SPINE_2], share * 0.8)
	for b in range(SPINE_3, THIGH_L):
		turns[b] = turns[b].slerp(other.turns[b], share)


## Work out where every bone is.
func settle() -> void:
	over[PELVIS] = turns[PELVIS]
	at[PELVIS] = hips
	for b in range(1, BONES):
		var p := _parents[b]
		var turn := over[p]
		over[b] = turn * turns[b]
		at[b] = at[p] + turn * _offsets[b]


func show_on(skeleton: Skeleton3D) -> void:
	for b in BONES:
		skeleton.set_bone_pose_rotation(b, turns[b])
	skeleton.set_bone_pose_position(PELVIS, hips)


# -- leading -------------------------------------------------------------------------------------
# All of this needs settle() before it, and leaves the bones it moved settled.

## Turn a bone, and all it carries, round an axis of the figure. Settle again afterwards.
func turn_bone(bone: int, axis: Vector3, angle: float) -> void:
	var above := over[_parents[bone]] if bone > PELVIS else Quaternion.IDENTITY
	turns[bone] = above.inverse() * Quaternion(axis, angle) * above * turns[bone]


## Turn neck and head by an angle to the left and upwards.
func look(turn: float, lift: float) -> void:
	for part: Vector2 in [Vector2(NECK, 0.4), Vector2(HEAD, 0.6)]:
		var bone := int(part.x)
		var above := over[_parents[bone]]
		var now := Quaternion(Vector3.UP, turn * part.y) * above * turns[bone]
		now = Quaternion((now * Vector3.RIGHT).normalized(), lift * part.y) * now
		turns[bone] = (above.inverse() * now).normalized()
		over[bone] = now
		if bone == NECK:
			at[HEAD] = at[NECK] + now * _offsets[HEAD]


## Put an ankle somewhere; the knee stays in the plane it is in, the sole turns to `sole`.
func lead_leg(side: int, ankle: Vector3, sole: Quaternion) -> void:
	var thigh := THIGH_L if side < 0 else THIGH_R
	var calf := thigh + 1
	var foot := thigh + 2
	var hip := at[thigh]
	var upper := _offsets[calf].length()
	var lower := _offsets[foot].length()
	var way := ankle - hip
	var far := clampf(way.length(), absf(upper - lower) + 0.05, (upper + lower) * 0.998)
	way = way.normalized()
	var pole := at[calf] - hip
	var out := pole - way * pole.dot(way)
	out = out.normalized() if out.length_squared() > 0.0001 else Vector3.FORWARD
	var share := clampf((upper * upper + far * far - lower * lower) / (2.0 * upper * far), -1.0, 1.0)
	var first := way * share + out * sqrt(1.0 - share * share)
	var second := (way * far - first * upper).normalized()
	var new_thigh := Quaternion(pole.normalized(), first) * over[thigh]
	var calf_now := new_thigh * turns[calf]
	var new_calf := Quaternion((calf_now * _offsets[foot]).normalized(), second) * calf_now
	turns[thigh] = (over[PELVIS].inverse() * new_thigh).normalized()
	turns[calf] = (new_thigh.inverse() * new_calf).normalized()
	turns[foot] = (new_calf.inverse() * sole).normalized()
	over[thigh] = new_thigh
	over[calf] = new_calf
	over[foot] = sole
	at[calf] = hip + new_thigh * _offsets[calf]
	at[foot] = at[calf] + new_calf * _offsets[foot]


## Bring a hand to a place by share 0 .. 1: `to` is where get_hand() shall be, `elbow` where the elbow points.
func lead_arm(side: int, to: Transform3D, elbow: Vector3, share: float) -> void:
	var upper := UPPER_ARM_L if side < 0 else UPPER_ARM_R
	var fore := upper + 1
	var hand := upper + 2
	var a := _offsets[fore]
	var b := _offsets[hand]
	var la := a.length()
	var lb := b.length()
	var along := -to.basis.z.normalized()
	var wrist := to.origin - along * PALM
	var way := wrist - at[upper]
	var far := clampf(way.length(), absf(la - lb) + 0.05, (la + lb) * 0.992)
	way = way.normalized()
	var out := (elbow - way * elbow.dot(way)).normalized()
	var part := clampf((la * la + far * far - lb * lb) / (2.0 * la * far), -1.0, 1.0)
	var first := way * part + out * sqrt(1.0 - part * part)
	var second := (way * far - first * la).normalized()
	var hinge := first.cross(second)
	if hinge.length_squared() < 0.0025:
		hinge = (-out).cross(way)
	var rest_hinge := a.cross(b)
	var new_upper := _square(first, hinge) * _square(a, rest_hinge).transposed()
	var new_fore := _square(second, hinge) * _square(b, rest_hinge).transposed()
	var new_hand := _square(along, to.basis.y) * _square(_mirror(FINGERS, side), _mirror(THUMB, side)).transposed()
	# The forearm shares the twist of the wrist, or the sleeve would wring.
	var axis := b / lb
	var rest := (new_fore.transposed() * new_hand).get_rotation_quaternion()
	var twist := 2.0 * atan2(Vector3(rest.x, rest.y, rest.z).dot(axis), rest.w)
	new_fore = new_fore * Basis(axis, wrapf(twist, -PI, PI) * 0.5)
	var above := over[_parents[upper]]
	var turn_upper := above.inverse() * new_upper.get_rotation_quaternion()
	var turn_fore := (new_upper.transposed() * new_fore).get_rotation_quaternion()
	var turn_hand := (new_fore.transposed() * new_hand).get_rotation_quaternion()
	turns[upper] = turns[upper].slerp(turn_upper, share)
	turns[fore] = turns[fore].slerp(turn_fore, share)
	turns[hand] = turns[hand].slerp(turn_hand, share)
	for bone: int in [upper, fore, hand]:
		var p := _parents[bone]
		over[bone] = over[p] * turns[bone]
		at[bone] = at[p] + over[p] * _offsets[bone]


## The middle of the palm: -Z along the fingers, +Y to the side of the thumb.
func get_hand(side: int) -> Transform3D:
	var hand := HAND_L if side < 0 else HAND_R
	var fingers := (over[hand] * _mirror(FINGERS, side)).normalized()
	var thumb := over[hand] * _mirror(THUMB, side)
	return Transform3D(Basis.looking_at(fingers, thumb), at[hand] + fingers * PALM)


static func _mirror(way: Vector3, side: int) -> Vector3:
	return way if side < 0 else Vector3(-way.x, way.y, way.z)


## Columns: along, across made square to it, and what stands on both.
static func _square(along: Vector3, across: Vector3) -> Basis:
	var x := along.normalized()
	var y := (across - x * across.dot(x)).normalized()
	return Basis(x, y, x.cross(y))
