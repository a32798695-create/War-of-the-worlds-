class_name CivAvatar
extends AnimatableBody3D
## A person close to the camera: skeleton, fine meshes, a face that blinks and looks, a body to bump into.
## Which person it is and what that person does comes from the crowd; an avatar only shows it better.

const BLEND := 0.35
## How far the fingers and the index finger close: at rest, closed, pointing, flat. Zero is a hand that hangs loosely,
## less than zero stretches the fingers.
const HANDS: Array[Vector2] = [Vector2(0.06, 0.04), Vector2(0.95, 0.95), Vector2(1.0, -0.4), Vector2(-0.35, -0.3)]

var person := -1
var level := 1

var _cast: CivCast
var _skeleton: Skeleton3D
var _body := MeshInstance3D.new()
var _head := MeshInstance3D.new()
var _hair := MeshInstance3D.new()
var _shade_body := MeshInstance3D.new()
var _shade_head := MeshInstance3D.new()
var _tree := AnimationTree.new()
var _clip_a := AnimationNodeAnimation.new()
var _clip_b := AnimationNodeAnimation.new()
var _look := CivLook.new()
var _clips := Vector2i(-1, -1)
var _blink := 1.0
var _glance := Vector2.ZERO
var _glance_left := 0.0
var _hands := HANDS[0]
var _yaw := 0.0
## Metres beside the way, to let somebody pass.
var _aside := Vector2.ZERO
var _shape := CollisionShape3D.new()
var _dim := 0.0


func setup(cast: CivCast, skin: Skin, body_material: Material, head_material: Material, hair_material: Material) -> void:
	_cast = cast
	collision_layer = 8
	collision_mask = 0
	sync_to_physics = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.72
	_shape.shape = capsule
	_shape.position.y = 0.86
	_shape.disabled = true
	add_child(_shape)
	_skeleton = cast.make_skeleton()
	_skeleton.name = "Skeleton3D"
	add_child(_skeleton)
	for part: MeshInstance3D in [_body, _head, _hair, _shade_body, _shade_head]:
		_skeleton.add_child(part)
		part.skin = skin
		part.skeleton = NodePath("..")
		part.layers = 2
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = body_material
	_head.material_override = head_material
	_hair.material_override = hair_material
	for part: MeshInstance3D in [_shade_body, _shade_head]:
		part.material_override = null
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_look.add_to_group(&"civ_look")
	_skeleton.add_child(_look)
	_make_tree()
	visible = false


## Two clips with their own clocks and a cross-fade, exactly what the crowd's shader does.
func _make_tree() -> void:
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"clip_a", _clip_a)
	root.add_node(&"clip_b", _clip_b)
	root.add_node(&"seek_a", AnimationNodeTimeSeek.new())
	root.add_node(&"seek_b", AnimationNodeTimeSeek.new())
	root.add_node(&"mix", AnimationNodeBlend2.new())
	root.connect_node(&"seek_a", 0, &"clip_a")
	root.connect_node(&"seek_b", 0, &"clip_b")
	root.connect_node(&"mix", 0, &"seek_a")
	root.connect_node(&"mix", 1, &"seek_b")
	root.connect_node(&"output", 0, &"mix")
	_clip_a.animation = _cast.clip_names[0]
	_clip_b.animation = _cast.clip_names[0]
	add_child(_tree)
	_tree.add_animation_library(&"", _cast.library)
	_tree.tree_root = root
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


func show_person(i: int, looks: CrowdLooks, crowd: CrowdFear, aside: Vector2) -> void:
	person = i
	_aside = aside
	_clips = Vector2i(-1, -1)
	_yaw = crowd.yaw_of(i)
	var size := Vector3(looks.width[i], looks.height[i], 0.5 * (looks.width[i] + looks.height[i]))
	_skeleton.scale = size
	_set_meshes(looks)
	for part: MeshInstance3D in [_body, _head, _hair]:
		part.set_instance_shader_parameter(&"civ_person", float(i))
	_hold(HANDS[0])
	visible = true
	_shape.disabled = false


func _set_meshes(looks: CrowdLooks) -> void:
	var b := looks.body[person]
	var h := looks.head[person]
	_body.mesh = _cast.body_meshes[b * CivCast.LEVELS + level]
	_head.mesh = _cast.head_meshes[h * CivCast.LEVELS + level]
	_hair.mesh = _cast.hair_meshes[h * CivCast.LEVELS + level]
	_shade_body.mesh = _cast.body_shades[b]
	_shade_head.mesh = _cast.head_shades[h]


