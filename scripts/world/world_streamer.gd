class_name WorldStreamer
extends Node
## Loads and unloads the cells of every WorldLayer around the focus.
##
## Building a cell happens in worker threads, setting it up on the main thread in small
## time slices, dropping it only well outside the loading radius. A frame never spends
## more than `slice_usec` here once the surroundings are in place.

@export var slice_usec := 900
## At the start and after a jump, speed matters more than smoothness.
@export var burst_usec := 30000
## A focus that moves further than this in one frame has jumped. Metres.
@export var jump := 250.0
@export var max_jobs := 3
@export var step := 8.0

class Job:
	var layer: WorldLayer
	var key := 0
	var task := -1
	var payload: Variant
	## Out of reach by now; wanted again if the focus comes back before the work is done.
	var cancelled := false
	## Begun before a change of settings: a new job takes its place.
	var outdated := false

var layers: Array[WorldLayer] = []
var focus := Vector3(INF, 0, INF)

var _last := Vector3(INF, 0, INF)
var _jumped_at := 0
var _queue: Array[Job] = []
var _running: Array[Job] = []
var _waiting: Array[Job] = []
var _dropping: Array[Job] = []
## True once everything around the focus is in place after the start or a jump.
var settled := false


func add_layer(layer: WorldLayer) -> void:
	layers.append(layer)


func _exit_tree() -> void:
	for job in _running:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_running.clear()
	for job in _dropping:
		job.layer.drop(job.key)
	_dropping.clear()
	for layer in layers:
		for key: int in layer.state.keys():
			if layer.state[key] == WorldLayer.READY or layer.state[key] == WorldLayer.WAITING:
				layer.drop(key)
		layer.state.clear()
		layer.on_change = Callable()
		layer.release()
	layers.clear()


## Called every frame with the position of the focus.
func follow(at: Vector3, delta: float) -> void:
	if not focus.is_finite() or Vector2(at.x - focus.x, at.z - focus.z).length_squared() > jump * jump:
		settled = false
		_jumped_at = Time.get_ticks_msec()
	focus = at
	if Vector2(at.x - _last.x, at.z - _last.z).length_squared() > step * step:
		_last = at
		_survey()
	_collect()
	_start()
	var now := Time.get_ticks_usec()
	_commit(now + (slice_usec if settled else burst_usec))
	if not settled:
		settled = (pending() == 0 and is_ready_at(at, 130.0)) or Time.get_ticks_msec() - _jumped_at > 30000
	for layer in layers:
		layer.update(at, delta)


## Forget what was loaded for a layer and build it again (after a settings change).
func reload(layer: WorldLayer) -> void:
	for job in _queue + _running + _waiting:
		if job.layer == layer:
			job.cancelled = true
			job.outdated = true
	for key: int in layer.state.keys():
		if layer.state[key] == WorldLayer.READY or layer.state[key] == WorldLayer.WAITING:
			layer.drop(key)
	layer.state.clear()
	_queue = _queue.filter(func(j: Job) -> bool: return not j.cancelled)
	_waiting = _waiting.filter(func(j: Job) -> bool: return not j.cancelled)
	_last = Vector3(INF, 0, INF)


func is_ready_at(at: Vector3, radius: float) -> bool:
	if layers.is_empty():
		return false
	for layer in layers:
		if not layer.essential:
			continue
		var r := minf(radius, layer.reach)
		var n := layer.side()
		for cz in range(maxi(int((at.z - r + WorldData.HALF) / layer.cell), 0), mini(int((at.z + r + WorldData.HALF) / layer.cell), n - 1) + 1):
			for cx in range(maxi(int((at.x - r + WorldData.HALF) / layer.cell), 0), mini(int((at.x + r + WorldData.HALF) / layer.cell), n - 1) + 1):
				var key := cz * n + cx
				if _distance(layer, key, at) < r and layer.wants(key) and layer.state.get(key, WorldLayer.ABSENT) != WorldLayer.READY:
					return false
	return true


func pending() -> int:
	return _queue.size() + _running.size() + _waiting.size()


# --- Internals -----------------------------------------------------------------------------------

