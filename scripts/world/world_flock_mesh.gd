class_name WorldFlockMesh
extends RefCounted
## Builds the mesh of a flock: many birds in one, all at the origin and one metre from wing tip to
## wing tip, looking along -Z. shaders/world/bird.gdshader brings every one to its place.

const BODY := 0.0
const WING := 1.0
const TAIL := 2.0
const BEAK := 3.0
const LEG := 4.0
## Rings of the body from the head to the rump: z, half width, half height, height of the middle.
const RINGS: Array[Vector4] = [
	Vector4(-0.232, 0.013, 0.013, 0.018), Vector4(-0.200, 0.031, 0.033, 0.021), Vector4(-0.155, 0.031, 0.034, 0.014), Vector4(-0.075, 0.053, 0.056, -0.003),
	Vector4(0.030, 0.050, 0.047, -0.003), Vector4(0.120, 0.028, 0.026, 0.004), Vector4(0.175, 0.014, 0.010, 0.008),
]
const PLAIN_RINGS: Array[Vector4] = [Vector4(-0.215, 0.020, 0.022, 0.018), Vector4(-0.070, 0.052, 0.054, -0.002), Vector4(0.150, 0.018, 0.016, 0.006)]
## Edge of a wing along the span: x, front, back.
const EDGE: Array[Vector3] = [Vector3(0.045, -0.092, 0.060), Vector3(0.140, -0.118, 0.066), Vector3(0.240, -0.126, 0.052), Vector3(0.355, -0.088, 0.052)]
## Ends of the tail feathers: x, z.
const FAN: Array[Vector2] = [Vector2(-0.080, 0.285), Vector2(-0.040, 0.318), Vector2(0.0, 0.326), Vector2(0.040, 0.318), Vector2(0.080, 0.285)]
const PLAIN_FAN: Array[Vector2] = [Vector2(-0.075, 0.300), Vector2(0.075, 0.300)]
## The long feathers at the end of the wing, front one first: tips.
const FINGERS: Array[Vector2] = [Vector2(0.478, -0.050), Vector2(0.500, -0.004), Vector2(0.480, 0.042), Vector2(0.428, 0.072)]

var _at := PackedVector3Array()
var _normal := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _index := PackedInt32Array()
var _who := 0.0


static func build(birds: int, plain: bool) -> ArrayMesh:
	var maker := WorldFlockMesh.new()
	for i in birds:
		maker._who = (i + 0.5) / birds
		maker._bird(plain)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = maker._at
	arrays[Mesh.ARRAY_NORMAL] = maker._normal
	arrays[Mesh.ARRAY_TEX_UV] = maker._uv
	arrays[Mesh.ARRAY_TEX_UV2] = maker._uv2
	arrays[Mesh.ARRAY_INDEX] = maker._index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _bird(plain: bool) -> void:
	_body(PLAIN_RINGS if plain else RINGS, 3 if plain else 6)
	for hand: float in [-1.0, 1.0]:
		_wing(hand, plain)
	_tail(plain)
	if not plain:
		_beak()
		for hand: float in [-1.0, 1.0]:
			_leg(hand)


func _point(at: Vector3, normal: Vector3, uv: Vector2, part: float) -> int:
	_at.append(at)
	_normal.append(normal)
	_uv.append(uv)
	_uv2.append(Vector2(_who, part))
	return _at.size() - 1


func _face(a: int, b: int, c: int) -> void:
	_index.append_array([a, b, c])


func _body(rings: Array[Vector4], sides: int) -> void:
	var first := _at.size()
	for ring in rings:
		for s in sides:
			var a := TAU * (s + 0.25) / sides
			var out := Vector3(cos(a) * ring.y, sin(a) * ring.z, 0.0)
			_point(Vector3(out.x, out.y + ring.w, ring.x), Vector3(cos(a), sin(a), 0.0), Vector2.ZERO, BODY)
	for r in rings.size() - 1:
		for s in sides:
			var a := first + r * sides + s
			var b := first + r * sides + (s + 1) % sides
			_face(a, b, a + sides)
			_face(b, b + sides, a + sides)


func _wing(hand: float, plain: bool) -> void:
	var up := Vector3.UP
	var last := EDGE.size() - 1
	var row := PackedInt32Array()
	for i in EDGE.size():
		if plain and i == 1:
			continue
		var e := EDGE[i]
		var share := (e.x - EDGE[0].x) / (FINGERS[1].x - EDGE[0].x)
		row.append(_point(Vector3(hand * e.x, 0.022, e.y), up, Vector2(share, 0.0), WING))
		row.append(_point(Vector3(hand * e.x, 0.014, e.z), up, Vector2(share, 1.0), WING))
	for i in range(0, row.size() - 2, 2):
		_face(row[i], row[i + 2], row[i + 1])
		_face(row[i + 1], row[i + 2], row[i + 3])
	var front := row[-2]
	var back := row[-1]
	if plain:
		var tip := _point(Vector3(hand * 0.49, 0.018, 0.0), up, Vector2(1.0, 0.5), WING)
		_face(front, tip, back)
		return
	# Between two feathers the edge comes back towards the hand.
	var e := EDGE[last]
	var share := (e.x - EDGE[0].x) / (FINGERS[1].x - EDGE[0].x)
	var previous := front
	for i in FINGERS.size():
		var f := FINGERS[i]
		var tip := _point(Vector3(hand * f.x, 0.018, f.y), up, Vector2(1.0, i / 3.0), WING)
		var next := back
		if i < FINGERS.size() - 1:
			var notch := (f + FINGERS[i + 1]) * 0.5
			next = _point(Vector3(hand * lerpf(e.x, notch.x, 0.52), 0.018, lerpf((e.y + e.z) * 0.5, notch.y, 0.75)), up, Vector2(lerpf(share, 1.0, 0.5), (i + 0.5) / 3.0), WING)
			_face(previous, tip, next)
			_face(previous, next, back)
		else:
			_face(previous, tip, back)
		previous = next


func _tail(plain: bool) -> void:
	var up := Vector3.UP
	var root := _point(Vector3(0.0, 0.010, 0.140), up, Vector2.ZERO, TAIL)
	var previous := -1
	for e in PLAIN_FAN if plain else FAN:
		var next := _point(Vector3(e.x, 0.004, e.y), up, Vector2.ZERO, TAIL)
		if previous >= 0:
			_face(root, previous, next)
		previous = next


func _beak() -> void:
	var tip := _point(Vector3(0.0, 0.006, -0.292), Vector3.FORWARD, Vector2.ZERO, BEAK)
	var top := _point(Vector3(0.0, 0.030, -0.230), Vector3.UP, Vector2.ZERO, BEAK)
	var left := _point(Vector3(-0.012, 0.008, -0.230), Vector3.LEFT, Vector2.ZERO, BEAK)
	var right := _point(Vector3(0.012, 0.008, -0.230), Vector3.RIGHT, Vector2.ZERO, BEAK)
	_face(tip, top, left)
	_face(tip, right, top)
	_face(tip, left, right)


func _leg(hand: float) -> void:
	var out := Vector3(hand, 0.0, 0.0)
	var a := _point(Vector3(hand * 0.022, -0.030, 0.012), out, Vector2.ZERO, LEG)
	var b := _point(Vector3(hand * 0.022, -0.030, 0.026), out, Vector2.ZERO, LEG)
	var c := _point(Vector3(hand * 0.026, -0.165, 0.050), out, Vector2.ZERO, LEG)
	_face(a, b, c)
