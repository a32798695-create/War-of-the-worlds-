class_name NavLayer
extends WorldLayer
## Walkable surface around settlements for people close to the player: one navigation
## region per cell, baked in a background thread from the analytic ground, the footprints of
## buildings, and everything else that stops a person: fences, walls, hedges, trunks and open
## holes. A cell is baked again once things have been knocked down in it.
##
## Along their common border two cells have the same corners at the same height (_sew), so the map
## joins them by comparing corners. Left to itself the engine compares every loose edge with every
## other one: seconds of work for each cell that comes, a hundred times as much.

const SIZE := 128.0
## The layer of a cell comes again after so many: further than cells are ever loaded.
const PATTERN := 5
const STEP := 4.0
const BORDER := 4.0
## Thinner things would slip between the cells of the bake.
const THIN := 0.16
## Neighbours meet in pieces of this length.
const SEAM := 1.0
## Seconds without further damage before a cell is baked again, and the longest wait.
const CALM := 1.5
const PATIENCE := 6.0

## Set to false before the world is loaded, and there is no walking map: about 10 MB less in a
## town, and no worker is busy with it.
static var wanted := true

var world: ValleyWorld

var _regions: Dictionary[int, RID] = {}
var _meshes: Dictionary[int, NavigationMesh] = {}
var _settled: Dictionary[int, bool] = {}
## Cells to bake again: seconds since the first and since the last change.
var _stale: Dictionary[int, Vector2] = {}
var _task := -1
var _task_key := -1
var _fresh: NavigationMesh


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	reach = 170.0
	slack = 60.0
	priority = 2.5
	for info in world.places.settlements:
		var r := info.radius + 30.0
		for cz in range(int((info.center.z - r + WorldData.HALF) / cell), int((info.center.z + r + WorldData.HALF) / cell) + 1):
			for cx in range(int((info.center.x - r + WorldData.HALF) / cell), int((info.center.x + r + WorldData.HALF) / cell) + 1):
				_settled[cz * side() + cx] = true
	world.scars.ground_changed.connect(_on_ground_changed)


func wants(key: int) -> bool:
	return wanted and _settled.has(key)


func build(key: int) -> Variant:
	var at := corner(key)
	var from := at - Vector2(BORDER, BORDER)
	var n := int((cell + BORDER * 2.0) / STEP)
	var ground := world.ground
	var points := PackedVector3Array()
	var wet := PackedByteArray()
	for r in n + 1:
		for c in n + 1:
			var x := from.x + c * STEP
			var z := from.y + r * STEP
			points.append(Vector3(x, ground.height(x, z), z))
			wet.append(1 if ground.water_depth(x, z) > 0.45 else 0)
	var faces := PackedVector3Array()
	for r in n:
		for c in n:
			var a := r * (n + 1) + c
			if wet[a] + wet[a + 1] + wet[a + n + 1] + wet[a + n + 2] > 0:
				continue
			faces.append_array([points[a], points[a + 1], points[a + n + 2], points[a], points[a + n + 2], points[a + n + 1]])
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(faces, Transform3D.IDENTITY)
	_add_decks(at, source)
	var list := ground.blockers(Vector3(at.x + cell * 0.5, 0, at.y + cell * 0.5), cell * 0.5 + BORDER)
	for o in range(0, list.size(), 6):
		var base := world.data.ground(list[o], list[o + 1]) - 4.0
		# What was driven off or taken away is listed far below the ground.
		if list[o + 5] <= base:
			continue
		var c := cos(list[o + 4])
		var s := sin(list[o + 4])
		var hw := list[o + 2]
		var hd := list[o + 3]
		var outline := PackedVector3Array()
		for q: Vector2 in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
			outline.append(Vector3(list[o] + q.x * c + q.y * s, 0, list[o + 1] - q.x * s + q.y * c))
		source.add_projected_obstruction(outline, base, list[o + 5] - base, false)
	_add_obstacles(key, Rect2(from, Vector2.ONE * (cell + BORDER * 2.0)), source)
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.5
	mesh.agent_max_slope = 48.0
	mesh.region_min_size = 6.0
	mesh.edge_max_error = 1.0
	mesh.border_size = BORDER
	mesh.filter_baking_aabb = AABB(Vector3(from.x, -50, from.y), Vector3(cell + BORDER * 2.0, 700, cell + BORDER * 2.0))
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	NavPieces.join(mesh)
	_sew(mesh, at)
	return mesh


