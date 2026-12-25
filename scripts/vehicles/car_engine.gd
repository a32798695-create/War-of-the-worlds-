class_name CarEngine
extends RefCounted
## Engine, clutch and a gearbox that changes by itself.

## Seconds without drive while the gears change, and between two changes.
const CHANGE := 0.26
const PAUSE := 0.55
## What of the engine's torque arrives at the wheels.
const LOSS := 0.88
const TO_REVS := 60.0 / TAU
## Moment of inertia of the crank and all that turns with it.
const CRANK := 0.14

var kind: CarKind
## -1 reverse, 0 standing, 1 ..
var gear := 0
var revs := 0.0
## 0 .. 1 how hard it works: for the sound and the smoke.
var effort := 0.0
var running := false
## What is left of its power when it is damaged.
var health := 1.0
## Went from one gear to another in the last step.
var changed := false

var _change := 0.0
var _since := 0.0


func _init(of: CarKind) -> void:
	kind = of


func reset() -> void:
	gear = 0
	revs = kind.idle_revs if running else 0.0
	effort = 0.0
	_change = 0.0
	_since = 0.0


## Torque in newton metres with the pedal all the way down.
func torque_at(at: float) -> float:
	var top := kind.power * 1000.0 / (kind.power_revs / TO_REVS)
	if at < kind.torque_revs:
		var low := clampf(at / kind.torque_revs, 0.0, 1.0)
		return kind.torque * (0.62 + 0.38 * sin(low * PI * 0.5))
	# From the highest torque to the highest power, and steeper beyond.
	var up := (at - kind.torque_revs) / (kind.power_revs - kind.torque_revs)
	return maxf(kind.torque - (kind.torque - top) * up * up, 0.0)


## From the engine to the wheels; below 0 in reverse.
func ratio() -> float:
	if gear == 0:
		return 0.0
	return (-kind.reverse_gear if gear < 0 else kind.gears[gear - 1]) * kind.final_drive


## Torque for all driven wheels together. pedal 0..1; wheels: how fast they turn (radians a
## second, forwards above 0); wish: -1 backwards, 1 forwards, 0 stand.
func work(pedal: float, wheels: float, wish: int, step: float) -> float:
	changed = false
	_since += step
	if not running:
		revs = move_toward(revs, 0.0, step * 2400.0)
		effort = 0.0
		gear = 0
		return 0.0
	_choose(pedal, wheels, wish)
	var by := ratio()
	if _change > 0.0 or by == 0.0:
		_change -= step
		var goal := lerpf(kind.idle_revs, kind.top_revs * 0.75, pedal) if by == 0.0 else absf(wheels * by) * TO_REVS
		revs = move_toward(revs, maxf(goal, kind.idle_revs), step * 7000.0)
		effort = move_toward(effort, pedal * 0.25, step * 5.0)
		return 0.0
	var forced := wheels * by * TO_REVS
	# Slower than this the clutch slips.
	var bite := kind.idle_revs + pedal * 1500.0
	var goal := maxf(forced, bite)
	revs = move_toward(revs, goal, step * (9000.0 if goal > revs else 6000.0))
	var give := 0.0
	if pedal > 0.01 and forced < kind.top_revs:
		give = torque_at(maxf(revs, forced)) * pedal * health * smoothstep(kind.top_revs, kind.top_revs * 0.985, forced)
	var drag := (0.10 * kind.torque + 0.0055 * kind.torque * forced / 100.0) * (1.0 - pedal) if forced > kind.idle_revs * 1.15 else 0.0
	effort = move_toward(effort, pedal, step * 6.0)
	return (give - drag) * by * LOSS


## What the engine adds to the inertia of all driven wheels together.
func flywheel(wheels: float, pedal: float) -> float:
	var by := ratio()
	if _change > 0.0 or wheels * by * TO_REVS < kind.idle_revs + pedal * 1500.0:
		return 0.0
	return CRANK * by * by


func _choose(pedal: float, wheels: float, wish: int) -> void:
	var before := gear
	if wish <= 0:
		gear = wish
	elif gear <= 0:
		gear = 1
	elif _since > PAUSE and _change <= 0.0:
		var at := wheels * ratio() * TO_REVS
		if gear < kind.gears.size() and at > lerpf(0.42, 0.93, pedal) * kind.top_revs:
			gear += 1
		elif gear > 1:
			# Not into a gear that would be too high at once.
			var lower := at * kind.gears[gear - 2] / kind.gears[gear - 1]
			if at < lerpf(0.23, 0.42, pedal) * kind.top_revs and lower < lerpf(0.40, 0.84, pedal) * kind.top_revs:
				gear -= 1
	if gear != before:
		changed = true
		_since = 0.0
		_change = CHANGE if before > 0 and gear > 0 else 0.12
