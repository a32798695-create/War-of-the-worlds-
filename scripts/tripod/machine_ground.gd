class_name MachineGround
extends Node3D
## The ground of one emergence: the mesh that tears open, the marks around it, and
## what the terrain is told about both.
##
## What it shows depends only on the strikes so far and the seconds into the rise,
## so an event can begin anywhere. Cracks and streaks lie on the terrain while
## lightning strikes. With the last flash the terrain opens a hole and this mesh
## takes its place, looking just the same; from then on it can sag, heave and fall.
## At the end the shaft fills up to the very crater the terrain has been given, and
## the terrain takes over again. The node stands at the site, turned with it.

## The hole in the terrain, metres. The mesh is made for this size.
const RADIUS := 24.0
const DEPTH := 9.0
const RIM := 2.0
## The terrain crater grows in steps, because every one costs the world some work.
const SHAPE_FROM := 14.0
const SHAPE_UNTIL := 58.0
const SHAPE_EVERY := 2.0
## The shaft fills up, then the terrain shows the crater itself.
const SETTLE_FROM := 99.0
const CLOSE_AT := 114.0
## Samples of the undisturbed terrain, on its own two metre lattice.
const SAMPLES := 62
const SPACING := 2.0
const BOWL_STEPS := 13
## The body strikes the lid from below before it breaks: moment and strength.
const BLOWS: Array[Vector2] = [Vector2(0.5, 1.0), Vector2(4.6, 0.55), Vector2(8.1, 0.65), Vector2(11.0, 0.75), Vector2(13.5, 0.9)]
const _ALBEDO := "res://textures/world/ground_albedo.webp"
const _RELIEF := "res://textures/world/ground_normal.webp"

@export var ground_material: ShaderMaterial
@export var marks_material: ShaderMaterial
## Beyond this distance the simple mesh is enough.
@export var near_distance := 170.0

## World position of the site on the undisturbed ground.
var site := Vector3.ZERO
## Height by which the edge of the crater has risen so far.
var rim := 0.0

var _materials: Array[ShaderMaterial] = []
var _near: MeshInstance3D
var _far: MeshInstance3D
var _marks: MeshInstance3D
var _land := PackedFloat32Array()
var _rows := 0
var _origin := Vector2.ZERO
var _hole := -1
var _shaped := -1.0
var _open := false
var _closed := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_near = $Model/Near
	_far = $Model/Far
	_marks = $Model/Marks
	_materials = [ground_material.duplicate() as ShaderMaterial, marks_material.duplicate() as ShaderMaterial]
	if ResourceLoader.exists(_ALBEDO) and ResourceLoader.exists(_RELIEF):
		_materials[0].set_shader_parameter(&"ground_albedo", load(_ALBEDO))
		_materials[0].set_shader_parameter(&"ground_normal", load(_RELIEF))
	for mesh: MeshInstance3D in [_near, _far, _marks]:
		mesh.material_override = _materials[1] if mesh == _marks else _materials[0]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.custom_aabb = AABB(Vector3(-62.0, -45.0, -62.0), Vector3(124.0, 75.0, 124.0))
		mesh.visible = false
	_near.visibility_range_end = near_distance
	_far.visibility_range_begin = near_distance
	_far.visibility_range_end = 1300.0
	_marks.visibility_range_end = 450.0


## Stand at a site. The terrain still has to be read, see read_land().
func setup(at: Vector3, yaw: float) -> void:
	var world := Game.world
	site = Vector3(at.x, world.get_height(at.x, at.z), at.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), site)
	# The marks lie on the lattice of the terrain, which does not turn with the site.
	var middle := Vector2(snappedf(at.x, SPACING), snappedf(at.z, SPACING))
	_marks.global_transform = Transform3D(Basis.IDENTITY, Vector3(middle.x, site.y, middle.y))
	_origin = middle - Vector2.ONE * SPACING * floorf(SAMPLES * 0.5)
	_land.resize(SAMPLES * SAMPLES)
	_rows = 0
	var frame := Vector4(_origin.x, _origin.y, 1.0 / (SPACING * SAMPLES), 0.5 / SAMPLES)
	for material in _materials:
		material.set_shader_parameter(&"height_frame", frame)
		material.set_shader_parameter(&"site", Vector4(site.x, site.z, cos(yaw), sin(yaw)))
	var layer := _layer_of(world.get_surface(at.x, at.z))
	_materials[0].set_shader_parameter(&"surface_layer", int(layer.x))
	_materials[0].set_shader_parameter(&"surface_tile", layer.y)