func set_level(next: int, looks: CrowdLooks) -> void:
	if next != level:
		level = next
		if person >= 0:
			_set_meshes(looks)


func leave() -> void:
	person = -1
	visible = false
	_shape.disabled = true


## beside: where the person is to be beside the way, metres.
func update(delta: float, crowd: CrowdFear, eye: Vector3, beside: Vector2) -> void:
	var k := person * CrowdState.REC
	var record := crowd.record
	var before := _aside
	_aside = _aside.move_toward(beside, CrowdAside.PACE * delta)
	var yaw := crowd.yaw_of(person)
	if _aside != before:
		# Nobody walks sideways: they turn a little where they go.
		var way := Vector2(-sin(yaw), -cos(yaw)) * maxf(crowd.speed_of(person), 1.0)
		var turned := way + (_aside - before) / maxf(delta, 0.001)
		yaw -= way.angle_to(turned) * 0.8
	_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-9.0 * delta))
	var at := crowd.where(person) + Vector3(_aside.x, 0.0, _aside.y)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), at)
	var pair := int(record[k + CrowdState.CLIPS])
	@warning_ignore("integer_division")
	var clips := Vector2i(pair % CrowdState.CLIP_STRIDE, pair / CrowdState.CLIP_STRIDE)
	if clips != _clips:
		_clips = clips
		_clip_a.animation = _cast.clip_names[clips.x]
		_clip_b.animation = _cast.clip_names[clips.y]
	var now := crowd.now
	var mix := smoothstep(0.0, 1.0, (now - record[k + CrowdState.BLEND]) / BLEND)
	_tree.set(&"parameters/seek_b/seek_request", fposmod(record[k + CrowdState.OFF_B] + now * record[k + CrowdState.RATE_B], 1.0) * _length(clips.y))
	_tree.set(&"parameters/seek_a/seek_request", fposmod(record[k + CrowdState.OFF_A] + now * record[k + CrowdState.RATE_A], 1.0) * _length(clips.x))
	_tree.set(&"parameters/mix/blend_amount", mix)
	_tree.advance(0.0)
	var hands := HANDS[_cast.clip_hands[clips.y]]
	if not _hands.is_equal_approx(hands):
		_hold(_hands.move_toward(hands, delta * 3.0))
	if absf(record[k + CrowdState.DIM] - _dim) > 0.01:
		_dim = record[k + CrowdState.DIM]
		for part: MeshInstance3D in [_body, _head, _hair]:
			part.set_instance_shader_parameter(&"civ_dim", _dim)
	_live(delta, at, eye, crowd)


func _hold(hands: Vector2) -> void:
	_hands = hands
	_body.set_instance_shader_parameter(&"civ_face", Vector4(0.0, 0.0, 0.0, hands.x))
	_body.set_instance_shader_parameter(&"civ_gaze", Vector4(0.0, 0.0, hands.y, 0.0))


func _length(clip: int) -> float:
	return 1.0 if _cast.clip_table[clip].w > 0.0 else _cast.clip_table[clip].z


## Blinks, small glances, and a look at the player who comes near.
func _live(delta: float, at: Vector3, eye: Vector3, crowd: CrowdFear) -> void:
	_glance_left -= delta
	var to := eye - (at + Vector3(0.0, 1.6, 0.0))
	var near := to.length()
	if _glance_left <= 0.0:
		_glance_left = randf_range(0.7, 3.2)
		_glance = Vector2(randf_range(-0.35, 0.35), randf_range(-0.12, 0.1))
	var want := _glance
	if near < 5.0:
		var turn := angle_difference(_yaw, atan2(-to.x, -to.z))
		if absf(turn) < 1.4:
			want = Vector2(turn, atan2(to.y, Vector2(to.x, to.z).length()))
	_look.want = want
	_blink -= delta
	if _blink < -0.16:
		_blink = randf_range(1.6, 5.0)
	var lids := 1.0 - absf(_blink + 0.08) / 0.08 if _blink < 0.0 else 0.0
	if level > 0 and near > 8.0:
		return
	var talks := crowd.clip_talk.has(_clips.y)
	var mouth := (0.5 + 0.5 * sin(crowd.now * 17.0 + person)) * (0.5 + 0.5 * sin(crowd.now * 5.3 + person * 2.0)) * 0.55 if talks else 0.0
	_head.set_instance_shader_parameter(&"civ_face", Vector4(clampf(lids, 0.0, 1.0), mouth + crowd.fear[person] * 0.3, crowd.fear[person], 0.0))
	_head.set_instance_shader_parameter(&"civ_gaze", Vector4(-_glance.x * 0.9, _glance.y, 0.0, 0.0))
