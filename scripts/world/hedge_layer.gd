class_name HedgeLayer
extends ViewLayer
## Hedges: pieces of two or three metres that the shader bends over the ground. Leaf cards
## close by, a simple body with the picture of the hedge up to a few hundred metres. (Their
## shadows are the strips of StructureLayer.)

const KINDS: Array[String] = ["hedge_field", "hedge", "hedge_low"]
const LENGTHS: Array[float] = [3.0, 3.0, 2.0]
const SLACK := 3.0

class Cell:
	extends RefCounted
	var at := PackedVector3Array()
	var kind := PackedByteArray()
	var rows := PackedFloat32Array()
	var box := AABB()

var world: ValleyWorld

## Kind * 2 + level.
var _lists: Array[WorldDrawList] = []
var _bodies: WorldDrawList
var _ring: WorldSectors
var _near: Array[Cell] = []
## Place in KINDS of each kind of fence, or -1.
var _which := PackedInt32Array()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = 64.0
	priority = 1.6
	slack = 40.0
	var scenario := world.get_world_3d().scenario
	var library := load(VegForest.PLANTS) as WorldMeshLibrary
	for name in KINDS:
		for level in 2:
			_lists.append(WorldDrawList.new(scenario, library.mesh(StringName("%s_0:%d" % [name, level])), world.materials.hedge if level == 0 else world.materials.hedge_mid))
	var body := _unit_body(library.mesh(&"hedge_field_0:2"))
	_bodies = WorldDrawList.new(scenario, body, world.materials.hedge_far)
	_ring = WorldSectors.new(scenario, body, world.materials.hedge_far)
	for name in world.kit.run_names:
		_which.append(KINDS.find(name))


## The far body of the field hedge, brought to unit size and to a picture of its own.
static func _unit_body(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		points[i] = points[i] / Vector3(3.0, 2.12, 0.62)
		uv[i] = Vector2(uv[i].x * 4.0, uv[i].y * 16.0 - 13.0)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh


func apply_settings() -> void:
	reach = world.levels.hedge_far + 14.0
	dirty = true


func wants(key: int) -> bool:
	var start: PackedInt32Array = world.data.tables["run_start"]
	var wide := StructureBuilder.wide(key)
	return start[wide + 1] > start[wide]


func build(key: int) -> Variant:
	var out := Cell.new()
	var start: PackedInt32Array = world.data.tables["run_start"]
	var rows: PackedFloat32Array = world.data.tables["run_data"]
	var wide := StructureBuilder.wide(key)
	var crushed := world.damage.cell(wide).crushed
	var from := corner(key)
	var low := INF
	var high := -INF
	for i in range(start[wide], start[wide + 1]):
		var o := i * 5
		var kind := _which[int(rows[o])]
		var x := rows[o + 1]
		var z := rows[o + 2]
		if kind < 0 or x < from.x or z < from.y or x >= from.x + cell or z >= from.y + cell:
			continue
		var c := cos(rows[o + 3])
		var s := sin(rows[o + 3])
		var l := rows[o + 4]
		var half := LENGTHS[kind] * l * 0.5
		var y := world.data.ground(x + c * half, z - s * half)
		low = minf(low, y)
		high = maxf(high, y)
		out.at.append(Vector3(x + c * half, y + 1.0, z - s * half))
		out.kind.append(kind)
		# Both sides and both ends fit together any way round: turned and mirrored at random, the
		# same sprigs do not come back every three metres.
		var way := int(ScatterLayer.roll(int(x * 8.0), int(z * 8.0), 5) * 4.0)
		var f := 1.0 if way & 1 else -1.0
		var g := 1.0 if way & 2 else -1.0
		var from_end := 0.0 if way & 1 else half * 2.0
		out.rows.append_array(PackedFloat32Array([f * c * l, 0, g * s, x + c * from_end, 0, 1, 0, 0, -f * s * l, 0, g * c, z - s * from_end,
				ScatterLayer.roll(int(x * 8.0), int(z * 8.0), 3), 0.0, crushed.get(i, 0.0), kind]))
	if not out.at.is_empty():
		out.box = AABB(Vector3(from.x - 3.0, low - 2.0, from.y - 3.0), Vector3(cell + 6.0, high - low + 7.0, cell + 6.0))
	return out


func gather_ring(view: WorldView) -> void:
	_near.clear()
	_ring.begin(view.eye)
	for key in order:
		var c := snapshot[key] as Cell
		if c.at.is_empty():
			continue
		var far := gap(view.eye, corner(key), cell)
		if far < world.levels.hedge_mid + WorldViewer.RING_STEP + SLACK:
			_near.append(c)
		elif far < world.levels.hedge_far + WorldViewer.RING_STEP:
			_ring.add(c.rows, c.box)
	_ring.finish()


func gather_view(view: WorldView) -> void:
	var levels := world.levels
	var fade := WorldMaterials.HEDGE_FADE + SLACK
	var near_to := pow(levels.hedge_near + SLACK, 2.0)
	var mid_from := pow(maxf(levels.hedge_near - fade, 0.0), 2.0)
	var mid_to := pow(levels.hedge_mid + SLACK, 2.0)
	var far_from := pow(levels.hedge_mid - fade, 2.0)
	var sets: Array[PackedFloat32Array] = []
	sets.resize(_lists.size())
	var bodies := PackedFloat32Array()
	for c in _near:
		if not view.sees(c.box.get_center(), c.box.size.length() * 0.5):
			continue
		for i in c.at.size():
			var p := c.at[i]
			if not view.sees(p, 2.6):
				continue
			var d := Vector2(p.x - view.eye.x, p.z - view.eye.z).length_squared()
			var row := c.rows.slice(i * WorldDrawList.WIDTH, (i + 1) * WorldDrawList.WIDTH)
			if d < near_to:
				sets[c.kind[i] * 2].append_array(row)
			if d < mid_to and d > mid_from:
				sets[c.kind[i] * 2 + 1].append_array(row)
			if d > far_from:
				bodies.append_array(row)
	var wide := levels.hedge_mid + cell * 1.5
	var box := AABB(view.eye - Vector3(wide, 90.0, wide), Vector3(wide * 2.0, 140.0, wide * 2.0))
	for i in sets.size():
		_lists[i].put(sets[i], box)
	_bodies.put(bodies, box)


func release() -> void:
	super.release()
	_near.clear()
	for list in _lists:
		list.free_all()
	_lists.clear()
	_bodies.free_all()
	_ring.free_all()