## Read some lines of the undisturbed terrain; true once it is complete. Must be
## done before the ground opens.
func read_land(lines := SAMPLES) -> bool:
	if _rows >= SAMPLES:
		return true
	var world := Game.world
	for k in mini(lines, SAMPLES - _rows):
		var z := _origin.y + _rows * SPACING
		for i in SAMPLES:
			_land[_rows * SAMPLES + i] = world.get_height(_origin.x + i * SPACING, z) - site.y
		_rows += 1
	if _rows < SAMPLES:
		return false
	var image := Image.create_from_data(SAMPLES, SAMPLES, false, Image.FORMAT_RF, _land.to_byte_array())
	image.convert(Image.FORMAT_RH)  # half floats, because phones cannot filter whole ones
	var texture := ImageTexture.create_from_image(image)
	for material in _materials:
		material.set_shader_parameter(&"height_map", texture)
	return true


## Height of the undisturbed terrain over the site.
func land_at(x: float, z: float) -> float:
	var gx := clampf((x - _origin.x) / SPACING, 0.0, SAMPLES - 1.001)
	var gz := clampf((z - _origin.y) / SPACING, 0.0, SAMPLES - 1.001)
	var i := int(gz) * SAMPLES + int(gx)
	var fx := gx - floorf(gx)
	var fz := gz - floorf(gz)
	return lerpf(lerpf(_land[i], _land[i + 1], fx), lerpf(_land[i + SAMPLES], _land[i + SAMPLES + 1], fx), fz)


## The lightning: `strikes` have come down, the last one `since` seconds ago.
func show_strikes(strikes: int, since: float) -> void:
	if not read_land():
		return
	var grown := maxf(strikes - 1 + smoothstep(0.0, 1.4, since), 0.0) / EmergenceProfile.STRIKE_COUNT
	_near.visible = strikes > 0
	_far.visible = false
	_marks.visible = strikes > 0
	_show(-1000.0, strikes, since, 0.52 * pow(grown, 0.7), 0.6 + 1.3 * exp(-since * 0.6), 0.0)


## The wait (seconds below zero), the rise, and the crater after it.
func show_time(seconds: float, tremor: float, body_height: float) -> void:
	read_land()
	if not _open:
		_open_ground()
	_shape(seconds)
	if seconds >= CLOSE_AT and not _closed:
		close()
	_near.visible = true
	_far.visible = true
	_marks.visible = true
	var ember := 1.0
	var front := 0.5
	if seconds < 0.0:
		# The glow breathes, deeper every time, and almost dies before the end.
		var far_along := 1.0 + seconds / EmergenceProfile.WAIT_SECONDS
		var breath := 0.5 - 0.5 * cos(TAU * seconds / lerpf(11.0, 7.0, far_along))
		ember = lerpf(0.30, 0.16, far_along) + breath * lerpf(0.35, 0.75, far_along) + 1.1 * exp(-(seconds + EmergenceProfile.WAIT_SECONDS) * 0.35)
		ember *= 1.0 - 0.85 * smoothstep(-14.0, -7.0, seconds)
		front = 0.5 + 0.13 * far_along
	else:
		ember = 0.08 + 1.35 * smoothstep(0.0, 5.0, seconds) - 0.75 * smoothstep(22.0, 56.0, seconds) - 0.62 * smoothstep(74.0, 116.0, seconds)
		# Every blow from below lets the light flare up in the cracks.
		ember += 3.2 * jolt(seconds)
		front = 0.63 + 0.42 * smoothstep(0.0, 34.0, seconds)
	_show(seconds, EmergenceProfile.STRIKE_COUNT, 100.0, front, ember, tremor)
	var ground := _materials[0]
	ground.set_shader_parameter(&"settle", smoothstep(SETTLE_FROM, CLOSE_AT - 0.5, seconds))
	ground.set_shader_parameter(&"closed", smoothstep(CLOSE_AT, HarrowRise.SECONDS - 0.5, seconds) if _closed else 0.0)
	ground.set_shader_parameter(&"jolt", jolt(seconds))
	ground.set_shader_parameter(&"under", light_below(seconds))
	ground.set_shader_parameter(&"under_depth", clampf(6.0 - body_height, 7.0, 24.0))


