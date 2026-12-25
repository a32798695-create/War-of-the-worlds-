class_name UiModeStage
extends Node3D
## One evening seen from both sides, for the two cards of the mode page: a street of the town with
## somebody in it who has stopped, and the machine on the hillside above, its lamps going over the
## roofs. One camera stands behind the person, the other behind the machine.
##
## Everything is the game's own: houses, cars and lamps of the world's kit, one of the valley's
## people, the machine as the menu knows it, the real sky and weather. It needs no world around it.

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
## The rest of the town, seen only from the hill: model, and the box it is scattered in (x, z, x, z).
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
## Share of light the lamps' beams show in the evening air beyond what the machine gives them.
const BEAM_HAZE := 0.16
## The narrowest picture everything important still fits into, width by height, and how far the
## eye of each camera wanders about its place in metres.
const NARROW := 0.86
const WANDER: Array[Vector3] = [Vector3(0.16, 0.05, 0.22), Vector3(1.6, 0.35, 1.2)]

@export var houses: Array[WorldMeshLibrary] = []
@export var town: ShaderMaterial
@export var street: ShaderMaterial
@export var land: ShaderMaterial
@export var tuft: ShaderMaterial
@export var tuft_model: PackedScene
@export var bush: ShaderMaterial
@export var bush_model: PackedScene
@export var atmosphere: WeatherAtmosphere
@export var machine: HarrowDisplay
@export var person: Node3D
## Behind the person, and behind the machine.
@export var eyes: Array[Camera3D] = []
## Trees and whatever else has to be set down on the land.
@export var grounded: Array[Node3D] = []
@export var hour := 18.6
@export var look: StringName = &"fair"
@export var haze := 0.4
@export_range(0.0, 1.0) var wet := 0.55
@export var lamp_energy := 10.0

var _looks := PackedByteArray()
var _far_lamps := PackedVector3Array()
var _made := 0
var _clock := 0.0
var _rest: Array[Transform3D] = []
var _angle := PackedFloat32Array()
var _weather: WeatherProvider


func _enter_tree() -> void:
	# The machine asks the weather how far its lamps show in the haze.
	_weather = Game.weather
	Game.weather = atmosphere


func _exit_tree() -> void:
	if Game.weather == atmosphere:
		Game.weather = _weather


func _ready() -> void:
	# After the sky has said how dark it is: here the lamps are lit before the light has gone.
	process_priority = 10
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(4096, 0, 0, 2))
	_looks.resize(128 * 4)
	for node in grounded:
		node.position.y += height_at(node.position.x, node.position.z)
	for row in ROWS:
		_row(row)
	for thing in THINGS:
		_put(thing[0], thing[1], deg_to_rad(thing[2]))
	for crowd in FAR:
		_scatter(crowd[0], crowd[1], crowd[2])
	_lamps()
	_plain(UiModeGround.build(), land)
	_plain(UiModeStreet.build(), street)
	for eye in eyes:
		eye.position.y += height_at(eye.position.x, eye.position.z)
		_rest.append(eye.transform)
		_angle.append(eye.fov)
	_grow()
	town.set_shader_parameter(&"object_state", ImageTexture.create_from_image(Image.create_from_data(128, 1, false, Image.FORMAT_RGBA8, _looks)))
	atmosphere.clock_scale = 0.0
	atmosphere.set_weather(look, 0.0)


func _process(delta: float) -> void:
	_clock += delta
	atmosphere.set_time_of_day(hour)
	atmosphere.extra_mist = haze
	atmosphere.wetness = wet
	RenderingServer.global_shader_parameter_set(&"night_factor", 1.0)
	_sweep()
	_glow()


## Height of the ground for the feet of the machine, in stage space.
func height_at(x: float, z: float) -> float:
	return UiModeGround.height(x, z)


func look_from(which: int) -> void:
	eyes[which].make_current()


## Hold a camera of any viewport of this world where one of the two eyes is now. shape is the width
## of its picture by its height, lean -1..1 which way the player leans.
func film(which: int, camera: Camera3D, shape: float, lean := Vector2.ZERO) -> void:
	var rest := _rest[which]
	var far := WANDER[which]
	var t := _clock + which * 40.0
	var drift := Vector3(sin(t * 0.13) + lean.x * 1.3, sin(t * 0.19 + 1.0) - lean.y, cos(t * 0.097)) * far
	var turn := Basis.from_euler(Vector3(sin(t * 0.11) * 0.006 - lean.y * 0.010, sin(t * 0.083) * 0.010 - lean.x * 0.016, 0.0))
	camera.global_transform = global_transform * Transform3D(rest.basis * turn, rest.origin + rest.basis * drift)
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_angle[which]) * 0.5) * maxf(NARROW / maxf(shape, 0.1), 1.0)))


