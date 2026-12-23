class_name GrassField
extends ViewLayer
## The sward around the viewer: three rings of patches, each coarser than the one before.
## A patch only holds roots of blades; the shader asks the maps what grows there.

const MESHES := "res://models/world/veg/grass.res"
const NAMES: Array[String] = ["near", "middle", "far"]
const SIZES: Array[float] = [2.0, 4.0, 8.0]
## Ends of the rings as shares of the whole reach, and how much they overlap.
const ENDS: Array[float] = [0.18, 0.52, 1.0]
## Share of the baked blades that each ring needs at full density.
const DENSITY: Array[float] = [0.72, 1.0, 0.8]
const OVERLAP := 0.10
const SLACK := 2.5

var world: ValleyWorld

var _lists: Array[WorldDrawList] = []
var _materials: Array[ShaderMaterial] = []
var _share := -1.0


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	for i in NAMES.size():
		_materials.append(world.materials.create("grass"))


func apply_settings() -> void:
	var far := world.levels.grass
	for i in NAMES.size():
		var from := 0.0 if i == 0 else ENDS[i - 1]
		var fade := OVERLAP if i < 2 else 0.45
		_materials[i].set_shader_parameter(&"band", Vector4(-2.0 if i == 0 else (from - OVERLAP) * far, -1.0 if i == 0 else from * far, (ENDS[i] - fade) * far, ENDS[i] * far))
	if not is_equal_approx(_share, world.levels.grass_share):
		_share = world.levels.grass_share
		_plant()
	dirty = true


## The blades of the bakery are sorted by rank: a thinner sward is simply a shorter mesh.
func _plant() -> void:
	for list in _lists:
		list.free_all()
	_lists.clear()
	var library := load(MESHES) as WorldMeshLibrary
	for i in NAMES.size():
		var arrays := library.mesh(StringName(NAMES[i])).surface_get_arrays(0)
		var corners := 5 if i == 0 else 3
		var sides := 9 if i == 0 else 3
		var blades := int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / corners * _share * DENSITY[i])
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).slice(0, blades * corners)
		out[Mesh.ARRAY_TEX_UV] = (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).slice(0, blades * corners)
		out[Mesh.ARRAY_TEX_UV2] = (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).slice(0, blades * corners)
		out[Mesh.ARRAY_COLOR] = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).slice(0, blades * corners)
		out[Mesh.ARRAY_INDEX] = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).slice(0, blades * sides)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		_lists.append(WorldDrawList.new(world.get_world_3d().scenario, mesh, _materials[i]))
		_keep.append(mesh)


var _keep: Array[ArrayMesh] = []


func gather_view(view: WorldView) -> void:
	var far := world.levels.grass
	var eye := view.eye
	var low := world.data.ground(eye.x, eye.z)
	if eye.y - low > far:
		for list in _lists:
			list.put(PackedFloat32Array(), AABB())
		return
	for i in NAMES.size():
		var size := SIZES[i]
		var from := 0.0 if i == 0 else (ENDS[i - 1] - OVERLAP) * far - SLACK
		var to := ENDS[i] * far + SLACK
		var rows := PackedFloat32Array()
		var half := size * 0.5
		var n := int(to / size) + 1
		var cx := floori(eye.x / size)
		var cz := floori(eye.z / size)
		for dz in range(-n, n + 1):
			for dx in range(-n, n + 1):
				var x := (cx + dx) * size + half
				var z := (cz + dz) * size + half
				var d := Vector2(x - eye.x, z - eye.z).length()
				if d - size * 0.71 > to or d + size * 0.71 < from:
					continue
				var y := world.data.ground(x, z)
				if not view.sees(Vector3(x, y + 0.3, z), size * 0.75 + 0.5) or not _grows(x, z, half):
					continue
				# A quarter turn per patch hides that all of them are the same.
				match posmod((cx + dx) * 7 + (cz + dz) * 13, 4):
					0:
						rows.append_array(PackedFloat32Array([1, 0, 0, x - half, 0, 1, 0, 0, 0, 0, 1, z - half, 0, 0, 0, 0]))
					1:
						rows.append_array(PackedFloat32Array([0, 0, 1, x - half, 0, 1, 0, 0, -1, 0, 0, z + half, 0, 0, 0, 0]))
					2:
						rows.append_array(PackedFloat32Array([-1, 0, 0, x + half, 0, 1, 0, 0, 0, 0, -1, z + half, 0, 0, 0, 0]))
					_:
						rows.append_array(PackedFloat32Array([0, 0, -1, x + half, 0, 1, 0, 0, 1, 0, 0, z - half, 0, 0, 0, 0]))
		_lists[i].put(rows, AABB(Vector3(eye.x - to - 9.0, low - 40.0, eye.z - to - 9.0), Vector3(to * 2.0 + 18.0, 80.0, to * 2.0 + 18.0)))


## Whether there is anything but bare or paved ground.
func _grows(x: float, z: float, half: float) -> bool:
	var data := world.data
	for q: Vector2 in [Vector2(0, 0), Vector2(half, half), Vector2(-half, half), Vector2(half, -half), Vector2(-half, -half)]:
		var g := data.grass_at(x + q.x, z + q.y)
		if g > 0.03 and g < 1.1:
			return true
	return false


func release() -> void:
	super.release()
	for list in _lists:
		list.free_all()
	_lists.clear()
	_keep.clear()
