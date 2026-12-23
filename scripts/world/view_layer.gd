class_name ViewLayer
extends WorldLayer
## Scenery that is streamed in cells of ready-made rows and drawn as a few big sets.
##
## WorldViewer calls the two gather functions from a worker thread: gather_ring() after the
## viewer has moved on, gather_view() also after a turn. Between freeze() and the end of the
## gathering the main thread may add and remove cells, so workers only read the snapshot.

## Something was loaded, dropped or damaged since the last gathering.
var dirty := true
## Rows of every loaded cell, as build() made them; replaced as a whole, never changed.
var cells: Dictionary[int, RefCounted] = {}
var snapshot: Dictionary[int, RefCounted] = {}
## Keys of the snapshot, the closest first: what is drawn first hides what stands behind it.
var order := PackedInt32Array()

var _stale: Dictionary[int, bool] = {}
var _task := -1
var _task_key := -1
var _fresh: RefCounted


## Main thread: take the snapshot the worker will read.
func freeze() -> void:
	snapshot = cells.duplicate()


func commit(key: int, payload: Variant, _until: int) -> bool:
	cells[key] = payload as RefCounted
	dirty = true
	return true


func drop(key: int) -> void:
	cells.erase(key)
	_stale.erase(key)
	dirty = true


## Something in a loaded cell has changed: make its rows anew.
func renew(key: int) -> void:
	if cells.has(key):
		_stale[key] = true


func update(_focus: Vector3, _delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if cells.has(_task_key):
			cells[_task_key] = _fresh
			dirty = true
		_fresh = null
	if not _stale.is_empty():
		_task_key = _stale.keys()[0]
		_stale.erase(_task_key)
		var key := _task_key
		_task = WorkerThreadPool.add_task(func() -> void: _fresh = build(key) as RefCounted, false, "world rows again")


func release() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	cells.clear()
	snapshot.clear()
	order.clear()


## Worker: before anything is gathered from a new snapshot or a new place.
func sort_cells(eye: Vector3) -> void:
	var middle := Vector2(eye.x - cell * 0.5, eye.z - cell * 0.5)
	var ranks := PackedInt64Array()
	for key in snapshot:
		ranks.append(int(corner(key).distance_squared_to(middle)) << 24 | key)
	ranks.sort()
	order.resize(ranks.size())
	for i in ranks.size():
		order[i] = ranks[i] & 0xffffff


## Worker: sets that lie all around the viewer (WorldSectors).
func gather_ring(_view: WorldView) -> void:
	pass


## Worker: sets that hold only what the camera sees.
func gather_view(_view: WorldView) -> void:
	pass


## Distance on the ground from the viewer to the nearest point of a square.
static func gap(eye: Vector3, corner_: Vector2, size: float) -> float:
	var dx := maxf(maxf(corner_.x - eye.x, eye.x - corner_.x - size), 0.0)
	var dz := maxf(maxf(corner_.y - eye.z, eye.z - corner_.y - size), 0.0)
	return sqrt(dx * dx + dz * dz)
