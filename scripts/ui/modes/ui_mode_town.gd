class_name UiModeTown
extends Node3D
## The town of the mode page: one street of the kit's houses in full, side streets, and roofs beyond
## them that only the machine sees. build() puts it up a little in each picture; what takes longer
## to reckon (land, street, grass) a worker does meanwhile.

## Rows of houses: side of their street (-1 left, 1 right), x of that street, where along z they
## begin, metres between them, depth of the front gardens, names.
const ROWS: Array[Dictionary] = [
	{"side": 1, "x": 0.0, "z": 19.0, "gap": 0.0, "back": 0.0, "of": ["shop_c", "shop_a", "terrace_a", "terrace_a", "terrace_b", "shop_d"]},
	{"side": 1, "x": 0.0, "z": -36.0, "gap": 3.6, "back": 1.6, "of": ["villa_b", "cottage_a", "semi_a", "cottage_c"]},
	{"side": -1, "x": 0.0, "z": 25.0, "gap": 0.0, "back": 0.0, "of": ["pub_a", "terrace_b", "terrace_a", "terrace_a", "shop_b"]},
	{"side": -1, "x": 0.0, "z": -23.0, "gap": 3.2, "back": 1.8, "of": ["cottage_b", "villa_a", "cottage_c", "estate_a", "cottage_a"]},
	{"side": -1, "x": 44.0, "z": 4.0, "gap": 3.6, "back": 1.0, "of": ["estate_b", "cottage_c", "cottage_b", "estate_b", "cottage_a", "cottage_c", "estate_b"]},
	{"side": 1, "x": 44.0, "z": 14.0, "gap": 4.4, "back": 1.0, "of": ["cottage_a", "estate_b", "cottage_c", "cottage_b", "estate_b", "cottage_a"]},
	{"side": 1, "x": -46.0, "z": 0.0, "gap": 4.0, "back": 1.0, "of": ["cottage_c", "estate_b", "cottage_b", "cottage_a", "estate_b", "cottage_c"]},
	{"side": -1, "x": -46.0, "z": -34.0, "gap": 5.0, "back": 1.0, "of": ["cottage_b", "cottage_a", "estate_b"]},
]
## Things that stand by themselves: model, place, turn in degrees.
const THINGS: Array[Array] = [
	[&"church", Vector3(-66, 0, -6), 100.0],
	[&"car_b", Vector3(2.55, 0, -7.6), 1.5],
	[&"car_a", Vector3(-2.6, 0, -25.0), 180.0],
	[&"van", Vector3(2.55, 0, -44.0), 0.0],
	[&"post_box", Vector3(-4.35, 0.12, -4.4), 0.0],
	[&"bench", Vector3(5.35, 0.12, 2.6), 90.0],
	[&"litter_bin", Vector3(5.3, 0.12, -12.4), 0.0],
	[&"sign_bus", Vector3(-4.2, 0.12, -14.0), 90.0],
]
## The rest of the town, seen only from the hill: model, how many, and the box they are scattered in.
const FAR: Array[Array] = [
	[&"cottage_b", 16, Rect2(74, -84, 74, 110)], [&"estate_b", 14, Rect2(-150, -78, 60, 120)],
	[&"terrace_b", 18, Rect2(-104, 34, 220, 80)],
]
## Street lamps: x of the post, z. The arm reaches over the road.
const LAMPS: Array[Vector2] = [
	Vector2(4.1, 1.4), Vector2(-4.1, -19.0), Vector2(4.1, -36.0), Vector2(-4.1, -53.0), Vector2(4.1, -70.0), Vector2(-4.1, -87.0),
	Vector2(-4.1, 16.0), Vector2(48.1, -4.0), Vector2(48.1, -36.0), Vector2(48.1, -68.0), Vector2(-50.1, -10.0), Vector2(-50.1, -42.0), Vector2(-50.1, -74.0),
]
## Only the first ones give real light; the glow of the others is far away.
const LIT := 6
## Lamps of the streets nobody walks: only a point of light and the patch below it.
const FAR_LAMPS: Array[Vector2] = [
	Vector2(84, -70), Vector2(96, -30), Vector2(110, 8), Vector2(126, -62), Vector2(134, -12), Vector2(-100, -58), Vector2(-112, -18), Vector2(-124, 22), Vector2(-138, -44),
]
## Bushes and small trees of the gardens, and the box they stand in.
const BUSHES := 54
const GARDENS := Rect2(-150, -92, 300, 150)
## Long grass: how many at full growth, from and to how many metres from the camera behind the machine.
const TUFTS: Array[Vector3] = [Vector3(1100, 1.2, 13.0), Vector3(3600, 9.0, 58.0)]
## Numbers a MultiMesh keeps for each of them: a transform and four of its own.
const STRIDE := 16
@export var kit: Array[WorldMeshLibrary] = []
@export var structure: ShaderMaterial
@export var street: ShaderMaterial
@export var land: ShaderMaterial
@export var tuft: ShaderMaterial
@export var tuft_model: PackedScene
@export var bush: ShaderMaterial
@export var bush_model: PackedScene
@export var lamp_energy := 10.0

