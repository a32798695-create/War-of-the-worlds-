class_name WorldViewer
extends RefCounted
## Keeps the draw lists of all ViewLayers in step with the camera. One worker job at a time
## gathers; the main thread decides when, and hands the finished lists to the renderer.

## The rings are renewed after this many metres, the visible sets after VIEW_STEP or VIEW_TURN.
const RING_STEP := 6.0
const VIEW_STEP := 2.0
const VIEW_TURN := 7.0
## A camera that turns or moves more than this in one frame has cut to another place.
const CUT_TURN := 50.0
const CUT_STEP := 30.0

var layers: Array[ViewLayer] = []

var _view := WorldView.new()
var _task := -1
var _ring_at := Vector3(INF, 0, INF)
var _view_at := Vector3(INF, 0, INF)
var _view_to := Vector3.ZERO
var _last_at := Vector3(INF, 0, INF)
var _last_to := Vector3.ZERO
## Degrees per second, smoothed.
var _spin := 0.0
var _fov := 0.0


func add_layer(layer: ViewLayer) -> void:
	layers.append(layer)


## Everything has to be gathered again (settings changed).
func reset() -> void:
	_ring_at = Vector3(INF, 0, INF)


func follow(camera: Camera3D, eye: Vector3, delta: float) -> void:
	var to := -camera.global_basis.z if camera != null else Vector3.FORWARD
	var turned := rad_to_deg(to.angle_to(_last_to)) if _last_to != Vector3.ZERO else 180.0
	var cut := turned > CUT_TURN or not _last_at.is_finite() or eye.distance_to(_last_at) > CUT_STEP
	_spin = maxf(lerpf(_spin, turned / maxf(delta, 0.001), 0.5), 0.0) if not cut else 0.0
	_last_at = eye
	_last_to = to
	if _task >= 0:
		if not cut and not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		WorldDrawList.hand_over()
	var fresh := false
	for layer in layers:
		fresh = fresh or layer.dirty
	var fov := camera.fov if camera != null else 75.0
	var ring := cut or fresh or not _ring_at.is_finite() or eye.distance_squared_to(_ring_at) > RING_STEP * RING_STEP
	if not ring and eye.distance_squared_to(_view_at) < VIEW_STEP * VIEW_STEP and to.angle_to(_view_to) < deg_to_rad(VIEW_TURN) and absf(fov - _fov) < 1.5:
		return
	_view.aim(camera, eye, 11.0 + minf(_spin * 0.12, 40.0))
	_view_at = eye
	_view_to = to
	_fov = fov
	if ring:
		_ring_at = eye
	for layer in layers:
		if layer.dirty:
			layer.freeze()
			layer.dirty = false
	if cut:
		_gather(ring)
	else:
		_task = WorkerThreadPool.add_task(_gather.bind(ring), true, "world view")


func _gather(ring: bool) -> void:
	for layer in layers:
		if ring:
			layer.sort_cells(_view.eye)
			layer.gather_ring(_view)
		layer.gather_view(_view)


func stop() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	layers.clear()
