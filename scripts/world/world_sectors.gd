class_name WorldSectors
extends RefCounted
## Scenery all around the viewer, cut like a cake into draw lists by direction. The renderer
## leaves out the slices behind the camera, so nothing here has to follow its turns and
## nothing is missing after a quick one. Only moving on renews the lists. More slices leave
## out more, but each one in view is a draw call.

var lists: Array[WorldDrawList] = []

var _slices := 8
var _rows: Array[PackedFloat32Array] = []
var _boxes: Array[AABB] = []
var _eye := Vector3.ZERO


func _init(scenario: RID, mesh: Mesh, material: Material, layer := WorldDrawList.GREEN, slices := 8) -> void:
	_slices = slices
	for i in _slices:
		lists.append(WorldDrawList.new(scenario, mesh, material, layer))
	_rows.resize(_slices)
	_boxes.resize(_slices)


func begin(eye: Vector3) -> void:
	_eye = eye
	for i in _slices:
		_rows[i] = PackedFloat32Array()
		_boxes[i] = AABB()


## Rows that belong together (a map cell) and the box around what they draw.
func add(rows: PackedFloat32Array, box: AABB) -> void:
	if rows.is_empty():
		return
	var at := box.position + box.size * 0.5
	var i := posmod(int(floorf(atan2(at.z - _eye.z, at.x - _eye.x) * (_slices / TAU))), _slices)
	_boxes[i] = box if _rows[i].is_empty() else _boxes[i].merge(box)
	_rows[i].append_array(rows)


func finish() -> void:
	for i in _slices:
		lists[i].put(_rows[i], _boxes[i])
		_rows[i] = PackedFloat32Array()


func free_all() -> void:
	for list in lists:
		list.free_all()
	lists.clear()