## The point on the land so far from the middle of the site.
func spot(away: Vector3) -> Vector3:
	var at := site + away
	at.y = site.y + land_at(at.x, at.z)
	return at


## How far a blow of the body from below throws the lid up, above its slow swelling,
## in metres.
static func jolt(seconds: float) -> float:
	var sum := 0.0
	for blow in BLOWS:
		var age := seconds - blow.x
		if age > 0.0 and age < 6.0:
			sum += 0.36 * blow.y * (1.0 - exp(-age * 10.0)) * exp(-age * 1.5)
	return sum


## Brightness of the light that shines up the shaft, 0..1.
static func light_below(seconds: float) -> float:
	var flicker := 0.86 + 0.14 * sin(seconds * 5.3) * sin(seconds * 3.1 + 1.0)
	return smoothstep(5.0, 22.0, seconds) * (1.0 - 0.45 * smoothstep(78.0, 96.0, seconds)) * (1.0 - 0.4 * smoothstep(107.0, 119.5, seconds)) * flicker


func _show(now: float, strikes: float, since: float, front: float, ember: float, tremor: float) -> void:
	for material in _materials:
		material.set_shader_parameter(&"now", now)
		material.set_shader_parameter(&"strikes", strikes)
		material.set_shader_parameter(&"since", since)
		material.set_shader_parameter(&"front", front)
		material.set_shader_parameter(&"ember", ember)
		material.set_shader_parameter(&"tremor", tremor)


# --- The terrain -------------------------------------------------------------------------
func _open_ground() -> void:
	_open = true
	Game.world.apply_impact(site, RADIUS, 1.0, &"emergence")
	_hole = Game.world.open_ground(site, RADIUS)
	_materials[1].set_shader_parameter(&"inner", RADIUS - 0.05 if _hole >= 0 else 0.0)
	_measure()


## Deepen the terrain's own crater along with what one sees.
func _shape(seconds: float) -> void:
	var step := clampf(floorf(seconds / SHAPE_EVERY) * SHAPE_EVERY, 0.0, SHAPE_UNTIL)
	if step <= _shaped or step < SHAPE_FROM or _hole < 0:
		return
	_shaped = step
	Game.world.set_crater(_hole, DEPTH * smoothstep(SHAPE_FROM, 44.0, step), RIM * smoothstep(SHAPE_FROM, SHAPE_UNTIL, step))
	_measure()


## See what the terrain made of it: every world shapes its craters its own way.
func _measure() -> void:
	var world := Game.world
	var bowl := PackedFloat32Array()
	var out := global_basis.x
	for i in BOWL_STEPS:
		var at := site + out * minf(i * SPACING, RADIUS - 0.2)
		bowl.append(world.get_height(at.x, at.z) - site.y - land_at(at.x, at.z))
	var edge := site + out * (RADIUS + 0.4)
	rim = maxf(world.get_height(edge.x, edge.z) - site.y - land_at(edge.x, edge.z), 0.0)
	_materials[0].set_shader_parameter(&"bowl", bowl)
	for material in _materials:
		material.set_shader_parameter(&"rim", rim)


## True while the terrain has a hole here.
func is_open() -> bool:
	return _hole >= 0


## True once the terrain has its final crater.
func is_shaped() -> bool:
	return _shaped >= SHAPE_UNTIL


## Give the hole back: the terrain shows the crater from now on.
func close() -> void:
	_closed = true
	if _hole >= 0:
		Game.world.close_ground(_hole)
		_hole = -1


func _layer_of(surface: WorldProvider.Surface) -> Vector2:
	match surface:
		WorldProvider.Surface.FOREST:
			return Vector2(2.0, 2.6)
		WorldProvider.Surface.FIELD:
			return Vector2(7.0, 2.6)
		WorldProvider.Surface.DIRT, WorldProvider.Surface.SAND:
			return Vector2(4.0, 2.8)
		WorldProvider.Surface.ROCK:
			return Vector2(13.0, 3.6)
		WorldProvider.Surface.GRAVEL, WorldProvider.Surface.ASPHALT, WorldProvider.Surface.CONCRETE:
			return Vector2(6.0, 1.8)
	return Vector2(1.0, 3.0)
