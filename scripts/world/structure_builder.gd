class_name StructureBuilder
extends RefCounted
## Merges everything built that stands in one 64 m cell into a single mesh with two levels
## of detail. Runs in worker threads.
##
## Vertices carry who they belong to (CUSTOM0: object row in two bytes, flags, random number)
## and their tint (CUSTOM1); finish and damage come from WorldStateMap in the shader.

const CELL := 64.0
const SIDE := 128
const NOBODY := 0xffff
## Spot of a thing that no longer stands in its cell: no viewer is ever close to it.
const NOWHERE := Vector4(0, 0, 0, -1e6)
## Flags.
const FOLLOWS_GROUND := 1
const DEAD := 2
## Stays in sight while the house it is made of sinks into it.
const RUIN := 4
## Fences that throw a shadow worth drawing: [half thickness is ignored], height from the kit.
const SHADY: Array[String] = ["panel", "wall_stone", "wall_low", "wall_brick", "wall_field", "hedge", "hedge_low", "hedge_field"]
const HEDGE_HEIGHT: Dictionary[String, float] = {"hedge": 1.75, "hedge_low": 0.95, "hedge_field": 2.0}

## Merged arrays of one surface.
class Pool:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tag := PackedInt32Array()
	var tint := PackedInt32Array()
	var near := PackedInt32Array()
	var far := PackedInt32Array()

	func add(part: Dictionary, place: Transform3D, turn: Transform3D, who: int, into: PackedInt32Array) -> int:
		var base := pos.size()
		var points: PackedVector3Array = part["pos"]
		pos.append_array(place * points)
		nrm.append_array(turn * (part["nrm"] as PackedVector3Array))
		uv.append_array(part["uv"])
		uv2.append_array(part["uv2"])
		tint.append_array(part["tint"])
		var mark := PackedInt32Array()
		mark.resize(points.size())
		mark.fill(who)
		tag.append_array(mark)
		link(part, base, into)
		return base

	func link(part: Dictionary, base: int, into: PackedInt32Array) -> void:
		var index: PackedInt32Array = part["idx"]
		var at := into.size()
		into.resize(at + index.size())
		for i in index.size():
			into[at + i] = index[i] + base

	## For the material of single objects, which reads the tint from the vertex colour.
	func to_single() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var colors := PackedColorArray()
		var bytes := tint.to_byte_array()
		colors.resize(tint.size())
		for i in tint.size():
			colors[i] = Color8(bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2], bytes[i * 4 + 3])
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = near
		var lods := {}
		if far.size() < near.size():
			lods[1.0] = far
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		return mesh

	func to_mesh() -> ArrayMesh:
		if pos.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_CUSTOM0] = tag.to_byte_array()
		arrays[Mesh.ARRAY_CUSTOM1] = tint.to_byte_array()
		arrays[Mesh.ARRAY_INDEX] = near if not near.is_empty() else far
		var lods := {}
		if not near.is_empty() and not far.is_empty() and far.size() < near.size():
			lods[1.0] = far
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		return mesh

class Payload:
	var solid: ArrayMesh
	var lace: ArrayMesh
	var strips: ArrayMesh
	var box := AABB()
	## Objects of the cell: row, and place in space with the radius in w.
	var rows := PackedInt32Array()
	var spots := PackedVector4Array()
	var occluder_points := PackedVector3Array()
	var occluder_faces := PackedInt32Array()

var world: ValleyWorld
## Object rows by 64 m cell.
var rows_of: Dictionary[int, PackedInt32Array] = {}


## Worker thread, once.
func load_all(p_world: ValleyWorld) -> void:
	world = p_world
	var xform: PackedFloat32Array = world.data.tables["object_xform"]
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	for i in kinds.size():
		if world.kit.resident[kinds[i]]:
			continue
		var key := cell_of(xform[i * 12 + 3], xform[i * 12 + 11])
		var list: PackedInt32Array = rows_of.get(key, PackedInt32Array())
		list.append(i)
		rows_of[key] = list


static func cell_of(x: float, z: float) -> int:
	return clampi(int((z + WorldData.HALF) / CELL), 0, SIDE - 1) * SIDE + clampi(int((x + WorldData.HALF) / CELL), 0, SIDE - 1)


## Cell of the 128 m tables and of WorldDamage that a cell lies in.
static func wide(key: int) -> int:
	return key / SIDE / 2 * 64 + key % SIDE / 2


func place_of(row: int) -> Transform3D:
	var x: PackedFloat32Array = world.data.tables["object_xform"]
	var o := row * 12
	return Transform3D(Vector3(x[o], x[o + 4], x[o + 8]), Vector3(x[o + 1], x[o + 5], x[o + 9]), Vector3(x[o + 2], x[o + 6], x[o + 10]), Vector3(x[o + 3], x[o + 7], x[o + 11]))


