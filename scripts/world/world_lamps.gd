class_name WorldLamps
extends Node3D
## Real light under the lamps closest to the focus: in the streets and at the fair. All other lamps
## only glow.

const LAMPLIGHT := Color(1.0, 0.80, 0.56)
## What gives light: where the lamp hangs on its model, share of the energy, how far it reaches.
## The old lanterns hang low and often close to a wall, the bulbs of the fair are many small ones.
const KINDS: Dictionary[String, Array] = {
	"lamp_street": [Vector3(0, 5.95, -1.15), 1.0, 17.0],
	"lamp_old": [Vector3(0, 3.3, 0), 0.32, 17.0],
	"light_string": [Vector3(0, 3.7, 0), 0.38, 13.0],
	"carousel": [Vector3(0, 3.7, 0), 0.60, 13.0],
	"dodgems": [Vector3(0, 3.9, 0), 0.45, 13.0],
}

@export var pool_size := 10
@export var reach := 85.0
@export var energy := 16.0
## Darkness (0..1) at which the lamps come on.
@export var threshold := 0.35

var _spots: Dictionary[int, PackedVector4Array] = {}
var _lights: Array[OmniLight3D] = []
## Where each light belongs, w: which of the KINDS; x is INF for a light without work.
var _target := PackedVector4Array()
## Energy each light has here, at full power.
var _strength := PackedFloat32Array()
var _wait := 0.0


## lamps: x, y, z of the light source, w: number of its kind.
func setup(lamps: PackedVector4Array) -> void:
	for lamp in lamps:
		var key := _key(lamp.x, lamp.z)
		var list: PackedVector4Array = _spots.get(key, PackedVector4Array())
		list.append(lamp)
		_spots[key] = list
	for i in pool_size:
		var light := OmniLight3D.new()
		light.omni_attenuation = 1.25
		light.light_energy = 0.0
		light.light_color = LAMPLIGHT
		light.light_size = 0.12
		light.shadow_enabled = false
		light.visible = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = reach * 0.6
		light.distance_fade_length = reach * 0.4
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)
		_lights.append(light)
		_target.append(Vector4(INF, 0, 0, 0))
		_strength.append(0.0)


## Every lamp of the valley, for setup(): `kinds` and `xform` describe its objects.
static func heads(names: Array[String], kinds: PackedInt32Array, xform: PackedFloat32Array) -> PackedVector4Array:
	var out := PackedVector4Array()
	var known: Array = KINDS.keys()
	var which: Dictionary[int, int] = {}
	for i in known.size():
		which[names.find(known[i])] = i
	which.erase(-1)
	for row in kinds.size():
		var kind: int = which.get(kinds[row], -1)
		if kind >= 0:
			var at := WorldImpacts.transform_at(xform, row * 12) * (KINDS[known[kind]][0] as Vector3)
			out.append(Vector4(at.x, at.y, at.z, kind))
	return out


## A broken lamp gives no light any more.
func knock_out(at: Vector3) -> void:
	var key := _key(at.x, at.z)
	var list: PackedVector4Array = _spots.get(key, PackedVector4Array())
	for i in range(list.size() - 1, -1, -1):
		if Vector2(list[i].x - at.x, list[i].z - at.z).length() < 1.6:
			for k in _target.size():
				if _target[k].is_equal_approx(list[i]):
					_target[k] = Vector4(INF, 0, 0, 0)
			list.remove_at(i)
	_spots[key] = list


func follow(focus: Vector3, delta: float) -> void:
	var on := Game.weather != null and Game.weather.get_darkness() > threshold and Game.weather.get_power() > 0.0
	var power := Game.weather.get_power() if on else 0.0
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.4
		_choose(focus, on)
	for i in _lights.size():
		var light := _lights[i]
		var to := _target[i]
		var wanted := 0.0
		if to.x < INF:
			var place := Vector3(to.x, to.y, to.z)
			if light.position.is_equal_approx(place):
				wanted = power * _strength[i]
			elif light.light_energy < 0.02:
				# It has faded out where it was before it moves on.
				var kind: Array = KINDS.values()[int(to.w)]
				light.position = place
				light.omni_range = kind[2]
				_strength[i] = energy * float(kind[1])
		light.light_energy = move_toward(light.light_energy, wanted, delta * 6.0)
		light.visible = light.light_energy > 0.01


func _choose(focus: Vector3, on: bool) -> void:
	var found: Array[Vector4] = []
	if on:
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				for lamp: Vector4 in _spots.get(_key(focus.x + dx * 64.0, focus.z + dz * 64.0), PackedVector4Array()):
					if Vector2(lamp.x - focus.x, lamp.z - focus.z).length() < reach:
						found.append(lamp)
		found.sort_custom(func(a: Vector4, b: Vector4) -> bool:
			return Vector2(a.x - focus.x, a.z - focus.z).length_squared() < Vector2(b.x - focus.x, b.z - focus.z).length_squared())
		found.resize(mini(found.size(), _lights.size()))
	# Lights that already stand in the right place stay there.
	var open := range(_lights.size())
	var rest: Array[Vector4] = []
	for lamp in found:
		var kept := false
		for i: int in open:
			if _target[i].is_equal_approx(lamp):
				open.erase(i)
				kept = true
				break
		if not kept:
			rest.append(lamp)
	for i: int in open:
		_target[i] = Vector4(INF, 0, 0, 0) if rest.is_empty() else rest.pop_back()


func _key(x: float, z: float) -> int:
	return int((z + WorldData.HALF) / 64.0) * 128 + int((x + WorldData.HALF) / 64.0)
