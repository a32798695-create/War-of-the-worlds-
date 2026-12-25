class_name UiModeStreet
extends RefCounted
## The street of the mode page as one mesh for the roads' own material (paving.gdshader): tarmac,
## kerbs and pavements through the town, then a narrow lane up the hillside to the machine.

const HALF := 3.6
const PAVEMENT := 2.4
const KERB := 0.12
## From where to where the town's street runs along z.
const FROM := 46.0
const TO := -96.0
const STEP := 6.0
const LANE_HALF := 1.9
## The lane: middle of its bed, along z.
const LANE_TO := -262.0

## What a surface is, see paving.gdshaderinc.
const TARMAC := 3
const TRACK := 22
const PATH := 16
const FACE := 17

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()


## Any thread.
static func build() -> ArrayMesh:
	return UiModeStreet.new()._make()


## Where the lane runs at a place on the hillside.
static func lane_x(z: float) -> float:
	var up := TO - z
	return -13.0 * smoothstep(0.0, 80.0, up) + 9.0 * sin(up * 0.035) * smoothstep(20.0, 90.0, up)


func _make() -> ArrayMesh:
	var z := FROM
	while z > TO + 0.1:
		var next := maxf(z - STEP, TO)
		var worn := smoothstep(TO, TO + 14.0, z)
		_flat(TARMAC, Vector2(-HALF, HALF), z, next, Vector2.ZERO, Vector2(HALF, 0.0), Color(worn, 0.4, 0))
		for side: float in [-1.0, 1.0]:
			_path(side, z, next)
		z = next
	while z > LANE_TO:
		var next := z - STEP
		_flat(TRACK, Vector2(-LANE_HALF, LANE_HALF), z, next, Vector2(lane_x(z), lane_x(next)), Vector2(LANE_HALF, 0.0), Color(1.0, 0.4, 0), true)
		z = next
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A piece that lies: `across` its left and right edge, `shift` how far its middle is moved at both ends.
func _flat(kind: int, across: Vector2, z: float, next: float, shift: Vector2, extra: Vector2, color: Color, on_land := false, y := 0.0, mirrored := false) -> void:
	var first := _points.size()
	for end: int in [1, 0]:
		var at := next if end == 1 else z
		for x: float in [across.x, across.y]:
			var place := Vector3(x + (shift.y if end == 1 else shift.x), y, at)
			if on_land:
				place.y = UiModeGround.height(place.x, at) + UiModeGround.SUNK + 0.03
			_points.append(place)
			_normals.append(Vector3.UP)
			_uv.append(Vector2(absf(x) - HALF if mirrored else x, at))
			_uv2.append(Vector2(kind, extra.x))
			_colors.append(color)
	_index.append_array([first, first + 1, first + 3, first, first + 3, first + 2])


## Kerb and pavement on one side, a little higher than the road.
func _path(side: float, z: float, next: float) -> void:
	var inner := HALF * side
	var outer := (HALF + PAVEMENT) * side
	_flat(PATH, Vector2(minf(inner, outer), maxf(inner, outer)), z, next, Vector2.ZERO, Vector2(PAVEMENT, 0.0), Color(0, 0.8 if side > 0.0 else 0.2, 0), false, KERB, true)
	var first := _points.size()
	for at: float in [z, next]:
		for y: float in [-0.10, KERB]:
			_points.append(Vector3(inner, y, at))
			_normals.append(Vector3(-side, 0, 0))
			_uv.append(Vector2(at, y - KERB + 0.07))
			_uv2.append(Vector2(FACE, 0))
			_colors.append(Color(0, 0.5, 0))
	if side > 0.0:
		_index.append_array([first, first + 1, first + 3, first, first + 3, first + 2])
	else:
		_index.append_array([first, first + 3, first + 1, first, first + 2, first + 3])
