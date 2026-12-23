class_name WorldDrawList
extends RefCounted
## One mesh drawn many times in a single call. The rows are replaced as a whole.
##
## A row is a transform (three lines of four numbers) and four numbers for the shader.
##
## Rows may be put from any thread, but only the main thread hands them to the renderer
## (hand_over). Commands of other threads wait in a queue, and Godot empties it in the middle of
## drawing a frame as soon as a particle system comes into view: a list that grows at that moment
## loses the buffer it is about to be drawn from.

const WIDTH := 16
## Render layer of vegetation.
const GREEN := 1 << 1

static var _waiting: Array[WorldDrawList] = []
static var _lock := Mutex.new()

var count := 0

var _scenario := RID()
var _layer := GREEN
var _casts := RenderingServer.SHADOW_CASTING_SETTING_OFF
## Only the references keep them alive: the server does not count.
var _mesh: Mesh
var _material: Material

## The instance in the scene; none before the first rows arrive.
var item := RID()
var _rows := RID()
var _capacity := 0
var _shown := false

var _next := PackedFloat32Array()
var _next_box := AABB()
var _next_capacity := 0


func _init(scenario: RID, mesh: Mesh, material: Material, layer := GREEN, casts := RenderingServer.SHADOW_CASTING_SETTING_OFF) -> void:
	_scenario = scenario
	_mesh = mesh
	_material = material
	_layer = layer
	_casts = casts


## Takes the array over (it is stretched to the size of the buffer).
func put(rows: PackedFloat32Array, box: AABB) -> void:
	count = rows.size() / WIDTH
	if count > 0:
		if count > _next_capacity or count * 5 < _next_capacity:
			_next_capacity = maxi((count * 5 / 4 + 15) & ~15, 16)
		rows.resize(_next_capacity * WIDTH)
	_next = rows
	_next_box = box
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_apply()
		return
	_lock.lock()
	if not _waiting.has(self):
		_waiting.append(self)
	_lock.unlock()


## Main thread, between two frames and never while a worker is still putting rows.
static func hand_over() -> void:
	_lock.lock()
	var lists := _waiting
	_waiting = []
	_lock.unlock()
	for list in lists:
		list._apply()


func _apply() -> void:
	if count == 0:
		if _shown:
			_shown = false
			RenderingServer.instance_set_visible(item, false)
		return
	if not item.is_valid():
		_create()
	if _capacity != _next_capacity:
		_capacity = _next_capacity
		RenderingServer.multimesh_allocate_data(_rows, _capacity, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	RenderingServer.multimesh_set_custom_aabb(_rows, _next_box)
	RenderingServer.multimesh_set_buffer(_rows, _next)
	RenderingServer.multimesh_set_visible_instances(_rows, count)
	_next = PackedFloat32Array()
	if not _shown:
		_shown = true
		RenderingServer.instance_set_visible(item, true)


func _create() -> void:
	_rows = RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(_rows, _mesh.get_rid())
	item = RenderingServer.instance_create2(_rows, _scenario)
	RenderingServer.instance_set_layer_mask(item, _layer)
	RenderingServer.instance_geometry_set_material_override(item, _material.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(item, _casts)
	RenderingServer.instance_set_visible(item, false)


func free_all() -> void:
	_lock.lock()
	_waiting.erase(self)
	_lock.unlock()
	if item.is_valid():
		RenderingServer.free_rid(item)
		RenderingServer.free_rid(_rows)
	item = RID()
	_rows = RID()
	_capacity = 0
	_shown = false
