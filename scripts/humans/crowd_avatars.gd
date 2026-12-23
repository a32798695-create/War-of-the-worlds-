class_name CrowdAvatars
extends Node3D
## The pool of real characters. The nearest people of the crowd borrow one and give it back when they are far.

var pool: Array[CivAvatar] = []
var aside: CrowdAside

var _crowd: CrowdFear
var _looks: CrowdLooks
var _tuning: CrowdTuning
var _shown: Dictionary[int, CivAvatar] = {}
var _body_material: ShaderMaterial
var _head_material: ShaderMaterial
var _hair_material: ShaderMaterial
var _cast: CivCast
var _skin: Skin
var _fine := 6


func setup(cast: CivCast, crowd: CrowdFear, looks: CrowdLooks, tuning: CrowdTuning, body: ShaderMaterial, face: ShaderMaterial, hair: ShaderMaterial) -> void:
	_cast = cast
	_crowd = crowd
	_looks = looks
	_tuning = tuning
	_body_material = body
	_head_material = face
	_hair_material = hair
	for material: ShaderMaterial in [body, face, hair]:
		material.set_shader_parameter(&"people_palette", looks.palette)
	_skin = cast.make_skin()
	apply_settings()


func apply_settings() -> void:
	var share := float(Settings.gfx(&"crowd")) / 0.7
	var size := clampi(int(_tuning.avatars * share), 4, 24)
	_fine = clampi(int(_tuning.fine_avatars * share), 2, 12)
	while pool.size() > size:
		var last: CivAvatar = pool.pop_back()
		_shown.erase(last.person)
		last.queue_free()
	while pool.size() < size:
		var avatar := CivAvatar.new()
		avatar.name = "Person%d" % pool.size()
		add_child(avatar)
		avatar.setup(_cast, _skin, _body_material, _head_material, _hair_material)
		pool.append(avatar)


func shows(i: int) -> bool:
	return _shown.has(i)


func find(i: int) -> CivAvatar:
	return _shown.get(i)


## keys: people by distance, millimetres * 4096 + number. The nearest within `reach` get an avatar; one who
## has it keeps it a little longer, so that two people at the same distance do not take turns.
func choose(keys: PackedInt64Array, reach: float) -> void:
	var wanted: Dictionary[int, bool] = {}
	var room := pool.size()
	var count := mini(keys.size(), room + 3)
	for n in count:
		var i := int(keys[n] % 4096)
		if (keys[n] >> 12) * 0.001 > reach * 1.15:
			break
		if n < room - 2 or _shown.has(i):
			if wanted.size() < room:
				wanted[i] = true
	for i: int in _shown.keys():
		if not wanted.has(i):
			_shown[i].leave()
			_shown.erase(i)
	var rank := 0
	for i: int in wanted:
		var avatar: CivAvatar = _shown.get(i)
		if avatar == null:
			for free in pool:
				if free.person < 0:
					avatar = free
					break
			if avatar == null:
				break
			avatar.level = 0 if rank < _fine else 1
			avatar.show_person(i, _looks, _crowd, aside.of(i))
			_shown[i] = avatar
		else:
			avatar.set_level(0 if rank < _fine else 1, _looks)
		rank += 1


func update(delta: float, eye: Vector3) -> void:
	for avatar in pool:
		if avatar.person >= 0:
			avatar.update(delta, _crowd, eye, aside.wish_of(avatar.person))


## Somebody is no longer in the crowd.
func drop(i: int) -> void:
	if _shown.has(i):
		_shown[i].leave()
		_shown.erase(i)