## Cuts every edge on the border of the cell at whole metres. What is left over at the ends of an
## edge, less than a piece, leads nowhere.
func _sew(mesh: NavigationMesh, at: Vector2) -> void:
	var points := mesh.get_vertices()
	var polygons: Array[PackedInt32Array] = []
	for i in points.size():
		if _is_seam(points[i].x, at.x) and is_equal_approx(points[i].z, snappedf(points[i].z, SEAM)) or _is_seam(points[i].z, at.y) and is_equal_approx(points[i].x, snappedf(points[i].x, SEAM)):
			points[i].y = _seam_height(points[i])
	for p in mesh.get_polygon_count():
		var ring := mesh.get_polygon(p)
		var out := PackedInt32Array()
		for i in ring.size():
			out.append(ring[i])
			var a := points[ring[i]]
			var b := points[ring[(i + 1) % ring.size()]]
			var axis := Vector3.AXIS_Z if a.x == b.x and _is_seam(a.x, at.x) else (Vector3.AXIS_X if a.z == b.z and _is_seam(a.z, at.y) else -1)
			if axis < 0:
				continue
			var way := signf(b[axis] - a[axis])
			var cut := snappedf(a[axis] + way * SEAM * 0.501, SEAM)
			while (b[axis] - cut) * way > 0.01:
				if absf(cut - a[axis]) > 0.01:
					var corner_ := a.lerp(b, (cut - a[axis]) / (b[axis] - a[axis]))
					corner_[axis] = cut
					corner_.y = _seam_height(corner_)
					out.append(points.size())
					points.append(corner_)
				cut += way * SEAM
		polygons.append(out)
	mesh.clear_polygons()
	mesh.vertices = points
	for ring in polygons:
		mesh.add_polygon(ring)


func _is_seam(value: float, from: float) -> bool:
	return absf(value - from) < 0.01 or absf(value - from - cell) < 0.01


## The same from both sides: the ground there, or the bridge.
func _seam_height(p: Vector3) -> float:
	var low := world.ground.height(p.x, p.z)
	var high := world.ground.floor_height(p.x, p.z)
	return low if absf(low - p.y) < absf(high - p.y) else high


## Whatever else is in the way, also just beyond the border of the cell.
func _add_obstacles(key: int, area: Rect2, source: NavigationMeshSourceGeometryData3D) -> void:
	var n := side()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cx := key % n + dx
			var cz := key / n + dz
			if cx < 0 or cz < 0 or cx >= n or cz >= n:
				continue
			var other := cz * n + cx
			var runs := world.bodies.solid_runs(other)
			for o in range(0, runs.size(), 8):
				var a := Vector2(runs[o], runs[o + 2])
				var b := Vector2(runs[o + 3], runs[o + 5])
				if not area.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.5)):
					continue
				var along := (b - a).normalized() * 0.05
				var across := (b - a).normalized().orthogonal() * maxf(runs[o + 6], THIN)
				var low := minf(runs[o + 1], runs[o + 4]) - 1.5
				_block(source, [a - along - across, b + along - across, b + along + across, a - along + across], low, maxf(runs[o + 1], runs[o + 4]) + runs[o + 7] - low)
			if absi(dx) + absi(dz) == 0:
				var trunks := world.forest.trunks(other, world.damage.cell(other).trees)
				for o in range(0, trunks.size(), 5):
					var r := maxf(trunks[o + 3], THIN)
					var p := Vector2(trunks[o], trunks[o + 2])
					_block(source, [p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)], trunks[o + 1] - 1.0, 4.0)
				_add_posts(other, source)
	for hole in world.scars.open_holes():
		var middle := Vector2(hole.x, hole.y)
		var ring: Array[Vector2] = []
		for i in 12:
			ring.append(middle + Vector2.from_angle(TAU * i / 12.0) * hole.z)
		if area.intersects(Rect2(middle, Vector2.ZERO).grow(hole.z)):
			_block(source, ring, world.data.ground(middle.x, middle.y) - 40.0, 60.0)


## Benches, crates and the like. Whoever meets a mere post slides past it.
func _add_posts(key: int, source: NavigationMeshSourceGeometryData3D) -> void:
	var kinds: PackedInt32Array = world.data.tables["object_kind"]
	for row in world.bodies.standing_posts(key):
		var size := BodyLayer.POSTS[world.kit.names[kinds[row]]]
		if size.x < THIN:
			continue
		var at := world.structures.builder.place_of(row)
		var right := Vector2(at.basis.x.x, at.basis.x.z).normalized() * size.x
		var back := Vector2(at.basis.z.x, at.basis.z.z).normalized() * maxf(size.y if size.y > 0.0 else size.x, THIN)
		var p := Vector2(at.origin.x, at.origin.z)
		_block(source, [p - right - back, p + right - back, p + right + back, p - right + back], at.origin.y - 1.0, size.z + 1.0)


