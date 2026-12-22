class_name WorldDrawList
extends RefCounted
## One mesh drawn many times in a single call. The rows are replaced as a whole, usually from
## a worker thread; RenderingServer takes them over at the next frame.
##
## A row is a transform (three lines of four numbers) and four numbers for the shader.

const WIDTH := 16
## Render layer of vegetation.
const GREEN := 1 << 1

var count := 0
var item := RID()

var _rows := RID()
var _capacity := 0
## Only the reference keeps it alive: the server does not count.
var _mesh: Mesh
var _shown := false


func _init(scenario: RID, mesh: Mesh, material: Material, layer := GREEN, casts := RenderingServer.SHADOW_CASTING_SETTING_OFF) -> void:
	_mesh = mesh
	_rows = RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(_rows, mesh.get_rid())
	item = RenderingServer.instance_create2(_rows, scenario)
	RenderingServer.instance_set_layer_mask(item, layer)
	RenderingServer.instance_geometry_set_material_override(item, material.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(item, casts)
	RenderingServer.instance_set_visible(item, false)


## Takes the array over (it is stretched to the size of the buffer).
func put(rows: PackedFloat32Array, box: AABB) -> void:
	count = rows.size() / WIDTH
	if count == 0:
		if _shown:
			_shown = false
			RenderingServer.instance_set_visible(item, false)
		return
	if count > _capacity or count * 5 < _capacity:
		_capacity = maxi((count * 5 / 4 + 15) & ~15, 16)
		RenderingServer.multimesh_allocate_data(_rows, _capacity, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	rows.resize(_capacity * WIDTH)
	RenderingServer.multimesh_set_custom_aabb(_rows, box)
	RenderingServer.multimesh_set_buffer(_rows, rows)
	RenderingServer.multimesh_set_visible_instances(_rows, count)
	if not _shown:
		_shown = true
		RenderingServer.instance_set_visible(item, true)


func set_material(material: Material) -> void:
	RenderingServer.instance_geometry_set_material_override(item, material.get_rid())


func free_all() -> void:
	RenderingServer.free_rid(item)
	RenderingServer.free_rid(_rows)
	item = RID()
	_rows = RID()
