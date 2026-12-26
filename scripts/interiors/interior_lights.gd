class_name InteriorLights
extends RefCounted
## Lamps and switches of one house, and how much of them and of the day the rooms get.

const FADE := 9.0                  ## Bulbs come on and go out within a tenth of a second.

var level_now := PackedVector4Array()
## What the curtains of a room let in, 1 when they are open.
var curtains := PackedFloat32Array()
var is_stale := true

var _plan: InteriorPlan
var _on: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
var _touched: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
var _now: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _random := RandomNumberGenerator.new()


func _init(plan: InteriorPlan, seed_: int) -> void:
	_plan = plan
	_random.seed = seed_ * 31 + 7
	for g in 2:
		_on[g].resize(16)
		_touched[g].resize(16)
		_now[g].resize(16)
	level_now.resize(16)
	curtains.resize(16)
	curtains.fill(1.0)


## Group 0 are the lamps a wall switch works, 1 the small ones.
func is_on(room: int, group: int) -> bool:
	return _on[group][_owner(room, group)] == 1


## How brightly the lamps burn at the moment, 0 to 1.
func now(room: int, group: int) -> float:
	return _now[group][_owner(room, group)]


func toggle(room: int, group: int) -> void:
	var at := _owner(room, group)
	_on[group][at] = 1 - _on[group][at]
	_touched[group][at] = 1


## Somebody is at home: when it gets dark, at dusk or under the storm, lamps go on in most rooms, unless a hand has been at the switch.
func live(gloom: float) -> void:
	for room in _plan.rooms.size():
		for g in 2:
			if _touched[g][room] == 0:
				_on[g][room] = 1 if gloom > 0.35 + 0.05 * float((room * 7 + g * 3) % 5) and (room * 5 + g + int(_random.seed)) % 7 > 1 else 0


## Returns true when something changed that the materials have to hear of.
func step(delta: float, power: float) -> bool:
	var changed := false
	for room in _plan.rooms.size():
		for g in 2:
			var goal := power if _on[g][room] == 1 else 0.0
			var was := _now[g][room]
			if not is_equal_approx(was, goal):
				_now[g][room] = lerpf(was, goal, minf(delta * FADE, 1.0)) if absf(goal - was) > 0.01 else goal
				changed = true
	if changed or is_stale:
		is_stale = false
		for room in _plan.rooms.size():
			var r: Dictionary = _plan.rooms[room]
			var main := int(r["main"])
			var spill := int(r["spill"])
			level_now[room] = Vector4(_now[0][main] if main >= 0 else 0.0, _now[1][room], _now[0][spill] if spill >= 0 else 0.0, curtains[room])
		return true
	return false


func save() -> Array:
	return [_on[0], _on[1], _touched[0], _touched[1]]


func restore(state: Array) -> void:
	if state.size() == 4:
		_on = [state[0], state[1]]
		_touched = [state[2], state[3]]


## A room without a lamp of its own is lit by its neighbour's.
func _owner(room: int, group: int) -> int:
	var main := int(_plan.rooms[room]["main"])
	return main if group == 0 and main >= 0 else room
