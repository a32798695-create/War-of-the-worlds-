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
var _task := -1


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
	var storeys: Array = _plan["storeys"]
	for s in storeys.size():
		things.append(_trim(s))
		for group: Dictionary in storeys[s]["groups"]:
			furniture.append(_furnish(s, int(group["start"]), group["placed"]))
			rooms.append(int(group["room"]))
		walls.append(_enclose(s))
	glass = _glaze()
	sheet = ImageTexture.create_from_image(_unfold(_plan["sheet"]))


func _vectors(floats: PackedFloat32Array) -> PackedVector3Array:
	return floats.to_byte_array().to_vector3_array()


func _pairs(floats: PackedFloat32Array) -> PackedVector2Array:
	return floats.to_byte_array().to_vector2_array()


func _trim(s: int) -> ArrayMesh:
	var key := "fit%d_" % s
	var pos := _vectors(_plan[key + "pos"])
	return _mesh(pos, _vectors(_plan[key + "nrm"]), _plan[key + "uv"], (_plan["light%d" % s] as PackedByteArray).slice(0, pos.size() * 4), _plan[key + "mark"], _plan[key + "idx"])


func _mesh(pos: PackedVector3Array, nrm: PackedVector3Array, uv: PackedFloat32Array, light: PackedByteArray, mark: PackedByteArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = _pairs(uv)
	arrays[Mesh.ARRAY_CUSTOM0] = light
	arrays[Mesh.ARRAY_CUSTOM1] = mark
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	if not pos.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, THINGS)
	return mesh


func _furnish(s: int, start_at: int, placed: Array) -> ArrayMesh:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedFloat32Array()
	var mark := PackedByteArray()
	var idx := PackedInt32Array()
	var all_pos := _vectors(_pieces["pos"])
	var all_nrm := _vectors(_pieces["nrm"])
	var all_uv: PackedFloat32Array = _pieces["uv"]
	var all_mark: PackedByteArray = _pieces["mark"]
	var all_idx: PackedInt32Array = _pieces["idx"]
	var first: PackedInt32Array = _pieces["first"]
	var start: PackedInt32Array = _pieces["start"]
	var moving: PackedInt32Array = _pieces["moving"]
	for p: Array in placed:
		var item := int(p[0])
		var a := first[item]
		var b := first[item + 1]
		var place := InteriorPlan.transform(p.slice(2))
		var base := pos.size()
		pos.append_array(place * all_pos.slice(a, b))
		nrm.append_array(Transform3D(place.basis, Vector3.ZERO) * all_nrm.slice(a, b))
		uv.append_array(all_uv.slice(a * 2, b * 2))
		var from := mark.size()
		mark.append_array(all_mark.slice(a * 4, b * 4))
		if moving[item] and int(p[1]) >= 0:
			for i in range(from + 2, mark.size(), 4):
				if mark[i] > 0:
					mark[i] += int(p[1])
		var more := all_idx.slice(start[item], start[item + 1])
		for i in more.size():
			more[i] += base
		idx.append_array(more)
	return _mesh(pos, nrm, uv, (_plan["light%d" % s] as PackedByteArray).slice(start_at * 4, (start_at + pos.size()) * 4), mark, idx)


func _enclose(s: int) -> ArrayMesh:
	var key := "wall%d_" % s
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(_plan[key + "pos"])
	arrays[Mesh.ARRAY_NORMAL] = _vectors(_plan[key + "nrm"])
	arrays[Mesh.ARRAY_TEX_UV] = _pairs(_plan[key + "uv"])
	arrays[Mesh.ARRAY_TEX_UV2] = _pairs(_plan[key + "uv2"])
	arrays[Mesh.ARRAY_CUSTOM1] = _plan[key + "mark"]
	arrays[Mesh.ARRAY_INDEX] = _plan[key + "idx"]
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