## Whether a point lies within the walls of a building.
func covers(x: float, z: float, row: int) -> bool:
	var size: PackedFloat32Array = world.data.tables["kind_size"]
	var k := (world.data.tables["object_kind"] as PackedInt32Array)[row] * 4
	var at := place_of(row).affine_inverse() * Vector3(x, 0.0, z)
	return absf(at.x) < size[k] * 0.5 + 0.2 and absf(at.z) < size[k + 1] * 0.5 + 0.2


func build(key: int) -> Payload:
	var out := Payload.new()
	var damage := world.damage.cell(wide(key))
	var origin := Vector3(key % SIDE * CELL - WorldData.HALF, 0.0, key / SIDE * CELL - WorldData.HALF)
	var solid := Pool.new()
	var lace := Pool.new()
	out.rows = rows_of.get(key, PackedInt32Array())
	var shade := PackedVector3Array()
	_objects(out, damage, origin, solid, shade)
	_runs(key, damage, origin, solid, lace, shade)
	if not shade.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = shade
		out.strips = ArrayMesh.new()
		out.strips.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.solid = solid.to_mesh()
	out.lace = lace.to_mesh()
	var span := world.height_span(Vector2(origin.x, origin.z), CELL)
	for mesh: ArrayMesh in [out.solid, out.lace]:
		if mesh != null:
			var b := mesh.get_aabb()
			out.box = b if out.box.size == Vector3.ZERO else out.box.merge(b)
	# Fences store heights over the ground.
	var low := minf(out.box.position.y, span.x) - 4.0 if out.box.position.y > 0.5 else span.x - 4.0
	var high := maxf(out.box.end.y, span.y + 4.0)
	out.box = AABB(Vector3(out.box.position.x - 1.0, low, out.box.position.z - 1.0), Vector3(out.box.size.x + 2.0, high - low, out.box.size.z + 2.0))
	_occluder(origin, out, damage.fallen.keys())
	return out


## Only the part of build() that hides what is behind the houses; quick enough for the main thread.
func shade(key: int) -> Payload:
	var out := Payload.new()
	var origin := Vector3(key % SIDE * CELL - WorldData.HALF, 0.0, key / SIDE * CELL - WorldData.HALF)
	_occluder(origin, out, world.damage.cell(wide(key)).fallen.keys())
	return out


## A thing of its own, merged like a cell: the two plain levels of one model.
static func alone(levels: Dictionary) -> ArrayMesh:
	if not levels.has("mid"):
		return null
	var pool := Pool.new()
	var base := pool.add(levels["mid"], Transform3D.IDENTITY, Transform3D.IDENTITY, 0, pool.near)
	var far: Dictionary = levels.get("far", {})
	if far.is_empty() or (far["idx"] as PackedInt32Array).size() == (levels["mid"]["idx"] as PackedInt32Array).size():
		pool.link(levels["mid"], base, pool.far)
	else:
		pool.add(far, Transform3D.IDENTITY, Transform3D.IDENTITY, 0, pool.far)
	return pool.to_single()


## shade collects triangles that only throw a shadow.
func _objects(out: Payload, damage: WorldDamage.CellDamage, origin: Vector3, solid: Pool, shade: PackedVector3Array) -> void:
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	var look: PackedByteArray = world.data.tables["object_look"]
	var kit := world.kit
	for row in out.rows:
		var kind := kinds[row]
		var place := place_of(row)
		if damage.gone.has(row):
			out.spots.append(NOWHERE)
			continue
		var fallen := damage.fallen.has(row)
		# A ruin has no finer level: nobody is ever close enough for one.
		out.spots.append(Vector4(place.origin.x, place.origin.y, place.origin.z, -1e6 if fallen else kit.radius[kind]))
		var who := row
		if damage.toppled.has(row):
			place = damage.toppled[row]
			who |= DEAD << 16
		place.origin -= origin
		var turn := Transform3D(place.basis.inverse().transposed(), Vector3.ZERO)
		var levels: Dictionary = kit.part(kit.model_name(kind, look[row * 5 + 4]) + (WorldKit.FALLEN if fallen else ""))
		if not levels.has("mid"):
			continue
		if fallen:
			who |= (DEAD | RUIN) << 16
			var rough: Dictionary = levels["far"]
			var points := place * (rough["pos"] as PackedVector3Array)
			for i: int in rough["idx"] as PackedInt32Array:
				shade.append(points[i])
		var mid: Dictionary = levels["mid"]
		var base := solid.add(mid, place, turn, who, solid.near)
		for wall in 2 if levels.has("mid_00") else 0:
			var worn := "_%d%d" % [wall, WorldKit.dress_of(wall, look[row * 5 + 4])]
			if levels.has("mid" + worn):
				solid.add(levels["mid" + worn], place, turn, who, solid.near)
			if levels.has("far" + worn):
				solid.add(levels["far" + worn], place, turn, who, solid.far)
		if not levels.has("far"):
			continue
		var far: Dictionary = levels["far"]
		if (far["idx"] as PackedInt32Array).size() == (mid["idx"] as PackedInt32Array).size():
			solid.link(mid, base, solid.far)
		else:
			solid.add(far, place, turn, who, solid.far)


