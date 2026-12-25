class_name CivFigure
extends PersonFigure
## One dressed person with a clock of its own (contract: PersonFigure): the player seen from outside, somebody at the
## wheel of a car. Made of the same parts as the people close to the camera.
##
## Clips are laid over each other here instead of in an AnimationTree, so that gaze, hands and feet can be led to
## places in the world afterwards. That is little work for one person; whoever is not lively does none at all.

## Gaits forwards, slowest first, and the speed from which on each is used (metres per second).
const GAITS: Array[StringName] = [&"stroll", &"walk", &"walk_brisk", &"jog", &"sprint"]
const FROM_SPEED: Array[float] = [0.0, 1.27, 1.60, 2.30, 3.85]
const STILL := 0.12
## The camera looks at the player from two metres: a face, but no pores.
const TURN_MOST := 1.15
const LIFT_MOST := 0.85
## The ground under a foot may lie so far above or below the figure. Beyond that it stands on something else.
const STEP_MOST := 0.48
const ANKLE := 0.085

## The movement being made, or being gone over to.
var movement: StringName = &""

var _wardrobe: CivWardrobe
var _skeleton: Skeleton3D
var _body := MeshInstance3D.new()
var _head := MeshInstance3D.new()
var _hair := MeshInstance3D.new()
var _shades: Array[MeshInstance3D] = []
var _row := 0
var _size := 1.0
var _lively := true
var _shown := true
var _headless := false
var _dim := 0.0

var _new: Layer
var _old: Layer
var _top: Layer
## What the clips say, and what is shown.
var _base: CivPose
var _pose: CivPose
var _share := 1.0
var _blend := 0.25
var _held := false
var _gait := -1
var _top_left := 0.0
var _top_blend := 0.15

var _look_want := Vector2.ZERO
var _look := Vector2.ZERO
var _chest_want := 0.0
var _chest := 0.0
var _floor := Callable()
var _rise := Vector2.ZERO
var _hand_to: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _hand_share := PackedFloat32Array([0.0, 0.0])
var _hands := CivAvatar.HANDS[0]
var _blink := 2.0
var _glance := Vector2.ZERO
var _glance_left := 0.0


## A clip on its way.
class Layer:
	var clip: CivClip
	## Share of the round 0 .. 1, and rounds per second.
	var phase := 0.0
	var pace := 0.0
	var pose: CivPose
	## True: the pose stays as it was when something else began.
	var frozen := false

	func _init(cast: CivCast) -> void:
		pose = CivPose.new(cast)

	func advance(delta: float) -> void:
		phase += pace * delta
		phase = fposmod(phase, 1.0) if clip and clip.loops else clampf(phase, 0.0, 1.0)

	func read() -> void:
		if not frozen and clip:
			pose.read(clip.animation, phase * clip.animation.length)


func setup(wardrobe: CivWardrobe, row: int, layer: int) -> void:
	_wardrobe = wardrobe
	_row = row
	var cast := wardrobe.cast
	_new = Layer.new(cast)
	_old = Layer.new(cast)
	_top = Layer.new(cast)
	_base = CivPose.new(cast)
	_pose = CivPose.new(cast)
	_skeleton = cast.make_skeleton()
	_skeleton.name = "Skeleton3D"
	add_child(_skeleton)
	# At the wheel everybody has the size the seat is made for.
	_size = 1.03 if layer == CivWardrobe.LAYER_PLAYER else 1.0
	_skeleton.scale = Vector3.ONE * _size
	var shade_body := MeshInstance3D.new()
	var shade_head := MeshInstance3D.new()
	_shades = [shade_body, shade_head]
	for part: MeshInstance3D in [_body, _head, _hair, shade_body, shade_head]:
		_skeleton.add_child(part)
		part.skin = wardrobe.skin
		part.skeleton = NodePath("..")
		part.layers = layer
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.material_override = wardrobe.body_material
	_head.material_override = wardrobe.head_material
	_hair.material_override = wardrobe.hair_material
	for part: MeshInstance3D in [_body, _head, _hair]:
		part.set_instance_shader_parameter(&"civ_person", float(row))
	for part in _shades:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade_body.mesh = cast.body_shades[wardrobe.looks.body[row]]
	shade_head.mesh = cast.head_shades[wardrobe.looks.head[row]]
	_dress()
	_new.clip = wardrobe.clips[&"stand"]
	_new.pace = 1.0 / _new.clip.seconds
	movement = &"stand"
	_show(0.0)


