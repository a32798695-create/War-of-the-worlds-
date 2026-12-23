class_name TreeLayer
extends ViewLayer
## Trees and garden shrubs around the viewer: two levels of models close by, a picture per
## tree up to the ring where FarWoods takes over, and a picture turned to the sun for the
## shadow of every tree near by. All levels cross-fade in the shaders by the distance from
## the camera; the sets gathered here only have to contain whatever may be visible.

const FALL_SECONDS := 1.9
## A felled tree stays a single object this long after it has come to rest.
const REST_SECONDS := 1.0
## Trees that may still come into a level before the sets are gathered again.
const SLACK := 4.0
## Trees inside a wood cast smaller shadows, or no ray of sun would find the ground there.
const WOOD_SHADE := 0.72
const BLANK := 16

class Cell:
	extends RefCounted
	var trees := PackedInt32Array()
	var at := PackedVector3Array()
	var model := PackedInt32Array()
	## One row per tree: for the models, and for the picture (nothing when it has none).
	var rows := PackedFloat32Array()
	var cards := PackedFloat32Array()
	## The pictures without gaps, and which of them stand inside a wood.
	var ring := PackedFloat32Array()
	var wooded := PackedByteArray()
	var box := AABB()

class Fall:
	var rid: RID
	var row := 0
	var key := 0
	var from: Transform3D
	var axis: Vector3
	var time := 0.0
	var down := false

var world: ValleyWorld

## Draw lists per model and level, made when first needed.
var _lists: Array[WorldDrawList] = []
var _cards: WorldDrawList
var _ring: WorldSectors
var _shadows: WorldDrawList
var _near: Array[Cell] = []
var _falls: Array[Fall] = []
var _falling: Dictionary[int, bool] = {}
var _lock := Mutex.new()
var _scenario := RID()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	cell = VegForest.CELL
	priority = 0.9
	essential = true
	slack = 30.0
	_scenario = world.get_world_3d().scenario
	_lists.resize(world.forest.models.size() * 2)
	var card := card_mesh()
	_cards = WorldDrawList.new(_scenario, card, world.materials.impostor)
	_ring = WorldSectors.new(_scenario, card, world.materials.impostor)
	_shadows = WorldDrawList.new(_scenario, card, world.materials.impostor_shadow, WorldDrawList.GREEN, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


## One metre square that stands on its lower edge.
static func card_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func apply_settings() -> void:
	reach = world.levels.tree_ring + 14.0
	dirty = true


func wants(key: int) -> bool:
	return world.forest.start[key + 1] > world.forest.start[key]


func build(key: int) -> Variant:
	var forest := world.forest
	var out := Cell.new()
	var low := INF
	var high := -INF
	var blank := PackedFloat32Array()
	blank.resize(BLANK)
	var hurt := world.damage.cell(_wide(key)).trees
	_lock.lock()
	var falling := _falling.duplicate()
	_lock.unlock()
	for i in range(forest.start[key], forest.start[key + 1]):
		if falling.has(i):
			continue
		var place := forest.stand(i)
		var o := place.origin
		var state: Vector3 = hurt.get(i, Vector3.ZERO)
		var fallen := state.x != 0.0 or state.z != 0.0
		if fallen:
			place = lying(place, state, 1.0)
		var b := place.basis
		out.trees.append(i)
		out.at.append(o)
		out.model.append(forest.model_of(i))
		out.rows.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, place.origin.y, b.x.z, b.y.z, b.z.z, o.z, 0.0, state.y, 0.0, 0.0]))
		var far := forest.far_row[forest.kind_of(i)]
		if far < 0 or fallen:
			out.cards.append_array(blank)
		else:
			var card := PackedFloat32Array([1, 0, 0, o.x, 0, 1, 0, o.y + 0.04, 0, 0, 1, o.z, far, forest.turn_of(i), state.y, forest.size_of(i)])
			out.cards.append_array(card)
			out.ring.append_array(card)
			out.wooded.append(1 if world.data.land_at(o.x, o.z) in [WorldData.Land.BROADLEAF, WorldData.Land.MIXED, WorldData.Land.CONIFER] else 0)
		low = minf(low, o.y)
		high = maxf(high, o.y)
	var at := corner(key)
	out.box = AABB(Vector3(at.x - 9.0, minf(low, 1000.0) - 2.0, at.y - 9.0), Vector3(cell + 18.0, maxf(high - low, 0.0) + 28.0, cell + 18.0))
	return out


# --- Worker: gathering ---------------------------------------------------------------------------------

func gather_ring(view: WorldView) -> void:
	var levels := world.levels
	_near.clear()
	_ring.begin(view.eye)
	var shade := PackedFloat32Array()
	var box := AABB()
	for key in order:
		var c := snapshot[key] as Cell
		var far := gap(view.eye, corner(key), cell)
		if far < levels.tree_mid + WorldViewer.RING_STEP + SLACK:
			_near.append(c)
		elif far < levels.tree_ring + WorldViewer.RING_STEP:
			_ring.add(c.ring, c.box)
		if far < levels.tree_shadow + WorldViewer.RING_STEP and not c.ring.is_empty():
			box = c.box if shade.is_empty() else box.merge(c.box)
			var rows := c.ring.duplicate()
			for i in c.wooded.size():
				rows[i * WorldDrawList.WIDTH + 15] *= WOOD_SHADE if c.wooded[i] == 1 else 1.0
			shade.append_array(rows)
	_ring.finish()
	_shadows.put(shade, box)


