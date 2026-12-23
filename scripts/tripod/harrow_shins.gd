class_name HarrowShins
extends RefCounted
## The lower legs as solid things while a machine is close enough to touch.
##
## Only legs that stand are solid. A foot in the air is no obstacle, and after it
## has come down it turns solid as soon as the player is out of its way: whoever
## it lands beside is thrown aside, not crushed.

const NEAR := 120.0
## Physics layer 5, the machines.
const LAYER := 1 << 4
## The blades reach this far from the ankle.
const FOOT_RADIUS := 4.1
const SHIN_LENGTH := 16.0

var _machine: Harrow
var _feet: Array[AnimatableBody3D] = []
var _shins: Array[AnimatableBody3D] = []


func _init(machine: Harrow) -> void:
	_machine = machine
	machine.walk.foot_landed.connect(_on_foot_landed)


## Call once per simulation step, after the walk.
func advance() -> void:
	var near := _machine.tier == Harrow.Tier.NEAR and Game.get_focus_position().distance_to(_machine.global_position) < NEAR
	if not near:
		if not _feet.is_empty():
			_remove()
		return
	if _feet.is_empty():
		_build()
	for i in HarrowRig.LEGS:
		var step := _machine.walk.steps[i]
		var foot := _feet[i]
		var ankle := step.foot.origin
		var was := foot.collision_layer != 0
		var solid := step.state != HarrowStep.State.SWINGING and (was or _distance_to_player(ankle) > FOOT_RADIUS + 0.6)
		if solid != was:
			foot.collision_layer = LAYER if solid else 0
			_shins[i].collision_layer = foot.collision_layer
		if solid:
			# A planted foot stays where it is, except when a saved game moves the machine.
			if not was or foot.global_position.distance_squared_to(ankle) > 0.0001:
				foot.global_transform = step.foot
			var up := (_machine.rig.knee[i] - ankle).normalized()
			var side := up.cross(Vector3.BACK if absf(up.z) < 0.7 else Vector3.RIGHT).normalized()
			_shins[i].global_transform = Transform3D(Basis(side, up, side.cross(up)), ankle + up * (SHIN_LENGTH * 0.5 + 0.6))


static func _distance_to_player(at: Vector3) -> float:
	var player := Game.player
	if player == null:
		return INF
	var off := player.global_position - at
	return INF if absf(off.y) > 7.0 else Vector2(off.x, off.z).length()


func _on_foot_landed(leg: int, strength: float) -> void:
	var ankle := _machine.walk.steps[leg].foot.origin
	if _distance_to_player(ankle) > FOOT_RADIUS + 2.0:
		return
	var player := Game.player
	var away := ((player.global_position - ankle) * Vector3(1.0, 0.0, 1.0)).normalized()
	if away == Vector3.ZERO:
		away = _machine.walk.steps[leg].foot.basis.x
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity += (away * 8.0 + Vector3.UP * 3.2) * strength
	if player.has_method(&"expose"):
		player.call(&"expose", 0.35 * strength, _machine)


func _build() -> void:
	for i in HarrowRig.LEGS:
		var foot := _body("Foot%d" % i)
		var hub := CylinderShape3D.new()
		hub.radius = 1.5
		hub.height = 3.4
		_add_shape(foot, hub, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.9, 0.0)))
		for b in 3:
			var blade := BoxShape3D.new()
			blade.size = Vector3(3.0, 2.4, 1.2)
			var turned := Basis(Vector3.UP, TAU / 3.0 * b)
			_add_shape(foot, blade, Transform3D(turned, turned.x * 2.6 + Vector3(0.0, -1.5, 0.0)))
		_feet.append(foot)
		var shin := _body("Shin%d" % i)
		var tube := CapsuleShape3D.new()
		tube.radius = 1.1
		tube.height = SHIN_LENGTH
		_add_shape(shin, tube, Transform3D.IDENTITY)
		_shins.append(shin)


func _body(title: String) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = title
	body.sync_to_physics = false
	body.collision_layer = 0
	body.collision_mask = 0
	body.top_level = true
	_machine.add_child(body)
	return body


static func _add_shape(body: AnimatableBody3D, shape: Shape3D, at: Transform3D) -> void:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.transform = at
	body.add_child(holder)


func _remove() -> void:
	for body: AnimatableBody3D in _feet + _shins:
		body.queue_free()
	_feet.clear()
	_shins.clear()