func _dress() -> void:
	var cast := _wardrobe.cast
	var level := 0 if _lively else 1
	_body.mesh = cast.body_meshes[_wardrobe.looks.body[_row] * CivCast.LEVELS + level]
	_head.mesh = cast.head_meshes[_wardrobe.looks.head[_row] * CivCast.LEVELS + level]
	_hair.mesh = cast.hair_meshes[_wardrobe.looks.head[_row] * CivCast.LEVELS + level]


# -- what it does ----------------------------------------------------------------------------------

func play(clip: StringName, blend := 0.25, rate := 1.0, begin := -1.0) -> void:
	var next: CivClip = _wardrobe.clips.get(clip)
	if next == null:
		return
	_gait = -1
	if _new.clip != next or _held or begin >= 0.0:
		_change(next, blend)
		_new.phase = begin if begin >= 0.0 else (randf() if next.loops else 0.0)
	_held = false
	_new.pace = rate / next.seconds
	_rest(blend)


func hold(clip: StringName, share: float, blend := 0.25) -> void:
	var next: CivClip = _wardrobe.clips.get(clip)
	if next == null:
		return
	_gait = -1
	var moved := absf(_new.phase - share) > 0.01
	if _new.clip != next or not _held:
		_change(next, blend)
		moved = true
	_held = true
	_new.pace = 0.0
	_new.phase = clampf(share, 0.0, 1.0)
	if moved:
		_rest(blend)


func walk(speed: float) -> void:
	if absf(speed) < STILL:
		if movement != &"stand":
			play(&"stand", 0.28)
		return
	var gait := _pick_gait(speed)
	var next: CivClip = _wardrobe.clips[&"step_back" if gait < 0 else GAITS[gait]]
	if _new.clip != next or _held:
		# Feet that are walking already go on where they are.
		var phase := _new.phase if _new.clip.way != 0.0 and not _held else 0.0
		_change(next, 0.24)
		_new.phase = phase
	_held = false
	_gait = gait
	var pace := _pace_for(speed, next.way)
	if _share < 1.0 and not _old.frozen and _old.clip.way != 0.0:
		pace = _pace_for(speed, lerpf(absf(_old.clip.way), absf(next.way), smoothstep(0.0, 1.0, _share)))
		_old.pace = pace
		_old.phase = _new.phase
	_new.pace = pace
	_rest(0.0)


## Rounds per second in which the feet keep up with the ground.
func _pace_for(speed: float, way: float) -> float:
	return clampf(absf(speed) / maxf(absf(way) * _size, 0.1), 0.35, 2.2)


func _pick_gait(speed: float) -> int:
	if speed < 0.0:
		return -1
	var gait := 0
	for i in range(1, GAITS.size()):
		# Changing down needs a little more than changing up, or the feet would dither between two gaits.
		if speed > FROM_SPEED[i] * (0.92 if _gait >= i else 1.0):
			gait = i
	return gait


func gesture(clip: StringName, blend := 0.15) -> void:
	var next: CivClip = _wardrobe.clips.get(clip)
	if next == null or not _lively:
		return
	_top.clip = next
	_top.phase = 0.0
	_top.pace = 1.0 / next.seconds
	_top_left = next.seconds
	_top_blend = blend


func look(turn: float, lift: float) -> void:
	_look_want = Vector2(clampf(turn, -TURN_MOST, TURN_MOST), clampf(lift, -LIFT_MOST, LIFT_MOST))


