class_name MachineNav
extends RefCounted
## Coarse map of where a machine can walk, shared by all of them.
##
## A grid over the whole world holds what one metre of walking costs in every cell:
## open ground costs 1, slopes, water and streets full of houses more, cliffs, deep
## water and anything taller than the bell cannot be entered. Building the grid and
## every search run on a worker thread; poll() hands finished paths over. A machine
## steps over ordinary houses, so this only has to keep it out of real trouble, and
## the feet choose their own ground.

## Cost of a cell nobody may enter.
const SOLID := -1.0
## Cells along one side of the map at most, and their size at least.
const MOST_CELLS := 256
const SMALLEST := 12.0
## The map ends this far from the edge of the world.
const BORDER := 90.0
## Roofs higher over the ground than this do not fit under the bell.
const TALL := 13.5
## Free room between the middle of the machine and a tall building.
const TALL_ROOM := 13.0
const DEEP := 3.0
const STEEP := 0.75
const _PROBES: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]

## True once the grid exists. Until then machines walk straight lines.
var is_ready := false
var cell := 32.0
var side := 0
var origin := Vector2.ZERO
var costs := PackedFloat32Array()

var _grid: AStarGrid2D
var _world: WorldProvider
var _blockers := PackedFloat32Array()
var _build_task := -1
var _path_task := -1
var _queue := PackedInt32Array()
var _queue_ends: Array[Vector4] = []
var _job := 0
var _job_ends := Vector4.ZERO
var _job_path := PackedVector2Array()
var _done: Dictionary[int, PackedVector2Array] = {}
var _next_ticket := 1


## Start building the grid. Returns at once.
func build(world: WorldProvider) -> void:
	_world = world
	var extent := world.get_half_extent()
	cell = maxf(extent * 2.0 / MOST_CELLS, SMALLEST)
	side = int(ceilf(extent * 2.0 / cell))
	origin = Vector2.ONE * (cell * 0.5 - extent)
	_blockers = world.get_blockers(Vector3.ZERO, extent * 1.5)
	_build_task = WorkerThreadPool.add_task(_build, false, "Machine map")


## Wait for the worker. Call before the world goes away.
func close() -> void:
	for task: int in [_build_task, _path_task]:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
	_build_task = -1
	_path_task = -1


## Block until the grid is there. For tests and for continuing a saved game.
func finish_build() -> void:
	if _build_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1
		is_ready = true


## Block until every path that was asked for has been found. For tests.
func finish_work() -> void:
	finish_build()
	while _path_task >= 0 or not _queue.is_empty():
		if _path_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_path_task)
			_path_task = -1
			_done[_job] = _job_path
		poll()


## Collect finished work and hand out the next search. Once per frame.
func poll() -> void:
	if _build_task >= 0:
		if not WorkerThreadPool.is_task_completed(_build_task):
			return
		finish_build()
	if _path_task >= 0:
		if not WorkerThreadPool.is_task_completed(_path_task):
			return
		WorkerThreadPool.wait_for_task_completion(_path_task)
		_path_task = -1
		_done[_job] = _job_path
	if is_ready and not _queue.is_empty():
		_job = _queue[0]
		_queue.remove_at(0)
		_job_ends = _queue_ends.pop_front()
		_path_task = WorkerThreadPool.add_task(_search, false, "Machine path")


## Ask for a path between two ground points (x, z). Returns a ticket for take().
func request(from: Vector2, to: Vector2) -> int:
	var ticket := _next_ticket
	_next_ticket += 1
	_queue.append(ticket)
	_queue_ends.append(Vector4(from.x, from.y, to.x, to.y))
	return ticket


## True once the path of a ticket has been found, or found impossible.
func has(ticket: int) -> bool:
	return _done.has(ticket)


## Corner points of the path, the start left out. Empty when there is no way.
func take(ticket: int) -> PackedVector2Array:
	var path: PackedVector2Array = _done.get(ticket, PackedVector2Array())
	_done.erase(ticket)
	return path


## Make a place unattractive after somebody got stuck there.
func discourage(at: Vector2, radius: float) -> void:
	if not is_ready or _path_task >= 0:
		return
	var reach := int(ceilf(radius / cell))
	var middle := cell_of(at)
	for z in range(middle.y - reach, middle.y + reach + 1):
		for x in range(middle.x - reach, middle.x + reach + 1):
			if x < 0 or z < 0 or x >= side or z >= side or costs[z * side + x] == SOLID:
				continue
			costs[z * side + x] = minf(costs[z * side + x] * 3.0, 60.0)
			_grid.set_point_weight_scale(Vector2i(x, z), costs[z * side + x])


func cell_of(at: Vector2) -> Vector2i:
	return Vector2i(((at - origin) / cell).round()).clampi(0, side - 1)


func middle_of(at: Vector2i) -> Vector2:
	return origin + Vector2(at) * cell


## Cost of one metre at a ground point, SOLID where a machine may not walk.
func cost_at(at: Vector2) -> float:
	if not is_ready:
		return 1.0
	var c := cell_of(at)
	return costs[c.y * side + c.x]


## The closest cell a machine may stand in, for goals in a lake or a church.
func nearest_open(at: Vector2) -> Vector2:
	if cost_at(at) != SOLID:
		return at
	var open := _open_cell(cell_of(at))
	return middle_of(open) if open.x >= 0 else at


