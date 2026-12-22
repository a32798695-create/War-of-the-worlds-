class_name VegForest
extends RefCounted
## Every tree and garden shrub of the valley (tools/world/s10_trees.py) and the meshes that
## stand for them.

const TABLE := "res://resources/world/valley_trees.res"
const TREES := "res://models/world/veg/trees.res"
const PLANTS := "res://models/world/veg/plants.res"
const CELL := 64.0
const SIDE := 128
## Trunk radius of a full-size tree; kinds that are not listed do not stop anyone.
const TRUNK: Dictionary[String, float] = {
	"oak": 0.42, "beech": 0.35, "maple": 0.27, "birch": 0.15, "ash": 0.30, "lime": 0.34, "poplar": 0.33, "willow": 0.44, "pine": 0.26, "spruce": 0.23,
	"larch": 0.22, "hawthorn": 0.16, "apple": 0.13, "ornamental": 0.11, "conifer_small": 0.10, "yew": 0.33, "oak_wood": 0.31, "beech_wood": 0.27, "spruce_wood": 0.21, "dead": 0.33, "stump": 0.27,
}
## Row of each kind in the pictures for the distance (order of bake.py).
const FAR: Array[String] = [
	"oak", "beech", "maple", "birch", "ash", "lime", "poplar", "willow", "pine", "spruce", "larch", "hawthorn", "apple", "ornamental", "sapling", "conifer_small", "yew", "dead",
	"oak_wood", "beech_wood", "spruce_wood",
]
## How far shrubs are drawn; trees go on as pictures.
const SHRUB_REACH := 150.0

var place := PackedInt32Array()
var look := PackedByteArray()
var start := PackedInt32Array()
var kinds: Array[String] = []
## Per kind.
var meshes: Array[Array] = []
var trunk := PackedFloat32Array()
var far_row := PackedInt32Array()

var _data: WorldData


## Worker thread.
func load_all(data: WorldData) -> void:
	_data = data
	var table: Dictionary = (load(TABLE) as WorldTables).data
	place = table["place"]
	look = table["look"]
	start = table["start"]
	var trees := load(TREES) as WorldMeshLibrary
	var plants := load(PLANTS) as WorldMeshLibrary
	for entry: Variant in table["kinds"]:
		var name := str(entry)
		kinds.append(name)
		var list: Array[ArrayMesh] = []
		for v in 3:
			var mesh := trees.mesh(StringName("%s_%d" % [name, v]))
			if mesh == null:
				mesh = plants.mesh(StringName("%s_%d" % [name, v]))
			if mesh != null:
				list.append(mesh)
		if list.is_empty():
			push_warning("No model for the plant '%s'" % name)
		meshes.append(list)
		trunk.append(TRUNK.get(name, 0.0))
		far_row.append(FAR.find(name))


func cell_of(x: float, z: float) -> int:
	return clampi(int((z + WorldData.HALF) / CELL), 0, SIDE - 1) * SIDE + clampi(int((x + WorldData.HALF) / CELL), 0, SIDE - 1)


func spot(i: int) -> Vector2:
	var q := place[i]
	return Vector2((q & 0xffff) * 0.125 - WorldData.HALF, ((q >> 16) & 0xffff) * 0.125 - WorldData.HALF)


func kind_of(i: int) -> int:
	return look[i * 2]


func size_of(i: int) -> float:
	return look[i * 2 + 1] / 160.0


## Turn (0..1) and shape of a tree; depends only on where it stands.
func turn_of(i: int) -> float:
	return ((place[i] * 73856093) & 0xffff) / 65536.0


func mesh_of(i: int) -> ArrayMesh:
	var list := meshes[look[i * 2]]
	return null if list.is_empty() else list[((place[i] * 19349663) >> 7 & 0xff) % list.size()] as ArrayMesh


## Standing transform. A plant on a slope is set a little deeper.
func stand(i: int) -> Transform3D:
	var at := spot(i)
	var s := size_of(i)
	var y := _data.ground(at.x, at.y)
	return Transform3D(Basis(Vector3.UP, turn_of(i) * TAU).scaled(Vector3(s, s, s)), Vector3(at.x, y - 0.04, at.y))


## x, foot, z, radius, height of the trunks in a 128 m cell; for the collision layer.
func trunks(key: int, felled: Dictionary[int, Vector3]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var cx := key % 64 * 2
	var cz := key / 64 * 2
	for part: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var cell := (cz + part.y) * SIDE + cx + part.x
		for i in range(start[cell], start[cell + 1]):
			var r := trunk[look[i * 2]]
			if r <= 0.0 or (felled.has(i) and Vector2(felled[i].x, felled[i].z) != Vector2.ZERO):
				continue
			var at := spot(i)
			out.append_array([at.x, _data.ground(at.x, at.y), at.y, maxf(r * size_of(i), 0.09), 5.0])
	return out


## Trees within a circle.
func near(x: float, z: float, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for cz in range(maxi(int((z - radius + WorldData.HALF) / CELL), 0), mini(int((z + radius + WorldData.HALF) / CELL), SIDE - 1) + 1):
		for cx in range(maxi(int((x - radius + WorldData.HALF) / CELL), 0), mini(int((x + radius + WorldData.HALF) / CELL), SIDE - 1) + 1):
			var cell := cz * SIDE + cx
			for i in range(start[cell], start[cell + 1]):
				if spot(i).distance_squared_to(Vector2(x, z)) < radius * radius:
					out.append(i)
	return out
