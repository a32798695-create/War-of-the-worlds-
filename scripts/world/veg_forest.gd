class_name VegForest
extends RefCounted
## Every tree and garden shrub of the valley (tools/world/s10_trees.py) and the meshes that
## stand for them.

const TABLE := "res://resources/world/valley_trees.res"
const TREES := "res://models/world/veg/trees.res"
const PLANTS := "res://models/world/veg/plants.res"
const ROCKS := "res://models/world/veg/rocks.res"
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
const LEVELS := 2

var place := PackedInt32Array()
var look := PackedByteArray()
var start := PackedInt32Array()
## First tree of a cell that belongs to a stretch of wood (see FarWoods); single ones come first.
var split := PackedInt32Array()
## Woods as 32 m squares, in order of 256 m tiles: place like above, picture, width * 4, height * 10.
var wood_place := PackedInt32Array()
var wood_look := PackedByteArray()
var wood_start := PackedInt32Array()
var kinds: Array[String] = []
## Every model: its two levels, finest first.
var models: Array[Array] = []
## Per model at full size: radius of the crown, height.
var broad := PackedFloat32Array()
var tall := PackedFloat32Array()
## Per kind.
var trunk := PackedFloat32Array()
var far_row := PackedInt32Array()
var _first := PackedInt32Array()
var _shapes := PackedInt32Array()

var _data: WorldData


## Worker thread.
func load_all(data: WorldData) -> void:
	_data = data
	var table: Dictionary = (ResourceLoader.load(TABLE, "", ResourceLoader.CACHE_MODE_IGNORE) as WorldTables).data
	place = table["place"]
	look = table["look"]
	start = table["start"]
	split = table["split"]
	wood_place = table["wood_place"]
	wood_look = table["wood_look"]
	wood_start = table["wood_start"]
	var libraries: Array[WorldMeshLibrary] = [load(TREES) as WorldMeshLibrary, load(PLANTS) as WorldMeshLibrary]
	for entry: Variant in table["kinds"]:
		var name := str(entry)
		kinds.append(name)
		_first.append(models.size())
		for library in libraries:
			for v in 3:
				var levels: Array[ArrayMesh] = []
				for level in LEVELS:
					# Trees keep their finest level in a file of its own.
					var mesh := library.mesh(StringName("%s_%d:%d" % [name, v, level + (1 if library == libraries[0] else 0)]))
					if mesh != null:
						levels.append(mesh)
				if levels.size() == LEVELS:
					models.append(levels)
					var box := levels[0].get_aabb()
					broad.append(maxf(box.size.x, box.size.z) * 0.5)
					tall.append(box.end.y)
		_shapes.append(models.size() - _first[-1])
		if _shapes[-1] == 0:
			push_warning("No model for the plant '%s'" % name)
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


## Index into `models`, or -1.
func model_of(i: int) -> int:
	var kind := look[i * 2]
	return -1 if _shapes[kind] == 0 else _first[kind] + ((place[i] * 19349663) >> 7 & 0xff) % _shapes[kind]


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
