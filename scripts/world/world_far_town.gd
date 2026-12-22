class_name WorldFarTown
extends Node3D
## Everything built, boiled down to walls and roofs and merged once and for all
## (tools/world/s12_far.py). Seen beyond the reach of StructureLayer, and everywhere the
## caster of all building shadows: 256 m tiles near by, 1024 m tiles far away.

const MESHES := "res://models/world/kit/horizon.res"
const TILE := 256.0
const WIDE := 1024.0
## Small objects that are part of the tiles (ALSO in s12_far.py) and need no shadow of their own.
const HAS: Array[String] = ["car", "van", "pickup", "truck", "bus", "tractor", "trailer", "wagon_open", "wagon_tank", "wagon_flat", "container", "coal_heap", "gravel_heap", "scrap_heap", "muck_heap", "bale_round", "bale_square", "platform", "lychgate"]

## Beyond this the wide tiles are enough.
var wide_from := 640.0

var _library: WorldMeshLibrary
var _tiles: Dictionary[int, RID] = {}
var _wides: Dictionary[int, RID] = {}
var _split: Dictionary[int, bool] = {}
var _last := Vector3(INF, 0, INF)


## Worker thread.
func load_all() -> void:
	_library = load(MESHES) as WorldMeshLibrary


func build(world: ValleyWorld) -> void:
	var scenario := world.get_world_3d().scenario
	for key: Variant in _library.meshes:
		var name := str(key)
		var near := name.begins_with("h_")
		var tile := int(name.substr(2))
		var size := TILE if near else WIDE
		var side := int(WorldData.HALF * 2.0 / size)
		var rid := RenderingServer.instance_create2((_library.meshes[key] as ArrayMesh).get_rid(), scenario)
		RenderingServer.instance_set_transform(rid, Transform3D(Basis.IDENTITY, Vector3(tile % side * size - WorldData.HALF, 0, tile / side * size - WorldData.HALF)))
		RenderingServer.instance_geometry_set_material_override(rid, world.materials.horizon.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_ON if near else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		if near:
			_tiles[tile] = rid
			RenderingServer.instance_set_visible(rid, false)
		else:
			_wides[tile] = rid


func follow(eye: Vector3) -> void:
	if Vector2(eye.x - _last.x, eye.z - _last.z).length_squared() < 400.0:
		return
	_last = eye
	for z in 8:
		for x in 8:
			var at := Vector2(x * WIDE - WorldData.HALF, z * WIDE - WorldData.HALF)
			var gap := Vector2(maxf(maxf(at.x - eye.x, eye.x - at.x - WIDE), 0.0), maxf(maxf(at.y - eye.z, eye.z - at.y - WIDE), 0.0)).length()
			var key := z * 8 + x
			var split := gap < wide_from + (30.0 if _split.get(key, false) else 0.0)
			if split == _split.get(key, false):
				continue
			_split[key] = split
			if _wides.has(key):
				RenderingServer.instance_set_visible(_wides[key], not split)
			for i in 16:
				var tile := (z * 4 + i / 4) * 32 + x * 4 + i % 4
				if _tiles.has(tile):
					RenderingServer.instance_set_visible(_tiles[tile], split)


func _exit_tree() -> void:
	for rid: RID in _tiles.values() + _wides.values():
		RenderingServer.free_rid(rid)
	_tiles.clear()
	_wides.clear()
