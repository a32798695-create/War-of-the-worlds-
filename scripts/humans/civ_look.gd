class_name CivLook
extends SkeletonModifier3D
## Turns neck and head towards what a person looks at, on top of the running clip.

const MOST_TURN := 1.15
const MOST_LIFT := 0.85

## Where to look, relative to the body: turn to the left and lift, radians.
var want := Vector2.ZERO
## How fast the head follows, per second.
var quickness := 5.0

var _now := Vector2.ZERO
var _neck := -1
var _head := -1


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _head < 0:
		_neck = skeleton.find_bone("neck_01")
		_head = skeleton.find_bone("head")
	var aim := Vector2(clampf(want.x, -MOST_TURN, MOST_TURN), clampf(want.y, -MOST_LIFT, MOST_LIFT))
	_now = _now.lerp(aim, 1.0 - exp(-quickness * delta))
	if _now.length_squared() < 0.0002:
		return
	_add(skeleton, _neck, 0.4)
	_add(skeleton, _head, 0.6)


func _add(skeleton: Skeleton3D, bone: int, share: float) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var turn := Basis(Vector3.UP, _now.x * share) * pose.basis
	pose.basis = Basis(turn.x.normalized(), _now.y * share) * turn
	skeleton.set_bone_global_pose(bone, pose)
