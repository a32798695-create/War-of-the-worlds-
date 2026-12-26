class_name MachineGap
extends RefCounted
## Where one has to stand so that none of the machine's own legs covers the middle of the picture:
## beside the machine while its ray is out, and on the way round its crown. Legs move, so the gap
## between them is followed, slowly enough to look like somebody who leans aside.

## Metres to the right of the machine's middle between which one looks past it to aim, and the half
## width of the bell with its lamps.
const BESIDE := Vector2(12.0, 32.0)
const BELL := 7.0
## The same for the eye at the crown, between the stacks and the knees.
const ALOFT := Vector2(5.5, 12.5)
## Half the width of a leg with its pistons, and how near to one the eye may come, metres.
const LEG := 1.5
const CLOSE := 5.0
## Room round the middle of the picture that is enough, radians.
const ENOUGH := 0.26
## The eye at the crown looks for a better place ten times a second, and goes there, m/s and m/s².
const OFTEN := 0.1
const PACE := 3.0
const GAIN := 3.0

## Metres to the right of the middle, now.
var beside := 18.0
var aloft := 6.5

var _goal := 6.5
var _pace := 0.0
var _due := 0.0
var _jumps := true


## The picture is cut to another place: be at the best one at once.
func cut() -> void:
	_jumps = true


## For a camera behind the machine, `high` over the sea and with `at` as its pivot. level is the
## gaze without its slope, usual the place where one stands when all are equally good.
func go_beside(machine: Harrow, level: Basis, pitch: float, at: Vector3, high: float, usual: float, delta: float) -> float:
	var from := Vector3(at.x, high, at.z)
	var legs := PackedFloat32Array()
	for leg in HarrowRig.LEGS:
		var there := _crossing(machine.rig.knee[leg], machine.shown.feet[leg].origin, from, level, tan(pitch))
		if there.z == 0.0:
			legs.append(there.x)
	var best := beside
	var most := -INF
	for k in 13:
		var x := lerpf(BESIDE.x, BESIDE.y, k / 12.0)
		var room := minf(x - BELL, 9.0)
		for leg in legs:
			room = minf(room, absf(x - leg))
		room -= 0.10 * absf(x - beside) + 0.06 * absf(x - usual)
		if room > most:
			most = room
			best = x
	beside = move_toward(beside, best, delta * 6.0)
	return beside


## For the eye at the crown: from is the place on the machine's axis beside which it moves.
func go_aloft(machine: Harrow, level: Basis, pitch: float, from: Vector3, usual: float, delta: float) -> float:
	_due -= delta
	_jumps = _jumps or delta <= 0.0
	if _jumps:
		aloft = usual
	if _due <= 0.0 or _jumps:
		_due = OFTEN
		_goal = _best_aloft(machine, level, tan(pitch), from, usual)
	if _jumps:
		_jumps = false
		aloft = _goal
		_pace = 0.0
	_pace = move_toward(_pace, clampf((_goal - aloft) * 1.1, -PACE, PACE), GAIN * delta)
	aloft += _pace * delta
	return aloft


func _best_aloft(machine: Harrow, level: Basis, slope: float, from: Vector3, usual: float) -> float:
	var parts := PackedVector3Array()
	for leg in HarrowRig.LEGS:
		for part: Vector3 in [_crossing(machine.rig.hip[leg], machine.rig.knee[leg], from, level, slope), _crossing(machine.rig.knee[leg], machine.shown.feet[leg].origin, from, level, slope)]:
			if part.y > 1.5:
				parts.append(part)
	var best := aloft
	var most := -INF
	for x in range(int(ALOFT.x), int(ALOFT.y) + 1):
		var off := x + ALOFT.x - floorf(ALOFT.x)
		var room := ENOUGH
		for part in parts:
			room = minf(room, Vector2(maxf(absf(part.x - off) - LEG, 0.0), part.z).length() / part.y)
		var eye := from + level.x * off
		for leg in HarrowRig.LEGS:
			var near := Geometry3D.get_closest_point_to_segment(eye, machine.rig.hip[leg], machine.rig.knee[leg]).distance_to(eye)
			room -= 0.08 * maxf(CLOSE - near, 0.0)
		room -= 0.010 * absf(off - aloft) + 0.004 * absf(off - usual)
		if room > most:
			most = room
			best = off
	return best


## Where a straight part of a leg passes the height of the gaze: metres to the right of `from`, metres
## before it, and how far the gaze misses it above or below.
static func _crossing(a: Vector3, b: Vector3, from: Vector3, level: Basis, slope: float) -> Vector3:
	var one := a - from
	var two := b - from
	var over_a := one.y + one.dot(level.z) * slope
	var over_b := two.y + two.dot(level.z) * slope
	var share := clampf(over_a / (over_a - over_b), 0.0, 1.0) if not is_equal_approx(over_a, over_b) else 0.5
	var p := one.lerp(two, share)
	var miss := lerpf(over_a, over_b, share)
	return Vector3(p.dot(level.x), -p.dot(level.z), 0.0 if absf(miss) < 0.001 else absf(miss))
