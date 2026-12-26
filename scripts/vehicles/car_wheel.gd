class_name CarWheel
extends RefCounted
## One wheel on its spring. Feels the ground with three rays, as a round thing does, and holds
## on to it like a tyre.
##
## The tyre is a brush: where it touches the road its bristles are bent by some millimetres, along
## and across. Bending pulls, and more than the road can hold slides. While the wheel rolls the
## bristles straighten again, so the pull follows the angle at which it is dragged over the ground;
## at a standstill they are a plain spring, and a parked car does not creep down a slope.

## The ray starts this far above the highest place of the hub.
const HEAD := 0.35
## Before and behind the hub, as shares of the radius: where the side rays go down, and how low
## the tyre reaches there.
const ASIDE := 0.6
const LOW := 0.8
## Metres within which a rolling tyre straightens.
const RELAX := 0.38
## Pull of the bristles bent by RELAX, as a share of the load.
const STIFF := 13.0
## At this many times what the road holds the whole tyre slides.
const FULL := 3.0
## What rises more than this above where a wheel can go is a wall, not a way.
const WALL := 0.09
## What wheels stand on: ground, houses, and things that lie about.
const MASK := 1 | 2
## No spring presses harder than this many times what the wheel carries at rest, however hard the car
## comes down or however long a step of the physics is.
const HEAVIEST := 9.0

# --- Made once ---------------------------------------------------------------------------------

## Where the hub is when the car stands, in the car's space.
var place := Vector3.ZERO
var radius := 0.31
## Newton for each metre, and for each metre a second.
var spring := 24000.0
var damper := 2200.0
## How far the hub sinks when nothing holds the wheel, and how far it can rise.
var droop := 0.12
var bump := 0.10
## Of the wheel itself, and what the engine adds while in gear.
var inertia := 1.1
var geared := 0.0
## How well this tyre holds on hard and on soft ground.
var road_grip := 1.0
var soft_grip := 1.0

# --- Now ------------------------------------------------------------------------------------------

## Turn to the left in radians; turning speed, above 0 when it rolls forwards; how far it has rolled.
var angle := 0.0
var spin := 0.0
var turned := 0.0
## Height of the hub over its place at rest, and how fast it was pushed up.
var lift := 0.0
var kick := 0.0
var touching := false
## Push of the spring in newton.
var load := 0.0
## Where it touches, in the world, the ground there, and where it rolls to.
var at := Vector3.ZERO
var normal := Vector3.UP
var ahead := Vector3.FORWARD
var surface := WorldProvider.Surface.ASPHALT
## Hold of the tyre, what is left of it when it slides, and drag of the ground as a share of the load.
var grip := 1.0
var slippery := 0.8
var rolling := 0.013
## Speed at which the rubber slides over the ground, and how much of its hold is used.
var slide := 0.0
var strain := 0.0

var _bend := Vector2.ZERO
var _most := INF
var _rays: Array[PhysicsRayQueryParameters3D] = []


func _init(hub: Vector3, size: float, exclude: Array[RID]) -> void:
	place = hub
	radius = size
	for i in 3:
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = MASK
		ray.exclude = exclude
		_rays.append(ray)


## A spring for the mass that rests on this wheel: swings a second, damping (1: none left),
## and how far it may be pressed in.
func set_spring(carried: float, beat: float, damping: float, rise: float) -> void:
	var turn := TAU * beat
	spring = carried * turn * turn
	damper = 2.0 * damping * carried * turn
	droop = 9.81 / (turn * turn)
	bump = rise
	_most = carried * 9.81 * HEAVIEST


func reset() -> void:
	spin = 0.0
	_bend = Vector2.ZERO
	lift = 0.0
	kick = 0.0
	slide = 0.0
	strain = 0.0
	load = 0.0
	touching = false


## Finds the ground and presses the spring against it.
func feel(space: PhysicsDirectSpaceState3D, body: Transform3D, step: float) -> void:
	var up := body.basis.y
	ahead = -body.basis.z
	if angle != 0.0:
		ahead = ahead.rotated(up, angle)
	var top := body * place + up * (bump + HEAD)
	var best := -INF
	for i in 3:
		var tall := radius if i == 1 else radius * LOW
		var ray := _rays[i]
		ray.from = top + ahead * ((i - 1) * ASIDE * radius)
		ray.to = ray.from - up * (HEAD + bump + droop + tall)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var point: Vector3 = hit["position"]
		var height := HEAD + bump + tall - (ray.from - point).dot(up)
		if _is_better(height, best):
			best = height
			at = point
			normal = hit["normal"]
	press(best, step)


