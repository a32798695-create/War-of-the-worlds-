class_name WorldFarTown
extends Node3D
## Everything built, boiled down to walls and roofs and merged once and for all
## (tools/world/s12_far.py): 128 m tiles beyond the reach of StructureLayer, 1024 m tiles far
## away, each with a second level that leaves out small parts, and plain hulls that throw
## the shadows of all buildings.

const MESHES := "res://models/world/kit/horizon.res"
const TILE := 128.0
const SHADE := 256.0
const WIDE := 1024.0
## The tiles follow the camera in steps of this length.
const STEP := 16.0
## Small objects that are part of the tiles (ALSO in s12_far.py) and need no shadow of their own.
const HAS: Array[String] = ["car", "van", "pickup", "utility", "truck", "bus", "tractor", "trailer", "wagon_open", "wagon_tank", "wagon_flat", "container", "coal_heap", "gravel_heap", "scrap_heap", "muck_heap", "bale_round", "bale_square", "platform", "lychgate", "container_stack", "container_pair", "semi_box", "semi_flat", "spoil_heap"]
enum Show { NOTHING, PLAIN, FINE }

class Tile:
	var rid: RID
	var at := Vector2.ZERO
	var show := Show.FINE
	## 64 m cells of StructureLayer with something in them.
	var cells := PackedInt32Array()

class Wide:
	var tile: Tile
	var split := false
	var tiles: Array[Tile] = []
	var shades: Array[RID] = []

var _world: ValleyWorld
var _library: WorldMeshLibrary
var _wides: Array[Wide] = []
var _last := Vector3(INF, 0, INF)


## Worker thread.
func load_all() -> void:
	_library = load(MESHES) as WorldMeshLibrary


func build(world: ValleyWorld) -> void:
	_world = world
	for i in 64:
		_wides.append(Wide.new())
	for key: Variant in _library.meshes:
		var name := str(key)
		var kind := name[0]
		var size := WIDE if kind == "x" else SHADE if kind == "s" else TILE
		var side := int(WorldData.HALF * 2.0 / size)
		var number := int(name.substr(2))
		var t := Tile.new()
		t.at = Vector2(number % side, number / side) * size - Vector2(WorldData.HALF, WorldData.HALF)
		t.rid = RenderingServer.instance_create2((_library.meshes[key] as ArrayMesh).get_rid(), world.get_world_3d().scenario)
		RenderingServer.instance_set_transform(t.rid, Transform3D(Basis.IDENTITY, Vector3(t.at.x, 0, t.at.y)))
		RenderingServer.instance_geometry_set_material_override(t.rid, (world.materials.caster if kind == "s" else world.materials.horizon).get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(t.rid, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if kind == "s" else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		var wide := _wides[int((t.at.y + WorldData.HALF) / WIDE) * 8 + int((t.at.x + WorldData.HALF) / WIDE)]
		match kind:
			"x":
				wide.tile = t
			"s":
				wide.shades.append(t.rid)
				RenderingServer.instance_set_visible(t.rid, false)
			_:
				wide.tiles.append(t)
				for i in 4:
					var cell := StructureBuilder.cell_of(t.at.x + 32.0 + 64.0 * (i & 1), t.at.y + 32.0 + 64.0 * (i >> 1))
					if world.structures.builder.rows_of.has(cell):
						t.cells.append(cell)
				_turn(t, Show.NOTHING)


## Settings have changed, or StructureLayer has put up or taken down a cell.
func renew() -> void:
	_last = Vector3(INF, 0, INF)


func follow(eye: Vector3) -> void:
	if Vector2(eye.x - _last.x, eye.z - _last.z).length_squared() < STEP * STEP:
		return
	_last = eye
	var levels := _world.levels
	var there := _world.structures.cells
	for i in 64:
		var wide := _wides[i]
		var gap := ViewLayer.gap(eye, Vector2(i % 8, i / 8) * WIDE - Vector2(WorldData.HALF, WorldData.HALF), WIDE)
		var split := gap < levels.tile_split + (30.0 if wide.split else 0.0)
		if split != wide.split:
			wide.split = split
			for rid in wide.shades:
				RenderingServer.instance_set_visible(rid, split)
		if wide.tile != null:
			_turn(wide.tile, Show.NOTHING if split else _level(wide.tile, gap, levels.wide_fine))
		for tile in wide.tiles:
			if not split:
				_turn(tile, Show.NOTHING)
				continue
			var hidden := true
			for cell in tile.cells:
				hidden = hidden and there.has(cell)
			_turn(tile, Show.NOTHING if hidden else _level(tile, ViewLayer.gap(eye, tile.at, TILE), levels.tile_fine))


func _level(tile: Tile, gap: float, fine: float) -> Show:
	return Show.FINE if gap < fine + (20.0 if tile.show == Show.FINE else 0.0) else Show.PLAIN


func _turn(tile: Tile, show_: Show) -> void:
	if show_ == tile.show:
		return
	if (show_ == Show.NOTHING) != (tile.show == Show.NOTHING):
		RenderingServer.instance_set_visible(tile.rid, show_ != Show.NOTHING)
	if show_ != Show.NOTHING:
		RenderingServer.instance_geometry_set_lod_bias(tile.rid, StructureLayer.FINE if show_ == Show.FINE else StructureLayer.COARSE)
	tile.show = show_


func _exit_tree() -> void:
	for wide in _wides:
		for tile in wide.tiles:
			RenderingServer.free_rid(tile.rid)
		for rid in wide.shades:
			RenderingServer.free_rid(rid)
		if wide.tile != null:
			RenderingServer.free_rid(wide.tile.rid)
	_wides.clear()
