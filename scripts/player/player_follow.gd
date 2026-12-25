class_name PlayerFollow
extends RefCounted
## The camera a few steps behind somebody on foot: over the right shoulder, softly trailing, closer
## in rooms and when crouching, never on the other side of a wall. A corner too narrow for it is
## seen through the eyes until there is room again.
##
## Feelers to both sides find walls before the turning view meets them, so that the way to the
## camera is already short when something would come between.

## From the eyes to the camera: to the right, up, and back, in metres.
const SHOULDER := Vector3(0.42, 0.22, 2.7)
## Share of that distance under a roof, crouching and at a run.
const INDOORS := 0.62
const CROUCHED := 0.84
const RUNNING := 1.10
## With less than TIGHT metres behind the head the view goes into the eyes, and comes out again
## from ROOMY on. Each has to last a moment first.
const TIGHT := 0.75
const ROOMY := 1.2
const SOON := 0.12
const PATIENCE := 0.4
## Radians to either side of straight back, and how much of what is met there counts.
const FEELERS: Array[Vector2] = [Vector2(-0.55, 0.35), Vector2(-0.26, 0.7), Vector2(0.26, 0.7), Vector2(0.55, 0.35)]
## Share of the head's own nodding and trembling that is left behind it.
const CALM := 0.35
const ABOVE_WATER := 0.18

## 0 in the eyes .. 1 all the way behind.
var out := 0.0
## Metres between the shoulder and the camera now.
var length := 0.0

var _view: PlayerView
var _boom := CameraBoom.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _pole := 0.0
var _side := 0.0
var _near := 0.0
var _roofed := false
var _ask := 0.0
var _tight := false
var _for := 0.0
## How far the camera's aim stays behind the body, in the world.
var _trail := Vector3.ZERO
var _was := Vector3.INF


func _init(view: PlayerView) -> void:
	_view = view
	_boom.exclude = [view.body.get_rid()]
	_ray.exclude = _boom.exclude
	_ray.collision_mask = _boom.mask


## Jump behind the head, or into it, without easing.
func reset(behind: bool) -> void:
	out = 1.0 if behind else 0.0
	_was = Vector3.INF
	_trail = Vector3.ZERO
	_tight = false
	_for = 0.0
	_ask = 0.0
	_near = 0.0


## True while the figure can be looked at: far enough out, and the lens not in its neck.
func shows_figure() -> bool:
	return out > 0.25 and length * smoothstep(0.0, 1.0, out) > 0.55


## Where the camera goes for this picture. head: the eyes as they are now; nod: how far they have
## moved with the steps; wants: whether the player likes to be seen from behind now; delta 0: at once.
func place(head: Transform3D, nod: Vector3, wants: bool, delta: float) -> Transform3D:
	out = move_toward(out, 1.0 if wants and not _tight else 0.0, delta * 4.5)
	if out <= 0.0 and not wants:
		reset(false)
		return head
	var share := smoothstep(0.0, 1.0, out)
	var level := Basis(Vector3.UP, _view.yaw)
	var gaze := level * Basis(Vector3.RIGHT, _view.pitch)
	var space := _view.get_world_3d().direct_space_state
	var room := _lens_room()
	var pivot := _shoulder(space, head.origin - nod * (1.0 - CALM) * share, level, share, room + 0.05, delta)
	_measure(space, pivot, gaze.z, _distance(head.origin, delta), room + 0.01, delta)
	var at := pivot + gaze.z * (length * share)
	at.y = maxf(at.y, _lowest(at, pivot))
	return Transform3D(gaze.slerp(head.basis.orthonormalized(), lerpf(1.0, CALM, share)), at)


## From the lens to the corners of what it cuts off in front: nearer to a wall one would look
## through it.
func _lens_room() -> float:
	var camera := _view.camera
	var up := tan(deg_to_rad(camera.fov) * 0.5)
	var wide := up * maxf(camera.get_viewport().get_visible_rect().size.aspect(), 1.0)
	return camera.near * sqrt(1.0 + up * up + wide * wide)