## The highest ground counts, but nothing that is a wall for the wheel. With all rays on something
## high the car has been pressed into the ground, and then the lowest does.
func _is_better(height: float, best: float) -> bool:
	var most := bump + WALL
	if height > most:
		return best == -INF or (best > most and height < best)
	return best > most or height > best


## The ground would have the hub this high over its place at rest.
func press(height: float, step: float) -> void:
	var was := lift if touching else -droop
	touching = height > -droop
	if not touching:
		lift = move_toward(lift, -droop, step * 2.5)
		load = 0.0
		kick = 0.0
		return
	lift = minf(height, bump + 0.04)
	kick = clampf((lift - was) / step, -1.6, 1.6)
	var push := spring * (lift + droop) + damper * kick
	# Rubber at the end of the way.
	var end := lift - bump * 0.5
	if end > 0.0:
		push += spring * 12.0 * end * end / bump
	load = clampf(push, 0.0, _most)


## What the tyre does to the car, in newton. velocity: of the car where the wheel touches;
## torque: of the engine; braking: the most the brake can hold against it.
func pull(velocity: Vector3, torque: float, braking: float, step: float) -> Vector3:
	var weight := inertia + geared
	if not touching or load <= 0.0:
		spin = move_toward(spin + step * torque / weight, 0.0, step * (braking + 0.6) / weight)
		_bend = Vector2.ZERO
		slide = 0.0
		strain = 0.0
		turned = wrapf(turned + spin * step, 0.0, TAU)
		return Vector3.ZERO
	var along := (ahead - normal * ahead.dot(normal)).normalized()
	var side := along.cross(normal)
	var v := velocity.dot(along)
	var v_side := velocity.dot(side)
	var limit := grip * load
	var stiff := STIFF * load / RELAX * (1.0 if slippery < 0.85 else 0.65)
	# At walking pace bristles alone would let the car rock to and fro.
	var calm := sqrt(stiff * load * 0.1) / (1.0 + v * v * 0.4)
	var ease := 1.0 / (1.0 + step * absf(v) / RELAX)
	var bend_side := ease * (_bend.y - step * v_side)
	var q_side := stiff * bend_side - calm * v_side
	# How fast the wheel turns after this step follows from the pull, and the pull from how fast
	# it turns: solved by going there in a few strides.
	var turn := spin
	var bend_along := 0.0
	var q := 0.0
	var share := 1.0
	var slope := weight
	for i in 3:
		var slip := turn * radius - v
		bend_along = ease * (_bend.x + step * slip)
		q = stiff * bend_along + calm * slip
		share = _held(sqrt(q * q + q_side * q_side), limit)
		slope = weight + step * radius * radius * share * (stiff * ease * step + calm)
		turn -= (weight * (turn - spin) - step * (torque - radius * q * share)) / slope
	turn = move_toward(turn, 0.0, step * (braking + rolling * load * radius) / slope)
	var slip := turn * radius - v
	bend_along = ease * (_bend.x + step * slip)
	q = stiff * bend_along + calm * slip
	var raw := sqrt(q * q + q_side * q_side)
	share = _held(raw, limit)
	# The part of the tyre that slides holds less, the more the faster it slides.
	var gone := smoothstep(0.6 * FULL, 1.1 * FULL, raw / limit)
	slide = Vector2(slip, v_side).length() * gone
	share *= lerpf(1.0, slippery, gone * smoothstep(0.5, 5.0, slide))
	strain = minf(raw * share / limit, 1.0)
	var most := 1.1 * FULL * limit / maxf(stiff * Vector2(bend_along, bend_side).length(), 0.001)
	_bend = Vector2(bend_along, bend_side) * minf(most, 1.0)
	spin = turn
	turned = wrapf(turned + spin * step, 0.0, TAU)
	return (along * q + side * q_side) * share


## The share of a pull that the road holds: all of a gentle one, at last no more than its limit.
static func _held(raw: float, limit: float) -> float:
	if raw < 0.001:
		return 1.0
	var x := raw / limit
	return limit / raw if x >= FULL else 1.0 - x / 3.0 + x * x / 27.0
