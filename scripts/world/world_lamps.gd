class_name WorldLamps
extends Node3D
## Real light under the street lamps closest to the focus. All other lamps only glow.

const LAMPLIGHT := Color(1.0, 0.80, 0.56)

@export var pool_size := 10
@export var reach := 85.0
@export var energy := 16.0
## Darkness (0..1) at which the lamps come on.
@export var threshold := 0.35

var _spots: Dictionary[int, PackedVector4Array] = {}
var _lights: Array[OmniLight3D] = []
var _target := PackedVector3Array()
var _wait := 0.0


## lamps: x, y, z of the light source, w: 1 for the old lanterns.
func setup(lamps: PackedVector4Array) -> void:
	for lamp in lamps:
		var key := _key(lamp.x, lamp.z)
		var list: PackedVector4Array = _spots.get(key, PackedVector4Array())
		list.append(lamp)
		_spots[key] = list
	for i in pool_size:
		var light := OmniLight3D.new()
		light.omni_range = 17.0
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
		_target.append(Vector3(INF, 0, 0))


## A broken lamp gives no light any more.
func knock_out(at: Vector3) -> void:
	var key := _key(at.x, at.z)
	var list: PackedVector4Array = _spots.get(key, PackedVector4Array())
	for i in range(list.size() - 1, -1, -1):
		if Vector2(list[i].x - at.x, list[i].z - at.z).length() < 1.6:
			for k in _target.size():
				if _target[k].is_equal_approx(Vector3(list[i].x, list[i].y, list[i].z)):
					_target[k] = Vector3(INF, 0, 0)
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
		var wanted := energy * power if _target[i].x < INF else 0.0
		if not light.position.is_equal_approx(_target[i]) and _target[i].x < INF:
			# Fade out where it is before it moves on.
			wanted = 0.0
			if light.light_energy < 0.02:
				light.position = _target[i]
		light.light_energy = move_toward(light.light_energy, wanted, delta * 6.0)
		light.visible = light.light_energy > 0.01


func _choose(focus: Vector3, on: bool) -> void:
	var found: Array[Vector4] = []
	if on:
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				for lamp: Vector4 in _spots.get(_key(focus.x + dx * 64.0, focus.z + dz * 64.0), PackedVector4Array()):
					var d := Vector2(lamp.x - focus.x, lamp.z - focus.z).length()
					if d < reach:
						found.append(Vector4(lamp.x, lamp.y, lamp.z, d))
		found.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w < b.w)
		found.resize(mini(found.size(), _lights.size()))
	# Lights that already stand in the right place stay there.
	var open := range(_lights.size())
	var rest: Array[Vector3] = []
	for lamp in found:
		var at := Vector3(lamp.x, lamp.y, lamp.z)
		var kept := false
		for i: int in open:
			if _target[i].is_equal_approx(at):
				open.erase(i)
				kept = true
				break
		if not kept:
			rest.append(at)
	for i: int in open:
		_target[i] = Vector3(INF, 0, 0) if rest.is_empty() else rest.pop_back()


func _key(x: float, z: float) -> int:
	return int((z + WorldData.HALF) / 64.0) * 128 + int((x + WorldData.HALF) / 64.0)