func turn_chest(turn: float) -> void:
	_chest_want = turn


func set_dim(share: float) -> void:
	if absf(share - _dim) < 0.01:
		return
	_dim = share
	for part: MeshInstance3D in [_body, _head, _hair]:
		part.set_instance_shader_parameter(&"civ_dim", share)


func stand_on(floor: Callable) -> void:
	_floor = floor


func lead_hand(side: int, to: Transform3D, share: float) -> void:
	var k := 0 if side < 0 else 1
	_hand_to[k] = to
	_hand_share[k] = share


func set_lively(on: bool) -> void:
	if on == _lively:
		return
	_lively = on
	set_process(on)
	_dress()
	_shade(_shown and on)
	_rest(0.0)


func set_shown(on: bool, headless := false) -> void:
	if on == _shown and headless == _headless:
		return
	_shown = on
	_headless = headless
	_body.visible = on
	_head.visible = on and not headless
	_hair.visible = on and not headless


func _shade(on: bool) -> void:
	for part in _shades:
		part.visible = on


func carry(was: Transform3D) -> void:
	if _share >= 1.0:
		return
	var way := global_transform.affine_inverse() * was
	_old.pose.copy(_base)
	_old.frozen = true
	_old.pose.hips = way * _old.pose.hips
	_old.pose.turns[CivPose.PELVIS] = way.basis.get_rotation_quaternion() * _old.pose.turns[CivPose.PELVIS]


func get_hand(side: int) -> Transform3D:
	return _skeleton.global_transform * _pose.get_hand(side)


func get_eyes() -> Vector3:
	return _skeleton.global_transform * (_pose.at[CivPose.HEAD] + _pose.over[CivPose.HEAD] * Vector3(0.0, 0.06, -0.09))


# -- picture by picture ------------------------------------------------------------------------------

func _change(next: CivClip, blend: float) -> void:
	if _share < 1.0:
		# Something new begins while the last change is still going on: it starts from what can be seen.
		_old.pose.copy(_base)
		_old.frozen = true
	else:
		var was := _old
		_old = _new
		_new = was
		# It may still hold the pose of an earlier hurried change.
		_new.frozen = false
	_new.clip = next
	_new.phase = 0.0
	_share = 0.0 if blend > 0.0 else 1.0
	_blend = maxf(blend, 0.001)
	movement = next.name


## Somebody who holds still changes at once.
func _rest(_blend_seconds: float) -> void:
	if not _lively:
		_share = 1.0
		_show(0.0)


func _process(delta: float) -> void:
	_new.advance(delta)
	if _share < 1.0:
		_old.advance(delta)
		_share = minf(_share + delta / _blend, 1.0)
	if _top_left > 0.0:
		_top.advance(delta)
		_top_left -= delta
	_show(delta)
	_live(delta)


func _show(delta: float) -> void:
	_new.read()
	_base.copy(_new.pose)
	if _share < 1.0:
		_old.read()
		_base.lean_to(_old.pose, 1.0 - smoothstep(0.0, 1.0, _share))
	_pose.copy(_base)
	if _top_left > 0.0:
		_top.read()
		var gone := _top.clip.seconds - _top_left
		_pose.lean_above(_top.pose, smoothstep(0.0, _top_blend, gone) * smoothstep(0.0, 0.25, _top_left))
	_chest = lerpf(_chest, _chest_want, 1.0 - exp(-delta * 9.0))
	if absf(_chest) > 0.005:
		var part := Quaternion(Vector3.UP, _chest / 3.0)
		for bone: int in [CivPose.SPINE_1, CivPose.SPINE_2, CivPose.SPINE_3]:
			_pose.turns[bone] = part * _pose.turns[bone]
	_pose.settle()
	if _lively:
		_put_feet(delta)
		_look = _look.lerp(_look_want, 1.0 - exp(-delta * 7.0))
		if _look.length_squared() > 0.0002:
			_pose.look(_look.x, _look.y)
		for k in 2:
			if _hand_share[k] > 0.001:
				var side := -1 if k == 0 else 1
				_pose.lead_arm(side, _skeleton.global_transform.affine_inverse() * _hand_to[k], Vector3(0.45 * side, -1.0, 0.35), _hand_share[k])
	_pose.show_on(_skeleton)
	var grip := CivAvatar.HANDS[1] if _hand_share[1] > 0.5 else CivAvatar.HANDS[_top.clip.hands if _top_left > 0.25 else _new.clip.hands]
	if not _hands.is_equal_approx(grip):
		_hands = _hands.move_toward(grip, delta * 4.0) if _lively else grip
		_body.set_instance_shader_parameter(&"civ_face", Vector4(0.0, 0.0, 0.0, _hands.x))
		_body.set_instance_shader_parameter(&"civ_gaze", Vector4(0.0, 0.0, _hands.y, 0.0))


