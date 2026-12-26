class_name InteriorBlaze
extends Node3D
## Fire in a house somebody is still in: flames at walls and windows in every room, smoke that hangs under the ceilings
## and comes down, the glow and the noise of it. Doors stay free, so there is always a way out.

const CARDS := 54
const SHADER := "res://shaders/interiors/interior_blaze.gdshader"
const NOISE := "res://textures/world/macro_noise.png"
const DOOR_FREE := 1.35            ## Metres round the middle of a door without flames.
const APART := 0.75
const GROWS := 0.09                ## Of the whole, in a second.
const BURNS := 100.0               ## Seconds with open flames once the house has been hit.
const FIRST := 0.05                ## A flame shows when this much burns, the last one when LAST does.
const LAST := 0.68
const GROWN := 0.22                ## As in the shader: this much later it is as tall as it gets.
const SMOKE := Color(0.070, 0.056, 0.046)
const GLOW := Color(1.0, 0.42, 0.12)

## Light of the flames, as the picture shows it.
var glow := Color.BLACK
## The four flames that matter most to the viewer: place in the world and strength.
var near := PackedVector4Array()
## Colour and thickness of the smoke, and what it leaves of the day.
var smoke := Color(0.0, 0.0, 0.0, 0.0)
var day_left := 1.0
## How much of it burns, 0 to 1.
var burnt := 0.0

var _heat := 0.0
var _thick := 0.0
var _age := 0.0
var _places := PackedVector3Array()
var _numbers := PackedFloat32Array()
var _material: ShaderMaterial


func _init(house: InteriorHouse) -> void:
	name = "Blaze"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near.resize(4)
	var random := RandomNumberGenerator.new()
	random.seed = house.row * 17 + 5
	_find_places(house, random)
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER)
	_material.set_shader_parameter(&"macro_noise", load(NOISE))
	_material.render_priority = 1
	var flames := MeshInstance3D.new()
	flames.mesh = _cards(random)
	flames.material_override = _material
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(flames)


func _ready() -> void:
	Sfx.attach(&"house_burning", self)


## The house has been hit, for the first time or again.
func feed(p_burnt: float) -> void:
	burnt = maxf(burnt, p_burnt)
	_age = 0.0


func step(delta: float, eye: Vector3) -> void:
	_age += delta
	var goal := burnt * (1.0 - smoothstep(BURNS * 0.7, BURNS, _age))
	_heat = move_toward(_heat, goal, GROWS * delta)
	_thick = move_toward(_thick, maxf(goal, burnt * 0.35), GROWS * delta)
	_material.set_shader_parameter(&"burning", _heat)
	var flicker := 0.80 + 0.13 * sin(_age * 11.0) * sin(_age * 7.3) + 0.07 * sin(_age * 23.0)
	glow = GLOW * (1.9 * flicker)
	smoke = SMOKE + GLOW * (0.07 * _heat * flicker)
	smoke.a = 0.62 * pow(_thick, 1.25)
	day_left = 1.0 - 0.6 * _thick
	_light_near(to_local(eye))


## Finds the four flames that light the place where the viewer is.
func _light_near(eye: Vector3) -> void:
	near.fill(Vector4.ZERO)
	var far := PackedFloat32Array([INF, INF, INF, INF])
	for i in _places.size():
		var grown := smoothstep(_numbers[i], _numbers[i] + GROWN, _heat)
		if grown <= 0.0:
			break
		var way := _places[i] - eye
		if absf(way.y) > 2.2:
			continue
		var worth := way.length_squared() / grown
		for k in 4:
			if worth < far[k]:
				far.insert(k, worth)
				var at := to_global(_places[i] + Vector3.UP * 0.6)
				near.insert(k, Vector4(at.x, at.y, at.z, grown))
				break
	near.resize(4)


## Where flames can climb: beside windows, where the curtains are, and along the walls, but not at doors and on the
## stairs. Every room gets its first one before any room gets its second.
func _find_places(house: InteriorHouse, random: RandomNumberGenerator) -> void:
	var plan := house.plan
	var choices: Array[PackedVector3Array] = []
	for room: Dictionary in plan.rooms:
		choices.append(PackedVector3Array())
	for p: Dictionary in plan.data["panes"]:
		if p["kind"] == "pane":
			var box: Array = plan.rooms[int(p["room"])]["box"]
			var middle := (InteriorPlan.vector(p["pts"][0]) + InteriorPlan.vector(p["pts"][1])) * 0.5
			choices[int(p["room"])].append(Vector3(clampf(middle.x, float(box[0]) + 0.2, float(box[1]) - 0.2), float(plan.rooms[int(p["room"])]["level"]) + 0.45, clampf(middle.z, float(box[2]) + 0.2, float(box[3]) - 0.2)))
	for i in plan.rooms.size():
		var box: Array = plan.rooms[i]["box"]
		for n in 26:
			var at := Vector3(random.randf_range(float(box[0]) + 0.1, float(box[1]) - 0.1), float(plan.rooms[i]["level"]), random.randf_range(float(box[2]) + 0.1, float(box[3]) - 0.1))
			if random.randf() < 0.5:
				at.x = float(box[random.randi() % 2]) * 0.985
			else:
				at.z = float(box[2 + random.randi() % 2]) * 0.985
			if plan.room_at(at + Vector3.UP * 0.3) == i and not plan.on_stairs(at + Vector3.UP * 0.5):
				choices[i].append(at)
	var left := true
	while left and _places.size() < CARDS:
		left = false
		for room in choices:
			while not room.is_empty() and _places.size() < CARDS:
				var at := room[0]
				room.remove_at(0)
				if _is_free(plan, at):
					_places.append(at)
					left = true
					break
	for i in _places.size():
		_numbers.append(lerpf(FIRST, LAST, float(i) / _places.size()))


func _is_free(plan: InteriorPlan, at: Vector3) -> bool:
	for d: Dictionary in plan.doors:
		var way := InteriorPlan.vector(d["middle"]) - at
		if absf(way.y) < 2.0 and Vector2(way.x, way.z).length() < DOOR_FREE:
			return false
	for other in _places:
		if other.distance_to(at) < APART:
			return false
	return true


func _cards(random: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _places.size():
		var size := Vector2(random.randf_range(1.0, 1.6), random.randf_range(1.5, 2.5))
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			tool.set_color(Color(0.0, 0.0, _numbers[i]))
			tool.set_uv(Vector2(corner.x, 1.0 - corner.y))
			tool.set_uv2(Vector2((corner.x - 0.5) * size.x, corner.y * size.y))
			tool.add_vertex(_places[i])
	var mesh := tool.commit()
	mesh.custom_aabb = AABB(Vector3(-14.0, -1.0, -14.0), Vector3(28.0, 12.0, 28.0))
	return mesh
