class_name InteriorWeaver
extends RefCounted
## Puts the meshes of a house together from its plan and the shared pieces. Runs beside the game and never touches
## the scene; what it makes is picked up when `is_done`.

const THINGS := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
const WALLS := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
const GLASS_KINDS: Dictionary[String, int] = {"pane": 0, "mirror": 1, "glass": 2, "frost": 2, "tv": 3}

var things: Array[ArrayMesh] = []          ## Joinery, doors and curtains of each storey.
var furniture: Array[ArrayMesh] = []       ## Of one room each: see rooms.
var rooms := PackedInt32Array()
var walls: Array[ArrayMesh] = []
var glass: ArrayMesh
var sheet: ImageTexture

var _plan: Dictionary
var _pieces: Dictionary
var _shapes: Dictionary[int, Shape] = {}
var _task := -1


## A piece of furniture as it was built, standing at zero.
class Shape:
	var pos: PackedVector3Array
	var nrm: PackedVector3Array
	var uv: PackedVector2Array
	var mark: PackedByteArray
	var steps: PackedInt32Array        ## Corners of its triangles, each as a step from the one before.
	var moves := false


func start(plan: Dictionary, pieces: Dictionary) -> void:
	_plan = plan
	_pieces = pieces
	_task = WorkerThreadPool.add_task(_weave, false, "Interiors")


func is_done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)


## Has to be called once for every start, before this is let go.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _weave() -> void:
	_gather()
	var storeys: Array = _plan["storeys"]
	for s in storeys.size():
		things.append(_trim(s))
		var light := InteriorStore.bytes(_plan, "light%d" % s)
		for group: Dictionary in storeys[s]["groups"]:
			furniture.append(_furnish(light, int(group["start"]), group["placed"]))
			rooms.append(int(group["room"]))
		walls.append(_enclose(s))
	_shapes.clear()
	glass = _glaze()
	sheet = ImageTexture.create_from_image(_unfold(InteriorStore.bytes(_plan, "sheet")))


## Takes the pieces this house needs out of the library, which stays squeezed.
func _gather() -> void:
	var wanted: Dictionary[int, bool] = {}
	for storey: Dictionary in _plan["storeys"]:
		for group: Dictionary in storey["groups"]:
			for p: Array in group["placed"]:
				wanted[int(p[0])] = true
	var groups: Array = _pieces["groups"]
	for g in groups.size():
		var first := int(groups[g]["first"])
		var corners: Array = groups[g]["corners"]
		var indices: Array = groups[g]["indices"]
		var moving: Array = groups[g]["moving"]
		if not range(first, first + corners.size()).any(func(item: int) -> bool: return wanted.has(item)):
			continue
		var raw := InteriorStore.bytes(_pieces, "group%d" % g)
		var n := 0
		for count: float in corners:
			n += int(count)
		var pos := raw.slice(0, n * 12).to_vector3_array()
		var nrm := raw.slice(n * 12, n * 24).to_vector3_array()
		var uv := raw.slice(n * 24, n * 32).to_vector2_array()
		var a := 0
		var i := n * 36
		for k in corners.size():
			var b := a + int(corners[k])
			var j := i + int(indices[k]) * 4
			if wanted.has(first + k):
				var shape := Shape.new()
				shape.pos = pos.slice(a, b)
				shape.nrm = nrm.slice(a, b)
				shape.uv = uv.slice(a, b)
				shape.mark = raw.slice(n * 32 + a * 4, n * 32 + b * 4)
				shape.steps = raw.slice(i, j).to_int32_array()
				shape.moves = int(moving[k]) == 1
				_shapes[first + k] = shape
			a = b
			i = j


func _trim(s: int) -> ArrayMesh:
	var key := "fit%d_" % s
	var pos := InteriorStore.vectors(_plan, key + "pos")
	return _mesh(pos, InteriorStore.vectors(_plan, key + "nrm"), InteriorStore.pairs(_plan, key + "uv"), InteriorStore.bytes(_plan, "light%d" % s).slice(0, pos.size() * 4), InteriorStore.bytes(_plan, key + "mark"), InteriorStore.corners(_plan, key + "idx"))


func _mesh(pos: PackedVector3Array, nrm: PackedVector3Array, uv: PackedVector2Array, light: PackedByteArray, mark: PackedByteArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = light
	arrays[Mesh.ARRAY_CUSTOM1] = mark
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	if not pos.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, THINGS)
	return mesh


func _furnish(light: PackedByteArray, start_at: int, placed: Array) -> ArrayMesh:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var mark := PackedByteArray()
	var idx := PackedInt32Array()
	for p: Array in placed:
		var shape := _shapes[int(p[0])]
		var place := InteriorPlan.transform(p.slice(2))
		var base := pos.size()
		pos.append_array(place * shape.pos)
		nrm.append_array(Transform3D(place.basis, Vector3.ZERO) * shape.nrm)
		uv.append_array(shape.uv)
		var from := mark.size()
		mark.append_array(shape.mark)
		if shape.moves and int(p[1]) >= 0:
			for i in range(from + 2, mark.size(), 4):
				if mark[i] > 0:
					mark[i] += int(p[1])
		idx.append_array(InteriorStore.add_up(shape.steps.duplicate(), base))
	return _mesh(pos, nrm, uv, light.slice(start_at * 4, (start_at + pos.size()) * 4), mark, idx)


func _enclose(s: int) -> ArrayMesh:
	var key := "wall%d_" % s
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = InteriorStore.vectors(_plan, key + "pos")
	arrays[Mesh.ARRAY_NORMAL] = InteriorStore.vectors(_plan, key + "nrm")
	arrays[Mesh.ARRAY_TEX_UV] = InteriorStore.pairs(_plan, key + "uv")
	arrays[Mesh.ARRAY_TEX_UV2] = InteriorStore.pairs(_plan, key + "uv2")
	arrays[Mesh.ARRAY_CUSTOM1] = InteriorStore.bytes(_plan, key + "mark")
	arrays[Mesh.ARRAY_INDEX] = InteriorStore.corners(_plan, key + "idx")
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, WALLS)
	return mesh


## All panes, mirrors and screens in one mesh.
func _glaze() -> ArrayMesh:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var mark := PackedByteArray()
	var idx := PackedInt32Array()
	for p: Dictionary in _plan["panes"]:
		var n := pos.size()
		for q: Array in p["pts"]:
			pos.append(InteriorPlan.vector(q))
		var normal := (pos[n + 1] - pos[n]).cross(pos[n + 3] - pos[n]).normalized()
		uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		for i in 4:
			nrm.append(normal)
			mark.append_array([GLASS_KINDS.get(p["kind"], 0), int(p["room"]), int(p["mover"]) + 1, 0])
		idx.append_array([n, n + 2, n + 1, n, n + 3, n + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM1] = mark
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, WALLS)
	return mesh


## The light of walls and floors comes as one grey picture with its four kinds side by side: daylight and main lamps
## above, small lamps and the lamps next door below.
func _unfold(bytes: PackedByteArray) -> Image:
	var grey := Image.new()
	grey.load_webp_from_buffer(bytes)
	grey.convert(Image.FORMAT_L8)
	var data := grey.get_data()
	var line := grey.get_width()
	var w := line >> 1
	var h := grey.get_height() >> 1
	var under := line * h
	var out := PackedInt32Array()
	out.resize(w * h)
	var i := 0
	for y in h:
		var a := y * line
		for x in w:
			out[i] = data[a] | data[a + w] << 8 | data[a + under] << 16 | data[a + under + w] << 24
			a += 1
			i += 1
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out.to_byte_array())
