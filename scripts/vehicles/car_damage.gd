class_name CarDamage
extends RefCounted
## What blows leave on a car: dents and bare metal where it was hit, a lamp that goes out, an engine
## that pulls less, smokes and in the end gives up. Nobody inside is ever hurt.

## A blow weaker than this leaves no dent, m/s; each metre a second above it presses so deep, metres.
const LEAST := 2.0
const PRESS := 0.026
const DEEPEST := 0.32
## Below this health it smokes, and below this the engine stops for good.
const SMOKES := 0.5
const DIES := 0.1
## The steps of one crash are added up until it is quiet for so long, seconds.
const QUIET := 0.05
## Lamps this near to a dent break, metres.
const LAMP := 0.55

var dents := PackedVector4Array()

var _car: Car
var _blow := Vector3.ZERO
var _at := Vector3.ZERO
var _most := 0.0
var _since := 1.0
var _puff := 0.0


func setup(car: Car) -> void:
	_car = car
	car.struck.connect(_on_struck)


func _on_struck(at: Vector3, change: Vector3) -> void:
	if _since > QUIET:
		_blow = Vector3.ZERO
		_most = 0.0
	_since = 0.0
	_blow += change
	if change.length() > _most:
		_most = change.length()
		_at = _car.global_transform.affine_inverse() * at


func work(delta: float) -> void:
	var before := _since
	_since += delta
	if before <= QUIET and _since > QUIET:
		_leave(_blow.length())
	if _car.engine.health < SMOKES and _car.is_on or _car.engine.health < DIES and _car.engine.health > 0.0 and _puff < 60.0:
		_smoke(delta)


func _leave(hard: float) -> void:
	if hard < LEAST:
		return
	var dent := as_dent(_car, _car.global_transform * _at, clampf((hard - LEAST) * PRESS + 0.03, 0.03, DEEPEST))
	add_dent(dent)
	var front := smoothstep(0.0, -_car.kind.shape.size.z * 0.5, dent.z)
	hurt(maxf(hard - 3.0, 0.0) * lerpf(0.022, 0.045, front))


## A dent on the skin of the car, nearest to a place in the world.
static func as_dent(car: CarBody, at: Vector3, deep: float) -> Vector4:
	var s := car.kind.shape.size
	var here := car.global_transform.affine_inverse() * at
	return Vector4(clampf(here.x, -s.x * 0.5, s.x * 0.5), clampf(here.y, 0.35, 1.15), clampf(here.z, -s.z * 0.5, s.z * 0.5), deep)


## One more dent, or a deeper one where one is already. There are three at most.
func add_dent(dent: Vector4) -> void:
	var here := Vector3(dent.x, dent.y, dent.z)
	var least := -1
	for i in dents.size():
		var was := Vector3(dents[i].x, dents[i].y, dents[i].z)
		if was.distance_to(here) < 0.6:
			var share := dent.w / (dent.w + dents[i].w)
			was = was.lerp(here, share)
			dents[i] = Vector4(was.x, was.y, was.z, minf(dents[i].w + dent.w, DEEPEST))
			_show()
			return
		if least < 0 or dents[i].w < dents[least].w:
			least = i
	if dents.size() < 3:
		dents.append(dent)
	elif dents[least].w < dent.w:
		dents[least] = dent
	_show()


func _show() -> void:
	_car.model.dents = dents
	var lamp := _car.kind.shape.head_lamp
	for dent in dents:
		if dent.w < 0.07:
			continue
		for side: float in [-1.0, 1.0]:
			if Vector3(dent.x, dent.y, dent.z).distance_to(Vector3(absf(lamp.x) * side, lamp.y, lamp.z)) < LAMP + dent.w:
				_car.lamps.put_out(side > 0.0)


func hurt(share: float) -> void:
	if share <= 0.0 or _car.engine.health <= 0.0:
		return
	_car.engine.health = maxf(_car.engine.health - share, 0.0)
	if _car.engine.health < DIES and _car.is_on:
		Sfx.play_3d(&"engine_fail", _car.global_position)
		_car.stop()


func _smoke(delta: float) -> void:
	_puff += delta
	var bad := 1.0 - _car.engine.health / SMOKES
	if _car.dust and fmod(_puff, lerpf(0.30, 0.12, bad)) < delta:
		var s := _car.kind.shape.size
		var from := _car.global_transform * Vector3(randf_range(-0.3, 0.3), s.y * 0.62, -s.z * 0.40)
		_car.dust.puff(CarDust.SMOKE, from, _car.linear_velocity * 0.5 + Vector3(0.0, 1.1, 0.0), lerpf(0.6, 1.1, bad), lerpf(0.4, 1.0, bad))


# --- A stored day ------------------------------------------------------------------------------------------------------

func save_state() -> PackedFloat32Array:
	var out := PackedFloat32Array([_car.engine.health])
	for dent in dents:
		out.append_array([dent.x, dent.y, dent.z, dent.w])
	return out


func load_state(state: PackedFloat32Array) -> void:
	if state.is_empty():
		return
	_car.engine.health = state[0]
	dents.clear()
	for i in range(1, state.size() - 3, 4):
		dents.append(Vector4(state[i], state[i + 1], state[i + 2], state[i + 3]))
	_show()


func is_marked() -> bool:
	return not dents.is_empty() or _car.engine.health < 0.95
