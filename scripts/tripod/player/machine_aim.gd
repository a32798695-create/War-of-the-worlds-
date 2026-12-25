class_name MachineAim
extends RefCounted
## Where the middle of the picture meets the valley: ground, water, or the wall of a house. And
## whether the ray of the machine gets there.
##
## Everything is worked out from the heights and boxes the world knows, without the physics: the
## valley near a target two hundred metres away need not be there as bodies.

## As far as the gaze is followed, metres.
const FAR := 760.0
## Seconds between two looks for walls in the way.
const SIGHT_EVERY := 0.1

## The point looked at.
var point := Vector3.ZERO
## The gaze ends in the sky or too far away to matter.
var in_the_sky := false
## The ray gets there: far enough from the feet, near enough, nothing in between.
var in_reach := false
## Where a ray at this point would really end: at the edge of its range, or at the house in its way.
var ends := Vector3.ZERO
## The point is near enough, but something stands in the way.
var hindered := false

var _share := 1.0
var _ray_share := 1.0
var _due := 0.0


## Look from a point along a unit vector.
func look(from: Vector3, way: Vector3, machine: Harrow, dt: float) -> void:
	var ground := _ground(from, way)
	_due -= dt
	var looks := _due <= 0.0
	if looks:
		_due = SIGHT_EVERY
		_share = _clear_share(from, ground)
	point = ground if _share >= 1.0 else from.lerp(ground, _share)
	if machine == null:
		return
	var to := within_range(machine, point)
	var tip := machine.rig.emitter_tip
	if looks:
		# A point on a wall counts as reached, so it is asked about a step before it.
		_ray_share = _clear_share(tip, to.move_toward(tip, 1.5))
	var near := to == point
	hindered = near and _ray_share < 1.0
	ends = tip.lerp(to, _ray_share) if _ray_share < 1.0 else to
	in_reach = near and not hindered and not in_the_sky


## The nearest point to `at` that is neither too close to the feet nor too far away.
static func within_range(machine: Harrow, at: Vector3) -> Vector3:
	var own := Vector3(machine.walk.body.x, at.y, machine.walk.body.y)
	var off := at - own
	off.y = 0.0
	var far := off.length()
	if far < 0.1:
		off = Vector3(-sin(machine.walk.face_yaw), 0.0, -cos(machine.walk.face_yaw))
		far = 1.0
	var allowed := clampf(far, machine.config.weapon_minimum + 2.0, machine.config.weapon_range - 4.0)
	if is_equal_approx(allowed, far):
		return at
	var to := own + off / far * allowed
	return Vector3(to.x, Game.world.get_height(to.x, to.z), to.z)


## First point where the gaze is under the ground or the water. In long strides while it is high
## above, in short ones close to it.
func _ground(from: Vector3, way: Vector3) -> Vector3:
	var world := Game.world
	var flat := Vector2(way.x, way.z).length()
	var closing := maxf(-way.y + 0.6 * flat, 0.12)
	var far := 1.0
	var before := 0.0
	in_the_sky = false
	while far < FAR:
		var p := from + way * far
		var over := p.y - maxf(world.get_height(p.x, p.z), world.get_water_height(p.x, p.z))
		if over <= 0.0:
			for k in 7:
				var middle := (before + far) * 0.5
				p = from + way * middle
				if p.y < maxf(world.get_height(p.x, p.z), world.get_water_height(p.x, p.z)):
					far = middle
				else:
					before = middle
			p = from + way * far
			p.y = maxf(world.get_height(p.x, p.z), world.get_water_height(p.x, p.z))
			return p
		before = far
		far += maxf(over / closing, 2.5)
	in_the_sky = true
	var out := Vector2(way.x, way.z).normalized() * 420.0
	var at := Vector3(from.x + out.x, 0.0, from.z + out.y)
	at.y = world.get_height(at.x, at.z)
	return at


## 1, or the share of the way to a point at which a house stands in between.
static func _clear_share(from: Vector3, to: Vector3) -> float:
	var world := Game.world
	if world.has_line_of_sight(from, to + Vector3.UP * 0.6):
		return 1.0
	var clear := 0.0
	var blocked := 1.0
	for k in 7:
		var middle := (clear + blocked) * 0.5
		if world.has_line_of_sight(from, from.lerp(to, middle)):
			clear = middle
		else:
			blocked = middle
	return clear