## Longest time in milliseconds that building may take of one picture.
var slice := 4.0
## Heads of the lamps without a light of their own, in this node's space.
var far_lamps := PackedVector3Array()

var _looks := PackedByteArray()
var _made := 0
var _since := 0
var _task := -1
## What the worker reckons: the surfaces of land and street, and the places of the grass.
var _reckoned: Array = []


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## foot: where the camera behind the machine stands, in this node's space.
func build(foot: Vector3) -> void:
	_since = Time.get_ticks_usec()
	_task = WorkerThreadPool.add_task(_reckon.bind(foot, clampf(float(Settings.gfx(&"vegetation")), 0.3, 1.3)))
	_looks.resize(128 * 4)
	for row in ROWS:
		await _row(row)
	for thing in THINGS:
		_put(thing[0], thing[1], deg_to_rad(thing[2]))
		await _breathe()
	for crowd in FAR:
		_scatter(crowd[0], crowd[1], crowd[2])
		await _breathe()
	_light_up()
	# One row of colours for each house (WorldStateMap).
	structure.set_shader_parameter(&"object_state", ImageTexture.create_from_image(Image.create_from_data(128, 1, false, Image.FORMAT_RGBA8, _looks)))
	await _breathe()
	_hedge()
	while _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
		await get_tree().process_frame
	if not is_inside_tree():
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for i in 2:
		_lay(_reckoned[i], [land, street][i])
		await _breathe()
	await _grow()
	_reckoned.clear()
	# What was not used of the kit need not stay in the memory of the phone.
	kit.clear()


## Let the picture go on when this one has had its share of time.
func _breathe() -> void:
	if Time.get_ticks_usec() - _since > slice * 1000.0 and is_inside_tree():
		await get_tree().process_frame
		_since = Time.get_ticks_usec()


func _mesh(model: StringName) -> ArrayMesh:
	for library in kit:
		if library.meshes.has(model):
			return library.mesh(model)
	return null


func _row(row: Dictionary) -> void:
	var z: float = row.z
	for model: String in row.of:
		var mesh := _mesh(StringName(model))
		if mesh == null:
			continue
		var box := mesh.get_aabb()
		var side: float = row.side
		# Fronts look to -Z in the kit; here they look at the street.
		var out: float = UiModeStreet.HALF + UiModeStreet.PAVEMENT + float(row.back) - box.position.z
		_put(StringName(model), Vector3(float(row.x) + side * out, 0.0, z - (box.end.x if side > 0.0 else -box.position.x)), side * PI * 0.5)
		z -= box.size.x + float(row.gap)
		await _breathe()


func _put(model: StringName, at: Vector3, turn: float) -> void:
	var mesh := _mesh(model)
	if mesh == null:
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = structure
	node.position = at
	node.rotation.y = turn
	# Wall, roof, trim, door: other numbers for every house, the same every time.
	var dice := RandomNumberGenerator.new()
	dice.seed = 311 + _made * 17
	var o := _made * 4
	_looks[o] = [0, 5, 1, 3, 6, 0, 9, 4][dice.randi() % 8] | (dice.randi() % 3) << 4
	_looks[o + 1] = [0, 0, 1, 2, 4][dice.randi() % 5] | (dice.randi() % 12) << 3
	_looks[o + 2] = dice.randi() & 255
	node.set_instance_shader_parameter(&"self_", Vector4(_made, 0, 0, 0))
	_made += 1
	add_child(node)


## Many of one house in one draw, turned to streets nobody walks.
func _scatter(model: StringName, count: int, place: Rect2) -> void:
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.mesh = _mesh(model)
	crowd.instance_count = count
	var dice := RandomNumberGenerator.new()
	dice.seed = count * 7
	var wide := ceili(sqrt(count * place.size.x / place.size.y))
	var deep := ceili(float(count) / wide)
	for i in count:
		var cell := Vector2(i % wide, i / wide) + Vector2(0.5, 0.5) + Vector2(dice.randf_range(-0.18, 0.18), dice.randf_range(-0.12, 0.12))
		var at := place.position + cell / Vector2(wide, deep) * place.size
		var turn := (dice.randi() % 2) * PI + dice.randf_range(-0.08, 0.08)
		crowd.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, UiModeGround.height(at.x, at.y) + 0.1, at.y)))
	_crowd(crowd, structure)