## The lamps go over the street and the roofs, each on a way of its own.
func _sweep() -> void:
	for i in 2:
		var t := _clock * (0.16 + 0.05 * i) + i * 2.1
		var at := Vector3(sin(t) * 26.0 + sin(t * 2.3) * 9.0, 0.0, -46.0 + sin(t * 0.63 + 1.0) * 44.0)
		machine.lamps.targets[i] = global_transform * at
		var pod := machine.rig.bone_transform(HarrowLamps.PODS[i])
		var from := pod.origin - pod.basis.z
		var length := minf(from.distance_to(machine.lamps.spots[i]) * 1.06, machine.config.beam_length)
		machine.fx.show_beam(from, pod.basis, length, length * machine.config.beam_spread, machine.config.lamp_color * 1.5, BEAM_HAZE)


## Points of light and the patches below them where no real light stands.
func _glow() -> void:
	for spot in _far_lamps:
		var up := global_transform * spot
		machine.fx.show_glow(up, 1.5, WorldLamps.LAMPLIGHT * 0.9, 0.4)
		machine.fx.show_glow(up - Vector3(0.0, 5.7, 0.0), 11.0, WorldLamps.LAMPLIGHT * 0.10, 0.2, 1.0)


func _mesh(model: StringName) -> ArrayMesh:
	for library in houses:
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


func _put(model: StringName, at: Vector3, turn: float) -> void:
	var mesh := _mesh(model)
	if mesh == null:
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = town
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
		crowd.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, height_at(at.x, at.y) + 0.1, at.y)))
	_crowd(crowd, town)


func _lamps() -> void:
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.mesh = _mesh(&"lamp_street")
	crowd.instance_count = LAMPS.size()
	for i in LAMPS.size():
		var post := LAMPS[i]
		var turn := PI * 0.5 if fposmod(post.x + 22.0, 44.0) - 22.0 > 0.0 else -PI * 0.5
		var place := Transform3D(Basis(Vector3.UP, turn), Vector3(post.x, UiModeStreet.KERB, post.y))
		crowd.set_instance_transform(i, place)
		if i < LIT:
			var light := OmniLight3D.new()
			light.position = place * (WorldLamps.KINDS["lamp_street"][0] as Vector3)
			light.omni_range = WorldLamps.KINDS["lamp_street"][2]
			light.omni_attenuation = 1.25
			light.light_color = WorldLamps.LAMPLIGHT
			light.light_energy = lamp_energy
			light.light_specular = 0.35
			light.light_size = 0.12
			add_child(light)
		else:
			_far_lamps.append(place * (WorldLamps.KINDS["lamp_street"][0] as Vector3))
	for post in FAR_LAMPS:
		_far_lamps.append(Vector3(post.x, height_at(post.x, post.y) + 5.9, post.y))
	_crowd(crowd, town)


func _crowd(crowd: MultiMesh, material: Material) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = crowd
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _plain(mesh: Mesh, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Long grass in front of the camera behind the machine, and what grows between the houses.
func _grow() -> void:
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
		at.y = height_at(at.x, at.z) - 2.2
		hedge.set_instance_transform(i, Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.6, 1.25)), at))
	_crowd(hedge, bush)
	var source := tuft_model.instantiate()
	var parts := source.find_children("*", "MeshInstance3D", true, false)
	var foot := eyes[1].position
	for k in 2:
		var crowd := MultiMesh.new()
		crowd.transform_format = MultiMesh.TRANSFORM_3D
		crowd.use_custom_data = true
		crowd.mesh = (parts[k * 2] as MeshInstance3D).mesh
		crowd.instance_count = roundi([1100, 3600][k] * clampf(float(Settings.gfx(&"vegetation")), 0.3, 1.3))
		for i in crowd.instance_count:
			var away: float = lerpf([1.2, 9.0][k], [13.0, 58.0][k], pow(dice.randf(), 1.25))
			var bearing := dice.randf_range(-0.80, 0.80)
			var at := Vector3(foot.x + sin(bearing) * away, 0.0, foot.z + cos(bearing) * away)
			at.y = height_at(at.x, at.z)
			var size := dice.randf_range(0.8, 1.5)
			crowd.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0, dice.randf() * TAU, 0)).scaled(Vector3(1.15, 1.0, 1.15) * size), at))
			crowd.set_instance_custom_data(i, Color(dice.randf(), 0, 0))
		_crowd(crowd, tuft)
	source.free()
