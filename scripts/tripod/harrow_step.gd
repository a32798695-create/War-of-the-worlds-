class_name HarrowStep
extends RefCounted
## One foot through its cycle: planted, giving up its load, swinging, planted.
##
## While planted the transform is never touched, so a foot cannot slide. The
## swing is a pure function of progress: a slow peel, a high heavy arc and a
## slam that arrives at full speed.

enum State { PLANTED, UNLOADING, SWINGING }

var state := State.PLANTED
## Ankle transform right now.
var foot := Transform3D.IDENTITY
var blades := 1.0
## Share of the machine's weight on this foot, 0..1.
var weight := 1.0
var stance_time := 0.0
## Progress of the swing 0..1 and its length in seconds.
var progress := 0.0
var duration := 1.5
var apex := 7.0
var from := Transform3D.IDENTITY
var to := Transform3D.IDENTITY
## Horizontal bow of the path away from the body, metres.
var bow := Vector3.ZERO
## 0 a low swing, 1 a step over a house: straight up, across at the top, down.
var square := 0.0

var _unload := 0.3
var _flex := 0.0


## Put the foot down here at once, without a step.
func place(at: Transform3D) -> void:
	state = State.PLANTED
	foot = at
	to = at
	from = at
	weight = 1.0
	blades = 1.0
	progress = 0.0
	stance_time = 10.0


## The ground has given way by so much under the foot that has just landed.
func sink(depth: float) -> void:
	foot.origin.y -= depth
	to.origin.y -= depth


## Start a step: first shed the load for `unload` seconds, then swing.
func begin(target: Transform3D, seconds: float, height: float, unload: float, outward: Vector3, squareness := 0.0) -> void:
	state = State.UNLOADING
	from = foot
	to = target
	duration = seconds
	apex = height
	bow = outward
	square = squareness
	_unload = maxf(unload, 0.01)
	progress = 0.0


## Advance by dt. Returns true in the tick the foot hits the ground.
func advance(dt: float) -> bool:
	match state:
		State.PLANTED:
			stance_time += dt
			weight = minf(1.0, weight + dt / 0.32)
			_flex = maxf(0.0, _flex - dt / 0.45)
			blades = 1.0 + 0.16 * _flex * sin(_flex * PI)
		State.UNLOADING:
			weight = maxf(0.0, weight - dt / _unload)
			if weight <= 0.0:
				state = State.SWINGING
		State.SWINGING:
			progress = minf(1.0, progress + dt / duration)
			if progress >= 1.0:
				state = State.PLANTED
				foot = to
				blades = 1.0
				stance_time = 0.0
				_flex = 1.0
				return true
			foot = swing(from, to, progress, apex, bow, square)
			blades = blade_spread(progress)
	return false


## Height profile of a step, 0..1: lifts early, hangs, then drops hard.
static func arc(t: float, high := 0.0) -> float:
	var edge := lerpf(0.56, 0.68, high)
	var down := clampf((t - edge) / (1.0 - edge), 0.0, 1.0)
	return smoothstep(0.0, lerpf(0.44, 0.34, high), t) * (1.0 - down * down * (0.35 + 0.65 * down))


## Share of the horizontal distance covered at swing progress t.
static func travel(t: float, high := 0.0) -> float:
	var x := clampf((t - lerpf(0.07, 0.25, high)) / lerpf(0.86, 0.5, high), 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


static func blade_spread(t: float) -> float:
	return 1.0 - smoothstep(0.03, 0.26, t) * (1.0 - smoothstep(0.70, 0.95, t))


## Ankle transform at progress t of a step between two footholds.
static func swing(a: Transform3D, b: Transform3D, t: float, height: float, outward: Vector3, high := 0.0) -> Transform3D:
	var s := travel(t, high)
	var at := a.origin.lerp(b.origin, s)
	var lift := arc(t, high)
	at.y += height * lift
	at += outward * sin(s * PI)
	var way := b.origin - a.origin
	way.y = 0.0
	var turned := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), s)
	var distance := way.length()
	if distance > 1.0:
		# The foot trails like a hand while it lifts, then reaches for the ground.
		var axis := Vector3.UP.cross(way / distance)
		var trail := sin(clampf(t / 0.62, 0.0, 1.0) * PI) * 0.50 - sin(clampf((t - 0.5) / 0.5, 0.0, 1.0) * PI) * 0.20
		turned = Quaternion(axis, trail * minf(1.0, distance / 14.0)) * turned
	return Transform3D(Basis(turned), at)