func _light_up() -> void:
	var head := WorldLamps.KINDS["lamp_street"][0] as Vector3
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.mesh = _mesh(&"lamp_street")
	crowd.instance_count = LAMPS.size()
	for i in LAMPS.size():
		var post := LAMPS[i]
		var turn := PI * 0.5 if fposmod(post.x + 22.0, 44.0) - 22.0 > 0.0 else -PI * 0.5
		var place := Transform3D(Basis(Vector3.UP, turn), Vector3(post.x, UiModeStreet.KERB, post.y))
		crowd.set_instance_transform(i, place)
		if i >= LIT:
			far_lamps.append(place * head)
			continue
		var light := OmniLight3D.new()
		light.position = place * head
		light.omni_range = WorldLamps.KINDS["lamp_street"][2]
		light.omni_attenuation = 1.25
		light.light_color = WorldLamps.LAMPLIGHT
		light.light_energy = lamp_energy
		light.light_specular = 0.35
		light.light_size = 0.12
		add_child(light)
	for post in FAR_LAMPS:
		far_lamps.append(Vector3(post.x, UiModeGround.height(post.x, post.y) + 5.9, post.y))
	_crowd(crowd, structure)


## What grows between the houses.
func _hedge() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 26
	var leaves := bush_model.instantiate()
	var hedge := MultiMesh.new()
	hedge.transform_format = MultiMesh.TRANSFORM_3D
	hedge.mesh = (leaves.find_child("Leaves") as MeshInstance3D).mesh
	hedge.instance_count = BUSHES
	leaves.free()
	for i in BUSHES:
		var at := Vector3.ZERO
		while absf(at.x) < 13.0:
			at = Vector3(dice.randf_range(GARDENS.position.x, GARDENS.end.x), 0.0, dice.randf_range(GARDENS.position.y, GARDENS.end.y))
		at.y = UiModeGround.height(at.x, at.z) - 2.2
		hedge.set_instance_transform(i, Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.6, 1.25)), at))
	_crowd(hedge, bush)


## Long grass in front of the camera behind the machine.
func _grow() -> void:
	# The model goes before the first wait: whoever leaves the game meanwhile would leave it behind.
	var source := tuft_model.instantiate()
	var parts := source.find_children("*", "MeshInstance3D", true, false)
	var clumps: Array[Mesh] = []
	for k in TUFTS.size():
		clumps.append((parts[k * 2] as MeshInstance3D).mesh)
	source.free()
	for k in TUFTS.size():
		var data: PackedFloat32Array = _reckoned[2 + k]
		var crowd := MultiMesh.new()
		crowd.transform_format = MultiMesh.TRANSFORM_3D
		crowd.use_custom_data = true
		crowd.mesh = clumps[k]
		crowd.instance_count = data.size() / STRIDE
		crowd.buffer = data
		_crowd(crowd, tuft)
		await _breathe()


func _crowd(crowd: MultiMesh, material: Material) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = crowd
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _lay(surface: Array, material: Material) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## On a worker, plain numbers only: the land, the street, and where every tuft of grass stands.
func _reckon(foot: Vector3, share: float) -> void:
	var out: Array = [UiModeGround.surface(), UiModeStreet.surface()]
	var dice := RandomNumberGenerator.new()
	dice.seed = 27
	for tufts in TUFTS:
		var data := PackedFloat32Array()
		var count := roundi(tufts.x * share)
		data.resize(count * STRIDE)
		for i in count:
			var away := lerpf(tufts.y, tufts.z, pow(dice.randf(), 1.25))
			var bearing := dice.randf_range(-0.80, 0.80)
			var x := foot.x + sin(bearing) * away
			var z := foot.z + cos(bearing) * away
			var turn := Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(1.15, 1.0, 1.15) * dice.randf_range(0.8, 1.5))
			var o := i * STRIDE
			for r in 3:
				data[o + r * 4] = turn.x[r]
				data[o + r * 4 + 1] = turn.y[r]
				data[o + r * 4 + 2] = turn.z[r]
			data[o + 3] = x
			data[o + 7] = UiModeGround.height(x, z)
			data[o + 11] = z
			data[o + 12] = dice.randf()
		out.append(data)
	_reckoned = out