func gather_view(view: WorldView) -> void:
	var levels := world.levels
	var near_to := pow(levels.tree_near + SLACK, 2.0)
	var mid_from := pow(maxf(levels.tree_near - WorldMaterials.TREE_FADE - SLACK, 0.0), 2.0)
	var mid_to := pow(levels.tree_mid + SLACK, 2.0)
	var card_from := pow(levels.tree_mid - WorldMaterials.TREE_FADE - SLACK, 2.0)
	var sets: Array[PackedFloat32Array] = []
	sets.resize(_lists.size())
	var cards := PackedFloat32Array()
	var eye := view.eye
	for c in _near:
		if not view.sees(c.box.get_center(), c.box.size.length() * 0.5):
			continue
		for i in c.at.size():
			var p := c.at[i]
			if not view.sees(Vector3(p.x, p.y + 9.0, p.z), 12.0):
				continue
			var d := eye.distance_squared_to(p)
			var o := i * WorldDrawList.WIDTH
			if d < mid_to and c.model[i] >= 0:
				var row := c.rows.slice(o, o + WorldDrawList.WIDTH)
				if d < near_to:
					sets[c.model[i] * 2].append_array(row)
				if d > mid_from:
					sets[c.model[i] * 2 + 1].append_array(row)
			if d > card_from:
				cards.append_array(c.cards.slice(o, o + WorldDrawList.WIDTH))
	var wide := levels.tree_mid + cell * 1.5
	var box := AABB(eye - Vector3(wide, 90.0, wide), Vector3(wide * 2.0, 160.0, wide * 2.0))
	for i in sets.size():
		if _lists[i] == null:
			if sets[i].is_empty():
				continue
			_lists[i] = WorldDrawList.new(_scenario, world.forest.models[i / 2][i % 2] as ArrayMesh, world.materials.tree if i % 2 == 0 else world.materials.tree_mid)
		_lists[i].put(sets[i], box)
	_cards.put(cards, box)


# --- Damage ----------------------------------------------------------------------------------------------

## Damage is kept by 128 m cell.
func _wide(key: int) -> int:
	return (key / VegForest.SIDE / 2) * 64 + key % VegForest.SIDE / 2


## Cell of WorldDamage that a tree belongs to.
func damage_key(row: int) -> int:
	return _wide(_cell_of(row))


func _cell_of(row: int) -> int:
	var at := world.forest.spot(row)
	return world.forest.cell_of(at.x, at.y)


## Transform of a tree that has fallen toward (hurt.x, hurt.z); amount 0..1.
static func lying(place: Transform3D, hurt: Vector3, amount: float) -> Transform3D:
	var push := Vector3(hurt.x, 0, hurt.z)
	if push.length_squared() < 0.01:
		return place
	var axis := Vector3.UP.cross(push.normalized()).normalized()
	var turn := Basis(axis, deg_to_rad(86.0) * amount)
	return Transform3D(turn * place.basis, place.origin + Vector3.UP * 0.25 * amount)


## A tree starts to fall toward `push`. While it moves it is an object of its own.
func fell(row: int, push: Vector3) -> void:
	var key := _cell_of(row)
	var model := world.forest.model_of(row)
	if not cells.has(key) or model < 0 or _falling.has(row):
		return
	var f := Fall.new()
	f.row = row
	f.key = key
	f.from = world.forest.stand(row)
	f.axis = push
	f.rid = RenderingServer.instance_create2((world.forest.models[model][0] as ArrayMesh).get_rid(), _scenario)
	RenderingServer.instance_set_layer_mask(f.rid, WorldDrawList.GREEN)
	RenderingServer.instance_set_transform(f.rid, f.from)
	RenderingServer.instance_geometry_set_material_override(f.rid, world.materials.tree_alone.get_rid())
	_falls.append(f)
	_lock.lock()
	_falling[row] = true
	_lock.unlock()
	renew(key)


## A tree has caught fire; WorldDamage already knows.
func scorch(row: int) -> void:
	renew(_cell_of(row))


func update(focus: Vector3, delta: float) -> void:
	super.update(focus, delta)
	for k in range(_falls.size() - 1, -1, -1):
		var f := _falls[k]
		f.time += delta
		var t := minf(f.time / FALL_SECONDS, 1.0)
		# Slow to give way, fast at the end, a short bounce on the ground.
		var amount := t * t * t
		if t >= 1.0:
			var b := (f.time - FALL_SECONDS) / 0.6
			amount = 1.0 - 0.035 * sin(minf(b, 1.0) * PI)
			if b >= 1.0 and not f.down:
				f.down = true
				_lock.lock()
				_falling.erase(f.row)
				_lock.unlock()
				renew(f.key)
			if f.time > FALL_SECONDS + 0.6 + REST_SECONDS:
				RenderingServer.free_rid(f.rid)
				_falls.remove_at(k)
				continue
		RenderingServer.instance_set_transform(f.rid, lying(f.from, f.axis, amount))


func release() -> void:
	super.release()
	for f in _falls:
		RenderingServer.free_rid(f.rid)
	_falls.clear()
	for list in _lists:
		if list != null:
			list.free_all()
	_lists.clear()
	_near.clear()
	_cards.free_all()
	_shadows.free_all()
	_ring.free_all()