func _block(source: NavigationMeshSourceGeometryData3D, ring: Array[Vector2], base: float, tall: float) -> void:
	var outline := PackedVector3Array()
	for p in ring:
		outline.append(Vector3(p.x, 0.0, p.y))
	source.add_projected_obstruction(outline, base, tall, false)


## Bridge decks are walkable too.
func _add_decks(at: Vector2, source: NavigationMeshSourceGeometryData3D) -> void:
	var points: PackedFloat32Array = world.data.tables["deck_points"]
	for deck: Dictionary in world.data.tables["decks"]:
		if str(deck["kind"]) == "rail":
			continue
		var wide := float(deck["half"]) + float(deck["foot"])
		var start := int(deck["start"])
		var faces := PackedVector3Array()
		for k in range(start, start + int(deck["count"]) - 1):
			var a := Vector3(points[k * 3], points[k * 3 + 1], points[k * 3 + 2])
			if a.x < at.x - 40 or a.x > at.x + cell + 40 or a.z < at.y - 40 or a.z > at.y + cell + 40:
				continue
			var b := Vector3(points[k * 3 + 3], points[k * 3 + 4], points[k * 3 + 5])
			var side_ := (b - a).cross(Vector3.UP).normalized() * wide
			faces.append_array([a - side_, b - side_, b + side_, a - side_, b + side_, a + side_])
		if not faces.is_empty():
			source.add_faces(faces, Transform3D.IDENTITY)


func commit(key: int, payload: Variant, _until: int) -> bool:
	var mesh := payload as NavigationMesh
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_navigation_layers(region, 1 | _bit(key % side(), key / side()))
	NavigationServer3D.region_set_use_edge_connections(region, false)
	NavigationServer3D.region_set_navigation_mesh(region, mesh)
	NavigationServer3D.region_set_map(region, world.get_world_3d().navigation_map)
	_regions[key] = region
	_meshes[key] = mesh
	return true


## Layers for a search that only looks at the cells round `from` and `to`, instead of at every
## cell there is: 0.2 ms instead of 1.1 in a town, for the same way. They go into
## NavigationAgent3D.navigation_layers, or are the last argument of map_get_path(). `room` is how
## far the way may lead round things. All cells together are layer 1.
static func layers_between(from: Vector3, to: Vector3, room := 24.0) -> int:
	var area := Rect2(from.x, from.z, 0.0, 0.0).expand(Vector2(to.x, to.z)).grow(room)
	var low := ((area.position + Vector2.ONE * WorldData.HALF) / SIZE).floor()
	var high := ((area.end + Vector2.ONE * WorldData.HALF) / SIZE).floor()
	if high.x - low.x >= PATTERN or high.y - low.y >= PATTERN:
		return 1
	var bits := 0
	for cz in range(int(low.y), int(high.y) + 1):
		for cx in range(int(low.x), int(high.x) + 1):
			bits |= _bit(cx, cz)
	return bits


static func _bit(cx: int, cz: int) -> int:
	return 2 << (posmod(cz, PATTERN) * PATTERN + posmod(cx, PATTERN))


func has_cell(key: int) -> bool:
	return _regions.has(key)


## The region of every cell that is there.
func regions() -> Dictionary[int, RID]:
	return _regions


func drop(key: int) -> void:
	if _regions.has(key):
		NavigationServer3D.free_rid(_regions[key])
		_regions.erase(key)
		_meshes.erase(key)


# --- Changes ------------------------------------------------------------------------------------------

## Something in the cell has been knocked down or put in the way.
func renew(key: int) -> void:
	if _regions.has(key):
		_stale[key] = Vector2(_stale.get(key, Vector2.ZERO).x, 0.0)


func _on_ground_changed(position: Vector3, radius: float) -> void:
	for key: int in _regions:
		var at := corner(key)
		if Rect2(at, Vector2.ONE * cell).grow(radius).has_point(Vector2(position.x, position.z)):
			renew(key)


## One cell at a time, and only when nothing else is waiting to be built.
func update(_focus: Vector3, delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _regions.has(_task_key):
			_meshes[_task_key] = _fresh
			NavigationServer3D.region_set_navigation_mesh(_regions[_task_key], _fresh)
		_fresh = null
	for key: int in _stale.keys():
		var age := _stale[key] + Vector2(delta, delta)
		_stale[key] = age
		if not _regions.has(key):
			_stale.erase(key)
		elif _task < 0 and (age.y > CALM or age.x > PATIENCE):
			_stale.erase(key)
			_task_key = key
			_task = WorkerThreadPool.add_task(func() -> void: _fresh = build(key) as NavigationMesh, false, "paths again")


func release() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