## Both soles find the ground where they are, and the hips come down as far as the lower one needs.
func _put_feet(delta: float) -> void:
	var ease := 1.0 - exp(-delta * 18.0) if delta > 0.0 else 1.0
	if not _floor.is_valid():
		_rise = _rise.lerp(Vector2.ZERO, ease)
		if _rise.length_squared() < 0.000004:
			return
	var base := _skeleton.global_transform
	var level := global_position.y
	var tip := Vector2.ZERO
	if _floor.is_valid():
		for k in 2:
			var foot := CivPose.FOOT_L if k == 0 else CivPose.FOOT_R
			var place := base * _pose.at[foot]
			var toes := base.basis * (_pose.over[foot] * Vector3(0.0, 0.0, -0.17))
			toes.y = 0.0
			var here := float(_floor.call(place)) - level
			var there := float(_floor.call(place + toes)) - level
			if absf(here) > STEP_MOST:
				here = 0.0
				there = 0.0
			# Over an edge the sole stays level.
			tip[k] = atan2(there - here, 0.17) if absf(there - here) < 0.09 else 0.0
			_rise[k] = lerpf(_rise[k], here, ease)
	var drop := minf(minf(_rise.x, _rise.y), 0.0) / _size
	var ankles := [_pose.at[CivPose.FOOT_L], _pose.at[CivPose.FOOT_R]]
	if drop < -0.001:
		_pose.hips.y += drop
		for b in CivPose.BONES:
			_pose.at[b].y += drop
	for k in 2:
		var foot := CivPose.FOOT_L if k == 0 else CivPose.FOOT_R
		var ankle: Vector3 = ankles[k]
		# A foot in the air follows the slope only as far as it is near it.
		var near := 1.0 - smoothstep(0.04, 0.30, ankle.y - ANKLE)
		var sole := _pose.over[foot]
		if absf(tip[k]) > 0.01:
			var across := sole * Vector3.RIGHT
			across.y = 0.0
			sole = Quaternion(across.normalized(), tip[k] * near) * sole
		_pose.lead_leg(-1 if k == 0 else 1, ankle + Vector3.UP * (_rise[k] / _size), sole)


## Blinks and small glances.
func _live(delta: float) -> void:
	if not _shown or _headless:
		return
	_blink -= delta
	if _blink < -0.16:
		_blink = randf_range(1.6, 5.0)
	_glance_left -= delta
	if _glance_left <= 0.0:
		_glance_left = randf_range(0.7, 3.2)
		_glance = Vector2(randf_range(-0.35, 0.35), randf_range(-0.12, 0.1))
		_head.set_instance_shader_parameter(&"civ_gaze", Vector4(-_glance.x * 0.9, _glance.y, 0.0, 0.0))
	var lids := 1.0 - absf(_blink + 0.08) / 0.08 if _blink < 0.0 else 0.0
	_head.set_instance_shader_parameter(&"civ_face", Vector4(clampf(lids, 0.0, 1.0), 0.0, 0.0, 0.0))
