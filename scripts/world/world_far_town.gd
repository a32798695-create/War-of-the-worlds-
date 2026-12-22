class_name WorldFarTown
extends Node3D
## Every building of the valley beyond the reach of StructureLayer: one ready-made mesh
## per 512 m tile, always loaded, so towns can be seen from the hills.

const MESHES := "res://models/world/kit/far_town.res"
const TILE := 512.0
## Where single buildings take over. StructureLayer loads cells well before that.
const SWAP := 420.0

var _library: WorldMeshLibrary
var _rids: Array[RID] = []
var _material: ShaderMaterial
var _burnt := PackedByteArray()
var _burnt_texture: ImageTexture


## Worker thread.
func load_all() -> void:
	_library = load(MESHES) as WorldMeshLibrary


func build(world: ValleyWorld) -> void:
	_material = world.materials.create("far_town")
	_material.set_shader_parameter(&"swap", SWAP)
	var scenario := world.get_world_3d().scenario
	for key: Variant in _library.meshes:
		var tile := int(str(key))
		var rid := RenderingServer.instance_create2((_library.meshes[key] as ArrayMesh).get_rid(), scenario)
		RenderingServer.instance_set_transform(rid, Transform3D(Basis.IDENTITY, Vector3(tile % 16 * TILE - WorldData.HALF, 0, tile / 16 * TILE - WorldData.HALF)))
		RenderingServer.instance_geometry_set_material_override(rid, _material.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		_rids.append(rid)


func set_burnt(row: int, amount: float) -> void:
	if _burnt.is_empty():
		_burnt.resize(128 * 128)
		_burnt_texture = ImageTexture.create_from_image(Image.create_from_data(128, 128, false, Image.FORMAT_R8, _burnt))
		_material.set_shader_parameter(&"burnt_map", _burnt_texture)
		_material.set_shader_parameter(&"burnt_used", true)
	_burnt[row] = int(amount * 255.0)
	_burnt_texture.update(Image.create_from_data(128, 128, false, Image.FORMAT_R8, _burnt))


func _exit_tree() -> void:
	for rid in _rids:
		RenderingServer.free_rid(rid)
	_rids.clear()
