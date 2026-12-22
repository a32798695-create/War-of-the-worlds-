class_name ScatterLayer
extends WorldLayer
## Undergrowth that needs no table: a rule looks at the land around each jittered grid point
## and decides whether a fern, a reed clump, heather or a boulder grows there. The result
## depends only on the place, so a cell always comes back the same.

class Payload:
	var kinds := PackedInt32Array()
	var buffers: Array[PackedFloat32Array] = []
	var box := AABB()

class Cell:
	var meshes: Array[RID] = []
	var items: Array[RID] = []

var world: ValleyWorld
var models: Array[ArrayMesh] = []
var material: ShaderMaterial
var casts := false
var cells: Dictionary[int, Cell] = {}
## func(x, z, roll, roll2) -> int: index of the model, or -1.
var rule := Callable()
## Size range per model.
var sizes: Array[Vector2] = []
var spacing := 1.6
var sink := 0.03
## Share of the plants that is kept (graphics setting "vegetation").
var amount := 1.0

var _scenario := RID()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	_scenario = world.get_world_3d().scenario


static func roll(x: int, z: int, salt: int) -> float:
	var h := (x * 374761393 + z * 668265263 + salt * 2147483647) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	return ((h ^ (h >> 16)) & 0xffffff) / 16777216.0


func build(key: int) -> Variant:
	var out := Payload.new()
	var at := corner(key)
	var n := int(cell / spacing)
	var slot: Dictionary[int, int] = {}
	var low := INF
	var high := -INF
	var ground := world.ground
	for r in n:
		for c in n:
			var ix := int(at.x / spacing) + c
			var iz := int(at.y / spacing) + r
			if roll(ix, iz, 9) > amount:
				continue
			var x := at.x + (c + 0.1 + 0.8 * roll(ix, iz, 1)) * spacing
			var z := at.y + (r + 0.1 + 0.8 * roll(ix, iz, 2)) * spacing
			var kind: int = rule.call(x, z, roll(ix, iz, 3), roll(ix, iz, 4))
			if kind < 0 or ground.paved(x, z) != WorldGround.Paved.NONE:
				continue
			var y := world.data.ground(x, z)
			low = minf(low, y)
			high = maxf(high, y)
			if not slot.has(kind):
				slot[kind] = out.kinds.size()
				out.kinds.append(kind)
				out.buffers.append(PackedFloat32Array())
			var s := lerpf(sizes[kind].x, sizes[kind].y, roll(ix, iz, 5))
			var a := roll(ix, iz, 6) * TAU
			var co := cos(a) * s
			var si := sin(a) * s
			out.buffers[slot[kind]].append_array(PackedFloat32Array([co, 0, si, x, 0, s, 0, y - sink * s, -si, 0, co, z, roll(ix, iz, 7), 0, 0, 0]))
	if not out.kinds.is_empty():
		out.box = AABB(Vector3(at.x - 2.0, low - 1.0, at.y - 2.0), Vector3(cell + 4.0, high - low + 5.0, cell + 4.0))
	return out


func commit(key: int, payload: Variant, _until: int) -> bool:
	var p := payload as Payload
	var c := Cell.new()
	cells[key] = c
	for i in p.kinds.size():
		var mm := RenderingServer.multimesh_create()
		RenderingServer.multimesh_set_mesh(mm, models[p.kinds[i]].get_rid())
		RenderingServer.multimesh_allocate_data(mm, p.buffers[i].size() / 16, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
		RenderingServer.multimesh_set_buffer(mm, p.buffers[i])
		RenderingServer.multimesh_set_custom_aabb(mm, p.box)
		var rid := RenderingServer.instance_create2(mm, _scenario)
		RenderingServer.instance_set_layer_mask(rid, 1 << 1)
		RenderingServer.instance_set_custom_aabb(rid, p.box)
		RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_ON if casts else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		c.meshes.append(mm)
		c.items.append(rid)
	return true


func drop(key: int) -> void:
	var c: Cell = cells.get(key)
	if c == null:
		return
	cells.erase(key)
	for rid in c.items + c.meshes:
		RenderingServer.free_rid(rid)


## Presses plants flat around a point.
func crush(position: Vector3, radius: float) -> void:
	for cz in range(int((position.z - radius + WorldData.HALF) / cell), int((position.z + radius + WorldData.HALF) / cell) + 1):
		for cx in range(int((position.x - radius + WorldData.HALF) / cell), int((position.x + radius + WorldData.HALF) / cell) + 1):
			var c: Cell = cells.get(cz * side() + cx)
			if c == null:
				continue
			for mm in c.meshes:
				for i in RenderingServer.multimesh_get_instance_count(mm):
					var at := RenderingServer.multimesh_instance_get_transform(mm, i).origin
					if Vector2(at.x - position.x, at.z - position.z).length() < radius:
						var q := RenderingServer.multimesh_instance_get_custom_data(mm, i)
						RenderingServer.multimesh_instance_set_custom_data(mm, i, Color(q.r, 1.0, 0, 0))
