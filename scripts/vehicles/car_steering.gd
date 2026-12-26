class_name CarSteering
extends RefCounted
## From a thumb to the front wheels: the wheel turns only as fast as hands turn it, less far the
## faster the car goes, and when the tail breaks away the front wheels look where the car is going.

## Sideways acceleration a driver asks for at most, m/s² on dry tarmac.
const SHARPEST := 8.2
## Angle the tyres need on top of that to give it.
const SLACK := 0.075
## How quickly an arrow that is held turns the wheel, share of the way to its end a second: at walking
## pace, and fast. It begins gently and gathers speed, so that a tap is a small correction and half a
## second reaches the end.
const QUICK := 2.5
const CALM := 1.5
const BEGIN := 0.45
## A stick or a wheel on the screen already says how far; it is followed this much quicker.
const EXACT := 2.2
## Back to the middle.
const BACK := 5.0

var lock := deg_to_rad(36.0)
var wheelbase := 2.64
var track := 1.43

## Where the steering wheel is: -1 left .. 1 right.
var now := 0.0
## Angle of the front wheels in the middle of the axle, to the left, and what the driver alone asks for.
var angle := 0.0
var asked := 0.0


func reset() -> void:
	now = 0.0
	angle = 0.0
	asked = 0.0


## wish: -1 .. 1; ahead: speed forwards; front, rear: angle at which the ends of the car move,
## to the left of where it points; hold: how well the tyres hold, 1 on dry tarmac.
func turn(wish: float, ahead: float, front: float, rear: float, hold: float, step: float) -> void:
	var fast := absf(ahead)
	var rate := lerpf(QUICK, CALM, smoothstep(4.0, 26.0, fast))
	if absf(wish) < absf(now) or wish * now < 0.0:
		rate = BACK
	elif absf(wish) < 0.98:
		rate *= EXACT
	else:
		rate *= BEGIN + 2.0 * BEGIN * absf(now)
	now = move_toward(now, clampf(wish, -1.0, 1.0), rate * step)
	var most := minf(lock, atan(wheelbase * SHARPEST * hold / maxf(fast * fast, 0.5)) + SLACK)
	asked = -now * most
	angle = asked
	if ahead > 4.0:
		# Nobody has to catch a slide all by himself.
		var loose := smoothstep(0.10, 0.36, absf(rear)) * smoothstep(4.0, 9.0, ahead)
		angle = clampf(lerpf(asked, front + asked * 0.55, loose * 0.8), -lock, lock)


## The inner wheel turns more than the outer one. right: which of the two.
func of(right: bool) -> float:
	if absf(angle) < 0.01:
		return angle
	var radius := wheelbase / tan(angle)
	return atan(wheelbase / (radius + (track * 0.5 if right else -track * 0.5)))