func _runs(key: int, damage: WorldDamage.CellDamage, origin: Vector3, solid: Pool, lace: Pool, shade: PackedVector3Array) -> void:
	var t := world.data.tables
	var data: PackedFloat32Array = t["run_data"]
	var start: PackedInt32Array = t["run_start"]
	var kit := world.kit
	for i in range(start[wide(key)], start[wide(key) + 1]):
		var o := i * 5
		if cell_of(data[o + 1], data[o + 2]) != key:
			continue
		var kind := int(data[o])
		var name := kit.run_names[kind]
		var c := cos(data[o + 3])
		var s := sin(data[o + 3])
		var l := data[o + 4]
		var luck := fposmod(sin(data[o + 1] * 12.9898 + data[o + 2] * 78.233) * 43758.5453, 1.0)
		var crushed: float = damage.crushed.get(i, 0.0)
		var place := Transform3D(Vector3(c * l, 0, -s * l), Vector3.UP, Vector3(s, 0, c), Vector3(data[o + 1] - origin.x, 0, data[o + 2] - origin.z))
		if crushed > 0.0:
			# Splayed over the ground.
			place.basis.y = Vector3.UP * lerpf(1.0, 0.10 + 0.10 * luck, crushed) + Vector3(s, 0, c) * crushed * (luck * 2.0 - 1.0)
		elif SHADY.has(name):
			var end := place * Vector3(world.run_length(kind), 0, 0)
			var tall: float = HEDGE_HEIGHT.get(name, kit.run_height[kind])
			for p: Vector3 in [place.origin, end, end + Vector3.UP * tall, place.origin, end + Vector3.UP * tall, place.origin + Vector3.UP * tall]:
				shade.append(p)
		if kit.run_leafy[kind]:
			continue
		var turn := Transform3D(place.basis.inverse().transposed(), Vector3.ZERO)
		var who := NOBODY | FOLLOWS_GROUND << 16 | int(luck * 255.0) << 24
		var levels: Dictionary = kit.part(name)
		for pair: Array in [["mid", solid, solid.near], ["far", solid, solid.far], ["mid_lace", lace, lace.near], ["far_lace", lace, lace.far]]:
			if levels.has(pair[0]):
				(pair[1] as Pool).add(levels[pair[0]], place, turn, who, pair[2])


## Slightly shrunken boxes, so nothing beside or above a roof is ever hidden by mistake.
## What has fallen hides nothing, and neither does a house that stands open: whoever is inside
## would see nothing of the outside.
func _occluder(origin: Vector3, out: Payload, fallen: Array[int]) -> void:
	const o := 0
	for i in world.ground.boxes(Vector3(origin.x + CELL * 0.5, 0, origin.z + CELL * 0.5), CELL * 0.5):
		var list := world.ground.box(i)
		if world.ground.is_passable(i) or list[o] < origin.x or list[o] >= origin.x + CELL or list[o + 1] < origin.z or list[o + 1] >= origin.z + CELL:
			continue
		var base := world.data.ground(list[o], list[o + 1])
		var tall := list[o + 5] - base
		if list[o + 2] < 2.2 or list[o + 3] < 2.2 or tall < 3.5:
			continue
		if fallen.any(func(row: int) -> bool: return covers(list[o], list[o + 1], row)):
			continue
		var c := cos(list[o + 4])
		var s := sin(list[o + 4])
		var hw := list[o + 2] - 0.35
		var hd := list[o + 3] - 0.35
		var n := out.occluder_points.size()
		for y: float in [base - 0.5, base + tall * 0.58]:
			for q: Vector2 in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
				out.occluder_points.append(Vector3(list[o] + q.x * c + q.y * s, y, list[o + 1] - q.x * s + q.y * c))
		for f: int in [0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7, 4, 5, 6, 4, 6, 7]:
			out.occluder_faces.append(n + f)