## The distance somebody would like now: their own choice, less in a room and close to the ground.
func _distance(at: Vector3, delta: float) -> float:
	_ask -= delta
	if _ask <= 0.0:
		_ask = 0.2
		_roofed = Game.interiors.is_inside(at)
	var body := _view.body
	var hurry := smoothstep(body.walk_speed + 0.6, body.run_speed, body.get_ground_speed())
	var goal := (INDOORS if _roofed else 1.0) * (CROUCHED if body.crouched else 1.0) * lerpf(1.0, RUNNING, hurry)
	_near = goal if _near <= 0.0 else lerpf(_near, goal, 1.0 - exp(-delta * 2.2))
	return SHOULDER.z * float(Settings.get_value(&"gameplay", &"human_distance")) * _near


## The point beside the head that the camera looks past: a little behind the body when it hurries,
## and as far to the side as there is room.
func _shoulder(space: PhysicsDirectSpaceState3D, head: Vector3, level: Basis, share: float, room: float, delta: float) -> Vector3:
	var step := head - _was if _was != Vector3.INF else Vector3.ZERO
	_was = head
	_trail -= step
	if step.length() > 2.0:
		# Put somewhere else.
		_trail = Vector3.ZERO
	var fades := exp(-delta * 10.0)
	_trail = (_trail * Vector3(fades, exp(-delta * 14.0), fades)).limit_length(0.6)
	_boom.room = room
	var aside := level.x * SHOULDER.x + Vector3.UP * SHOULDER.y
	var free := _boom.room_towards(space, head, aside)
	# Room comes back slowly.
	_side = free if delta <= 0.0 else minf(free, lerpf(_side, free, 1.0 - exp(-delta * 3.0)))
	var pivot := head + aside.normalized() * (_side * share)
	var way := _trail * share
	if way.length() > 0.01:
		pivot += way.normalized() * _boom.room_towards(space, pivot, way)
	return pivot


## How long the way to the camera is: shorter at once when something is in between, sooner but
## softly when something is beside it, slowly longer again.
func _measure(space: PhysicsDirectSpaceState3D, pivot: Vector3, back: Vector3, far: float, room: float, delta: float) -> void:
	_boom.room = room
	var free := _boom.room_towards(space, pivot, back * far)
	if free <= 0.0:
		# The ball touches something where it starts. A thin ray still finds the way out.
		free = clampf(_meets(space, pivot, back, far + room) - room, 0.0, far)
	var goal := free
	for feeler in FEELERS:
		var beside := clampf(_meets(space, pivot, back.rotated(Vector3.UP, feeler.x), far + room) - room, 0.0, far)
		goal = minf(goal, lerpf(far, beside, feeler.y))
	_pole = goal if delta <= 0.0 else lerpf(_pole, goal, 1.0 - exp(-delta * (9.0 if goal < _pole else 2.6)))
	length = minf(_pole, free)
	_for = _for + delta if (free > minf(ROOMY, far * 0.8) if _tight else free < TIGHT) else 0.0
	if _for > (PATIENCE if _tight else SOON):
		_tight = not _tight
		_for = 0.0


func _meets(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3, far: float) -> float:
	_ray.from = from
	_ray.to = from + way * far
	var hit := space.intersect_ray(_ray)
	return far if hit.is_empty() else from.distance_to(hit["position"] as Vector3)


## Lowest place for a camera here: above the ground, unless one is under a bridge or in a cellar,
## and above the water, unless one is in it.
func _lowest(at: Vector3, pivot: Vector3) -> float:
	var world := Game.world
	var low := -INF
	if pivot.y > world.get_height(pivot.x, pivot.z) - 0.5:
		low = world.get_height(at.x, at.z) + _boom.clearance
	var water := world.get_water_height(at.x, at.z)
	if pivot.y > water:
		low = maxf(low, water + ABOVE_WATER)
	return low