func _distance(layer: WorldLayer, key: int, at: Vector3) -> float:
	var c := layer.corner(key)
	var dx := maxf(maxf(c.x - at.x, at.x - c.x - layer.cell), 0.0)
	var dz := maxf(maxf(c.y - at.z, at.z - c.y - layer.cell), 0.0)
	return sqrt(dx * dx + dz * dz)


## The focus may turn round sooner than the work is done. What was given up is wanted again, and
## what still waits to be dropped has to go first, or it would take the new cell with it.
func _turn_back() -> void:
	for job in _running + _waiting:
		if job.cancelled and not job.outdated and _distance(job.layer, job.key, focus) <= job.layer.reach + job.layer.slack:
			job.cancelled = false
	for i in range(_dropping.size() - 1, -1, -1):
		var job := _dropping[i]
		if _distance(job.layer, job.key, focus) <= job.layer.reach:
			_dropping.remove_at(i)
			_let_go(job)


func _let_go(job: Job) -> void:
	job.layer.drop(job.key)
	if job.layer.on_change.is_valid():
		job.layer.on_change.call(job.key, false)


## Compares what should be loaded with what is.
func _survey() -> void:
	_turn_back()
	for layer in layers:
		var n := layer.side()
		var r := layer.reach
		for cz in range(maxi(int((focus.z - r + WorldData.HALF) / layer.cell), 0), mini(int((focus.z + r + WorldData.HALF) / layer.cell), n - 1) + 1):
			for cx in range(maxi(int((focus.x - r + WorldData.HALF) / layer.cell), 0), mini(int((focus.x + r + WorldData.HALF) / layer.cell), n - 1) + 1):
				var key := cz * n + cx
				if layer.state.get(key, WorldLayer.ABSENT) != WorldLayer.ABSENT or _distance(layer, key, focus) > r or not layer.wants(key):
					continue
				var job := Job.new()
				job.layer = layer
				job.key = key
				layer.state[key] = WorldLayer.QUEUED
				_queue.append(job)
		for key: int in layer.state.keys():
			if _distance(layer, key, focus) <= r + layer.slack:
				continue
			if layer.state[key] == WorldLayer.READY:
				var job := Job.new()
				job.layer = layer
				job.key = key
				layer.state.erase(key)
				_dropping.append(job)
			else:
				for job in _queue + _running + _waiting:
					if job.layer == layer and job.key == key:
						job.cancelled = true
	_queue = _queue.filter(func(job: Job) -> bool:
		if job.cancelled:
			job.layer.state.erase(job.key)
		return not job.cancelled)
	_queue.sort_custom(func(a: Job, b: Job) -> bool:
		return _distance(a.layer, a.key, focus) * a.layer.priority > _distance(b.layer, b.key, focus) * b.layer.priority)


func _start() -> void:
	while _running.size() < max_jobs and not _queue.is_empty():
		var job: Job = _queue.pop_back()
		job.layer.state[job.key] = WorldLayer.BUILDING
		job.task = WorkerThreadPool.add_task(func() -> void: job.payload = job.layer.build(job.key), false, "world cell")
		_running.append(job)


func _collect() -> void:
	for i in range(_running.size() - 1, -1, -1):
		var job := _running[i]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_running.remove_at(i)
		if job.outdated:
			continue
		if job.cancelled:
			job.layer.state.erase(job.key)
			continue
		job.layer.state[job.key] = WorldLayer.WAITING
		_waiting.append(job)


func _commit(until: int) -> void:
	while not _waiting.is_empty() and Time.get_ticks_usec() < until:
		var job := _waiting[0]
		if job.cancelled:
			job.layer.drop(job.key)
			job.layer.state.erase(job.key)
			_waiting.pop_front()
			continue
		if not job.layer.commit(job.key, job.payload, until):
			return
		job.layer.state[job.key] = WorldLayer.READY
		_waiting.pop_front()
		if job.layer.on_change.is_valid():
			job.layer.on_change.call(job.key, true)
	while not _dropping.is_empty() and Time.get_ticks_usec() < until:
		_let_go(_dropping.pop_front() as Job)