# --- On the worker thread -------------------------------------------------------------
func _build() -> void:
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	costs.resize(side * side)
	for z in side:
		for x in side:
			var p := origin + Vector2(x, z) * cell
			heights[z * side + x] = _world.get_height(p.x, p.y)
	var quarter := cell * 0.25
	var edge := absf(origin.x) - BORDER
	for z in side:
		for x in side:
			var i := z * side + x
			var p := origin + Vector2(x, z) * cell
			if maxf(absf(p.x), absf(p.y)) > edge:
				costs[i] = SOLID
				continue
			var h := heights[i]
			var slope := maxf(absf(heights[z * side + x + 1] - heights[z * side + x - 1]), absf(heights[(z + 1) * side + x] - heights[(z - 1) * side + x])) / (2.0 * cell)
			var deep := 0.0
			var wet := 0
			for probe: Vector2 in _PROBES:
				var q := p + probe * quarter
				var d := _world.get_water_depth(q.x, q.y)
				deep = maxf(deep, d)
				wet += int(d > 0.4)
			var cost := 1.0 + 9.0 * slope * slope + 0.5 * wet
			if deep > 1.2:
				cost += 5.0 * deep
			if slope > STEEP or (deep > DEEP and wet >= 4):
				cost = SOLID
			costs[i] = cost
	_add_buildings(heights)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, side, side)
	grid.cell_size = Vector2.ONE * cell
	grid.offset = origin
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for z in side:
		for x in side:
			var cost := costs[z * side + x]
			if cost == SOLID:
				grid.set_point_solid(Vector2i(x, z), true)
			elif cost > 1.01:
				grid.set_point_weight_scale(Vector2i(x, z), cost)
	_grid = grid


func _add_buildings(heights: PackedFloat32Array) -> void:
	for i in range(0, _blockers.size(), 6):
		var at := Vector2(_blockers[i], _blockers[i + 1])
		var middle := cell_of(at)
		var tall := _blockers[i + 5] - heights[middle.y * side + middle.x] > TALL
		var room := TALL_ROOM if tall else 6.0
		var reach := int(ceilf((maxf(_blockers[i + 2], _blockers[i + 3]) + room) / cell))
		for z in range(maxi(middle.y - reach, 0), mini(middle.y + reach, side - 1) + 1):
			for x in range(maxi(middle.x - reach, 0), mini(middle.x + reach, side - 1) + 1):
				var k := z * side + x
				var p := origin + Vector2(x, z) * cell
				if costs[k] == SOLID or HarrowFooting.distance_to_box(p.x, p.y, _blockers, i) > room:
					continue
				costs[k] = SOLID if tall else minf(costs[k] + 0.35, 4.0)


func _search() -> void:
	_job_path = PackedVector2Array()
	var from := _open_cell(cell_of(Vector2(_job_ends.x, _job_ends.y)))
	var to := _open_cell(cell_of(Vector2(_job_ends.z, _job_ends.w)))
	if from.x < 0 or to.x < 0:
		return
	var raw := _grid.get_point_path(from, to, true)
	if raw.size() > 1:
		_job_path = _pull_tight(raw)
		# The true goal instead of the middle of its cell, unless that is blocked.
		if to == cell_of(Vector2(_job_ends.z, _job_ends.w)):
			_job_path[-1] = Vector2(_job_ends.z, _job_ends.w)
	elif raw.size() == 1:
		_job_path = PackedVector2Array([Vector2(_job_ends.z, _job_ends.w)])


## The next open cell around one, in growing squares. (-1, -1) when there is none.
func _open_cell(at: Vector2i) -> Vector2i:
	for reach in 12:
		var best := Vector2i(-1, -1)
		var best_cost := INF
		for z in range(maxi(at.y - reach, 0), mini(at.y + reach, side - 1) + 1):
			for x in range(maxi(at.x - reach, 0), mini(at.x + reach, side - 1) + 1):
				var cost := costs[z * side + x]
				if cost != SOLID and cost < best_cost:
					best_cost = cost
					best = Vector2i(x, z)
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Leave out every corner that is not needed: a straight line may replace a stretch
## when it costs no more than the stretch does.
func _pull_tight(raw: PackedVector2Array) -> PackedVector2Array:
	var spent := PackedFloat32Array([0.0])
	for i in range(1, raw.size()):
		spent.append(spent[i - 1] + _line_cost(raw[i - 1], raw[i]))
	var out := PackedVector2Array()
	var i := 0
	while i < raw.size() - 1:
		var next := i + 1
		var stride := 24
		while stride > 0:
			var j := mini(next + stride, raw.size() - 1)
			if j > next and _line_cost(raw[i], raw[j]) <= (spent[j] - spent[i]) * 1.02:
				next = j
			else:
				stride /= 2
		out.append(raw[next])
		i = next
	return out


## What walking a straight line costs, INF when it touches a solid cell.
func _line_cost(a: Vector2, b: Vector2) -> float:
	var length := a.distance_to(b)
	var steps := maxi(int(length / (cell * 0.5)), 1)
	var sum := 0.0
	for k in steps:
		var c := cell_of(a.lerp(b, (k + 0.5) / steps))
		var cost := costs[c.y * side + c.x]
		if cost == SOLID:
			return INF
		sum += cost
	return sum * length / steps
