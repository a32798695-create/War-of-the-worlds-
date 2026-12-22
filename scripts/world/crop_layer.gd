class_name CropLayer
extends WorldLayer
## Fields of standing maize: 8 m patches on a grid that is turned to the direction of the
## field's rows. The shader folds away plants beyond the edge of the field.

const PATCH := 8.0

var world: ValleyWorld
var cells: Dictionary[int, Array] = {}

var _mesh: ArrayMesh
var _scenario := RID()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = 64.0
	reach = 215.0
	slack = 30.0
	priority = 1.4
	_scenario = world.get_world_3d().scenario
	_mesh = (load(GrassField.MESHES) as WorldMeshLibrary).mesh(&"maize")


func build(key: int) -> Variant:
	var data := world.data
	var at := corner(key)
	var found := false
	var spin := 0.0
	for r in range(2, 64, 6):
		for c in range(2, 64, 6):
			if data.land_at(at.x + c, at.y + r) == WorldData.Land.MAIZE:
				found = true
				spin = data.row_angle_at(at.x + c, at.y + r)
	var out: Array[Transform3D] = []
	if not found:
		return out
	# The rows of a patch run along its x axis.
	var u := Vector2(cos(spin), sin(spin))
	var v := Vector2(-u.y, u.x)
	var mid := at + Vector2(cell, cell) * 0.5
	var cu := roundi(mid.dot(u) / PATCH)
	var cv := roundi(mid.dot(v) / PATCH)
	var basis := Basis(Vector3(u.x, 0, u.y), Vector3.UP, Vector3(v.x, 0, v.y))
	for j in range(cv - 7, cv + 8):
		for i in range(cu - 7, cu + 8):
			var p := u * (i * PATCH) + v * (j * PATCH)
			if p.x < at.x or p.x >= at.x + cell or p.y < at.y or p.y >= at.y + cell:
				continue
			var grows := false
			for q: Vector2 in [Vector2.ZERO, Vector2(3.6, 3.6), Vector2(-3.6, 3.6), Vector2(3.6, -3.6), Vector2(-3.6, -3.6)]:
				grows = grows or data.land_at(p.x + q.x, p.y + q.y) == WorldData.Land.MAIZE
			if grows:
				out.append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
	return out


func commit(key: int, payload: Variant, _until: int) -> bool:
	var items: Array[RID] = []
	for place: Transform3D in payload as Array[Transform3D]:
		var rid := RenderingServer.instance_create2(_mesh.get_rid(), _scenario)
		var y := world.data.ground(place.origin.x, place.origin.z)
		RenderingServer.instance_set_layer_mask(rid, 1 << 1)
		RenderingServer.instance_set_transform(rid, place)
		RenderingServer.instance_set_custom_aabb(rid, AABB(Vector3(-5, y - 3.0, -5), Vector3(10, 9.0, 10)))
		RenderingServer.instance_geometry_set_material_override(rid, world.materials.maize.get_rid())
		items.append(rid)
	cells[key] = items
	return true


func drop(key: int) -> void:
	for rid: RID in cells.get(key, []):
		RenderingServer.free_rid(rid)
	cells.erase(key)
