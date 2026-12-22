class_name TerrainRenderer
extends ViewLayer
## Draws the ground as a quadtree of identical patches around the camera: a few draw calls
## for the whole valley. The shader takes the heights from terrain_shown(), a pure function of
## the place, so patches of different size meet without cracks; the selection here only has
## to make sure that no patch is coarser than what the shader wants to show.

const SEGMENTS := 16
const LEAF := 32.0
const LEVELS := 8
const SLICES := 16
## The shader has gone over to the next level completely at this share of its distance.
const MORPHED := 0.94
## How far the camera may move before the patches follow.
const SLACK := 10.0
## Patches this close may lie in any direction.
const AROUND := 46.0

var world: ValleyWorld

var _bounds: Array[PackedFloat32Array] = []
var _near: WorldDrawList
var _ring: WorldSectors
var _holed: WorldDrawList
var _near_rows := PackedFloat32Array()
var _near_box := AABB()
var _holed_rows := PackedFloat32Array()
var _holed_box := AABB()
## Open holes: x, z, radius.
var _holes := PackedVector3Array()
var _eye := Vector3.ZERO
var _base := 64.0


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	# Lowest and highest ground, starting with 64 m squares.
	for i in int(world.data.tables["levels"]):
		_bounds.append(world.data.tables["bounds_%d" % i])
	var scenario := world.get_world_3d().scenario
	var mesh := patch(SEGMENTS)
	_near = WorldDrawList.new(scenario, mesh, world.materials.terrain, 1)
	_ring = WorldSectors.new(scenario, mesh, world.materials.terrain, 1, SLICES)
	_holed = WorldDrawList.new(scenario, mesh, world.materials.terrain_holed, 1)
	world.scars.ground_changed.connect(func(_at: Vector3, _radius: float) -> void: dirty = true)


func freeze() -> void:
	_base = world.levels.ground
	_holes = world.scars.open_holes()


func gather_ring(view: WorldView) -> void:
	_eye = view.eye
	_near_rows = PackedFloat32Array()
	_holed_rows = PackedFloat32Array()
	_ring.begin(_eye)
	var turn := int(_eye.x > 0.0) | int(_eye.z > 0.0) << 1
	for k in 4:
		var part := turn ^ k
		_visit(LEVELS - 1, part & 1, part >> 1)
	_ring.finish()
	_near.put(_near_rows, _near_box)
	_holed.put(_holed_rows, _holed_box)


## Nearest patches first, so that hills hide what lies behind them.
func _visit(level: int, ix: int, iz: int) -> void:
	var size := LEAF * (1 << level)
	var x0 := ix * size - WorldData.HALF
	var z0 := iz * size - WorldData.HALF
	var dx := maxf(maxf(x0 - _eye.x, _eye.x - x0 - size), 0.0)
	var dz := maxf(maxf(z0 - _eye.z, _eye.z - z0 - size), 0.0)
	var d := sqrt(dx * dx + dz * dz)
	if level > 0 and d < MORPHED * _base * (1 << (level - 1)) + SLACK:
		var turn := int(_eye.x > x0 + size * 0.5) | int(_eye.z > z0 + size * 0.5) << 1
		for k in 4:
			var part := turn ^ k
			_visit(level - 1, ix * 2 + (part & 1), iz * 2 + (part >> 1))
		return
	var wide := maxi(level - 1, 0)
	var cell_ := ((iz >> (1 if level == 0 else 0)) * (128 >> wide) + (ix >> (1 if level == 0 else 0))) * 2
	var low := _bounds[wide][cell_] - 32.0
	var box := AABB(Vector3(x0, low, z0), Vector3(size, _bounds[wide][cell_ + 1] + 34.0 - low, size))
	var row := PackedFloat32Array([size, 0, 0, x0, 0, 1, 0, 0, 0, 0, size, z0, 0, 0, 0, 0])
	for hole in _holes:
		if hole.x + hole.z > x0 and hole.x - hole.z < x0 + size and hole.y + hole.z > z0 and hole.y - hole.z < z0 + size:
			_holed_box = box if _holed_rows.is_empty() else _holed_box.merge(box)
			_holed_rows.append_array(row)
			return
	if d < AROUND:
		_near_box = box if _near_rows.is_empty() else _near_box.merge(box)
		_near_rows.append_array(row)
	else:
		_ring.add(row, box)


func patch_count() -> int:
	var n := _near.count + _holed.count
	for list in _ring.lists:
		n += list.count
	return n


func release() -> void:
	super.release()
	_near.free_all()
	_holed.free_all()
	_ring.free_all()


## Unit square with every cell split along the (x, z) to (x + 1, z + 1) diagonal.
static func patch(segments: int) -> ArrayMesh:
	var n := segments + 1
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for r in n:
		for c in n:
			vertices.append(Vector3(float(c) / segments, 0.0, float(r) / segments))
	for r in segments:
		for c in segments:
			var a := r * n + c
			indices.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
