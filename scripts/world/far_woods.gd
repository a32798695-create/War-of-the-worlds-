class_name FarWoods
extends ViewLayer
## The skyline: beyond the ring of TreeLayer every single tree is still one picture, and a
## wood is one picture per 32 m square. Made once for the whole valley; the sets around the
## viewer are put together anew only every few dozen metres.

const TILE := 256.0
const TILES := 32
const STEP := 48.0
## Smaller trees are not missed out there.
const LEAST := 5.2
const FAR_TALL: Array[float] = [14.66, 18.15, 12.95, 15.10, 17.69, 16.36, 21.89, 10.83, 19.71, 20.31, 18.75, 5.75, 4.70, 6.67, 4.44, 5.54, 8.43, 11.36, 17.77, 21.06, 21.84]

class Tile:
	extends RefCounted
	## Rows of single trees with their numbers, and of squares of wood.
	var trees := PackedInt32Array()
	var lone := PackedFloat32Array()
	var woods := PackedFloat32Array()
	var box := AABB()

var world: ValleyWorld

var _lone: WorldSectors
var _woods: WorldSectors
var _last := Vector3(INF, 0, INF)


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = TILE
	var scenario := world.get_world_3d().scenario
	var card := TreeLayer.card_mesh()
	_lone = WorldSectors.new(scenario, card, world.materials.impostor_far)
	_woods = WorldSectors.new(scenario, card, world.materials.impostor_wood)


## Worker thread, once.
func load_all() -> void:
	for key in TILES * TILES:
		var tile := _make(key)
		if tile != null:
			cells[key] = tile


func _make(key: int) -> Tile:
	var forest := world.forest
	var data := world.data
	var t := Tile.new()
	var low := INF
	var high := -INF
	var cx := key % TILES * 4
	var cz := key / TILES * 4
	for r in 4:
		for c in 4:
			var part := (cz + r) * VegForest.SIDE + cx + c
			for i in range(forest.start[part], forest.split[part]):
				var row := forest.far_row[forest.kind_of(i)]
				if row < 0 or FAR_TALL[row] * forest.size_of(i) < LEAST:
					continue
				var p := forest.spot(i)
				var y := data.ground(p.x, p.y)
				low = minf(low, y)
				high = maxf(high, y)
				t.trees.append(i)
				t.lone.append_array(PackedFloat32Array([1, 0, 0, p.x, 0, 1, 0, y, 0, 0, 1, p.y, row, forest.turn_of(i), 0.0, forest.size_of(i)]))
	for i in range(forest.wood_start[key], forest.wood_start[key + 1]):
		var q := forest.wood_place[i]
		var x := (q & 0xffff) * 0.125 - WorldData.HALF
		var z := ((q >> 16) & 0xffff) * 0.125 - WorldData.HALF
		var y := data.ground(x, z)
		low = minf(low, y)
		high = maxf(high, y)
		t.woods.append_array(PackedFloat32Array([1, 0, 0, x, 0, 1, 0, y, 0, 0, 1, z, forest.wood_look[i * 3], forest.wood_look[i * 3 + 1] * 0.25, 0.0, forest.wood_look[i * 3 + 2] * 0.1]))
	if low > high:
		return null
	var at := corner(key)
	t.box = AABB(Vector3(at.x - 25.0, low - 3.0, at.y - 25.0), Vector3(TILE + 50.0, high - low + 32.0, TILE + 50.0))
	return t


func apply_settings() -> void:
	_last = Vector3(INF, 0, INF)
	dirty = true


func freeze() -> void:
	super.freeze()
	_last = Vector3(INF, 0, INF)


func gather_ring(view: WorldView) -> void:
	if view.eye.distance_squared_to(_last) < STEP * STEP:
		return
	_last = view.eye
	# Near tiles first: what they cover need not be drawn again.
	var order := PackedVector2Array()
	for key in snapshot:
		var far := gap(view.eye, corner(key), TILE)
		if far < world.levels.wood_far + STEP:
			order.append(Vector2(far, key))
	order.sort()
	_lone.begin(view.eye)
	_woods.begin(view.eye)
	for entry in order:
		var t := snapshot[int(entry.y)] as Tile
		# TreeLayer covers the tiles that lie inside its ring completely.
		var at := corner(int(entry.y))
		var out := Vector2(absf(at.x + TILE * 0.5 - view.eye.x) + TILE * 0.5, absf(at.y + TILE * 0.5 - view.eye.z) + TILE * 0.5).length()
		if out < world.levels.tree_ring - WorldMaterials.RING_FADE - STEP:
			continue
		if entry.x < world.levels.tree_far + STEP:
			_lone.add(t.lone, t.box)
		_woods.add(t.woods, t.box)
	_lone.finish()
	_woods.finish()


## A single tree has fallen (gone from the skyline) or burnt.
func change(row: int, fallen: bool, burn: float) -> void:
	var at := world.forest.spot(row)
	var key := int((at.y + WorldData.HALF) / TILE) * TILES + int((at.x + WorldData.HALF) / TILE)
	var old := cells.get(key) as Tile
	if old == null:
		return
	var i := old.trees.bsearch(row)
	if i >= old.trees.size() or old.trees[i] != row:
		return
	var t := Tile.new()
	t.trees = old.trees
	t.woods = old.woods
	t.box = old.box
	t.lone = old.lone.duplicate()
	t.lone[i * WorldDrawList.WIDTH + 14] = burn
	if fallen:
		t.lone[i * WorldDrawList.WIDTH + 15] = 0.0
	cells[key] = t
	dirty = true


func release() -> void:
	super.release()
	_lone.free_all()
	_woods.free_all()
