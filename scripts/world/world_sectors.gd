class_name WorldSectors
extends RefCounted
## Scenery all around the viewer, cut like a cake into eight draw lists by direction. The
## renderer leaves out the slices behind the camera, so nothing here has to follow its turns
## and nothing is missing after a quick one. Only moving on renews the lists.

const SLICES := 8

var lists: Array[WorldDrawList] = []

var _rows: Array[PackedFloat32Array] = []
var _boxes: Array[AABB] = []
var _eye := Vector3.ZERO


func _init(scenario: RID, mesh: Mesh, material: Material, layer := WorldDrawList.GREEN) -> void:
	for i in SLICES:
		lists.append(WorldDrawList.new(scenario, mesh, material, layer))
	_rows.resize(SLICES)
	_boxes.resize(SLICES)


func begin(eye: Vector3) -> void:
	_eye = eye
	for i in SLICES:
		_rows[i] = PackedFloat32Array()
		_boxes[i] = AABB()


## Rows that belong together (a map cell) and the box around what they draw.
func add(rows: PackedFloat32Array, box: AABB) -> void:
	if rows.is_empty():
		return
	var at := box.position + box.size * 0.5
	var i := posmod(int(floorf(atan2(at.z - _eye.z, at.x - _eye.x) * (SLICES / TAU))), SLICES)
	_boxes[i] = box if _rows[i].is_empty() else _boxes[i].merge(box)
	_rows[i].append_array(rows)


func finish() -> void:
	for i in SLICES:
		lists[i].put(_rows[i], _boxes[i])
		_rows[i] = PackedFloat32Array()


func free_all() -> void:
	for list in lists:
		list.free_all()
	lists.clear()
