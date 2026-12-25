class_name UiModeGround
extends RefCounted
## The land of the mode page: a flat for the town, a hillside north of it where the machine
## stands, hills all around. One function gives the height, one mesh shows it.
##
## Stage space: the street runs along z, the machine stands towards -Z.

## Lines of the grid: from, to, metres between two lines.
const ACROSS: Array[Vector3] = [Vector3(-900, -300, 60), Vector3(-300, -90, 21), Vector3(-90, 110, 5), Vector3(110, 320, 21), Vector3(320, 920, 60)]
const ALONG: Array[Vector3] = [Vector3(-900, -360, 54), Vector3(-360, -280, 16), Vector3(-280, -90, 5), Vector3(-90, 80, 17), Vector3(80, 320, 24), Vector3(320, 920, 60)]
## The hillside begins here and rises by this much each metre.
const FOOT := -98.0
const SLOPE := 0.235
## Half width of the bed under the street, and how deep the ground lies there.
const BED := 9.0
const SUNK := 0.12


## Metres over the street.
static func height(x: float, z: float) -> float:
	var up := maxf(FOOT - z, 0.0)
	# It starts gently and runs out into the hill behind.
	var side := up * SLOPE * smoothstep(0.0, 34.0, up)
	side = minf(side, 46.0 + (side - 46.0) * 0.22)
	var away := Vector2(x, z + 60.0).length()
	var hills := smoothstep(150.0, 760.0, away) * (46.0 + 26.0 * sin(x * 0.0061 + 0.8) + 20.0 * sin(z * 0.0083 + x * 0.0032) + 12.0 * sin(x * 0.017 - z * 0.011))
	var rough := smoothstep(4.0, 60.0, up) * (0.8 * sin(x * 0.061 + z * 0.043) + 0.5 * sin(x * 0.13 - z * 0.11 + 1.7) + 0.22 * sin(x * 0.31 + z * 0.27))
	return maxf(side, hills * 0.62) + minf(side, hills) * 0.18 + rough - SUNK


## Any thread.
static func build() -> ArrayMesh:
	var xs := _lines(ACROSS)
	var zs := _lines(ALONG)
	var wide := xs.size()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var count := wide * zs.size()
	points.resize(count)
	normals.resize(count)
	colors.resize(count)
	tangents.resize(count * 4)
	var k := 0
	for z in zs:
		for x in xs:
			points[k] = Vector3(x, height(x, z), z)
			var n := Vector3(height(x - 1.0, z) - height(x + 1.0, z), 2.0, height(x, z - 1.0) - height(x, z + 1.0)).normalized()
			normals[k] = n
			var t := Vector3(n.y, -n.x, 0.0).normalized()
			tangents[k * 4] = t.x
			tangents[k * 4 + 1] = t.y
			tangents[k * 4 + 2] = t.z
			tangents[k * 4 + 3] = 1.0
			# Trodden between the houses, grown over everywhere else.
			var yard := (1.0 - smoothstep(70.0, 100.0, absf(x))) * smoothstep(FOOT, FOOT + 18.0, z) * (1.0 - smoothstep(60.0, 90.0, z))
			colors[k] = Color(0.24 + 0.30 * yard, 0.0, 0.5 + 0.35 * sin(x * 0.041 + 1.0) * sin(z * 0.033))
			k += 1
	var index := PackedInt32Array()
	for row in zs.size() - 1:
		for i in wide - 1:
			var a := row * wide + i
			index.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _lines(parts: Array[Vector3]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part in parts:
		var steps := roundi((part.y - part.x) / part.z)
		for i in steps:
			out.append(lerpf(part.x, part.y, float(i) / steps))
	out.append(parts[-1].y)
	return out
