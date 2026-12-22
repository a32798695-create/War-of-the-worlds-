class_name FarTreeLayer
extends WorldLayer
## Trees from the swap distance out to the horizon ring: one picture per tree, one
## MultiMesh per 256 m tile. Beyond that the terrain shader raises the woods as a canopy.

class Payload:
	var rows := PackedInt32Array()
	var buffer := PackedFloat32Array()
	var box := AABB()

class Tile:
	var rows := PackedInt32Array()
	var mesh: RID
	var item: RID

var world: ValleyWorld
var tiles: Dictionary[int, Tile] = {}

var _quad: ArrayMesh
var _scenario := RID()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = 256.0
	reach = 1300.0
	slack = 80.0
	priority = 3.0
	_scenario = world.get_world_3d().scenario
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	_quad = ArrayMesh.new()
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func build(key: int) -> Variant:
	var forest := world.forest
	var out := Payload.new()
	var at := corner(key)
	var cx := int((at.x + WorldData.HALF) / VegForest.CELL)
	var cz := int((at.y + WorldData.HALF) / VegForest.CELL)
	var low := INF
	var high := -INF
	for r in 4:
		for c in 4:
			var part := (cz + r) * VegForest.SIDE + cx + c
			if forest.start[part + 1] == forest.start[part]:
				continue
			var hurt := world.damage.cell(((cz + r) / 2) * 64 + (cx + c) / 2).trees
			for i in range(forest.start[part], forest.start[part + 1]):
				var row := forest.far_row[forest.kind_of(i)]
				if row < 0 or (hurt.has(i) and Vector2(hurt[i].x, hurt[i].z) != Vector2.ZERO):
					continue
				var p := forest.spot(i)
				var y := world.data.ground(p.x, p.y)
				low = minf(low, y)
				high = maxf(high, y)
				out.rows.append(i)
				out.buffer.append_array(PackedFloat32Array([1, 0, 0, p.x, 0, 1, 0, y, 0, 0, 1, p.y, row, forest.turn_of(i), hurt[i].y if hurt.has(i) else 0.0, forest.size_of(i)]))
	if not out.rows.is_empty():
		out.box = AABB(Vector3(at.x - 9.0, low - 2.0, at.y - 9.0), Vector3(cell + 18.0, high - low + 28.0, cell + 18.0))
	return out


func commit(key: int, payload: Variant, _until: int) -> bool:
	var p := payload as Payload
	var t := Tile.new()
	tiles[key] = t
	if p.rows.is_empty():
		return true
	t.rows = p.rows
	t.mesh = RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(t.mesh, _quad.get_rid())
	RenderingServer.multimesh_allocate_data(t.mesh, p.rows.size(), RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	RenderingServer.multimesh_set_buffer(t.mesh, p.buffer)
	RenderingServer.multimesh_set_custom_aabb(t.mesh, p.box)
	t.item = RenderingServer.instance_create2(t.mesh, _scenario)
	RenderingServer.instance_set_layer_mask(t.item, 1 << 1)
	RenderingServer.instance_set_custom_aabb(t.item, p.box)
	RenderingServer.instance_geometry_set_material_override(t.item, world.materials.impostor.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(t.item, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	return true


func drop(key: int) -> void:
	var t: Tile = tiles.get(key)
	if t == null:
		return
	tiles.erase(key)
	if t.item.is_valid():
		RenderingServer.free_rid(t.item)
		RenderingServer.free_rid(t.mesh)


## A tree has fallen (gone from the skyline) or burnt.
func change(row: int, fallen: bool, burn: float) -> void:
	var at := world.forest.spot(row)
	var t: Tile = tiles.get(int((at.y + WorldData.HALF) / cell) * side() + int((at.x + WorldData.HALF) / cell))
	if t == null or not t.mesh.is_valid():
		return
	var i := t.rows.find(row)
	if i < 0:
		return
	var c := RenderingServer.multimesh_instance_get_custom_data(t.mesh, i)
	RenderingServer.multimesh_instance_set_custom_data(t.mesh, i, Color(c.r, c.g, burn, 0.0 if fallen else c.a))
