class_name InteriorPlan
extends RefCounted
## One layout of a house model in its own frame: rooms, floors, stairs, doors. Answers where a point is.

const HEAD := 0.45                 ## A floor may lie this much above the point asked for.


class Zone:
	var poly: PackedVector2Array
	var low: Vector2
	var high: Vector2
	var y0: float
	var planes: PackedVector3Array
	var room: int
	var has_floor: bool

	func covers(x: float, z: float, grow := 0.0) -> bool:
		if x < low.x - grow or x > high.x + grow or z < low.y - grow or z > high.y + grow:
			return false
		var b := poly[poly.size() - 1]
		for a in poly:
			# The outline runs with the room on its left as seen from above with z to the back.
			var d := (a - b).normalized()
			if d.x * (z - b.y) - d.y * (x - b.x) < -grow:
				return false
			b = a
		return true

	func top(x: float, z: float) -> float:
		var y := 100.0
		for p in planes:
			y = minf(y, p.x * x + p.y * z + p.z)
		return y


class Flight:
	var into: Transform3D
	var width: float
	var going: float
	var rise: float
	var count: int
	var y: float


var data: Dictionary
var rooms: Array
var doors: Array
## Boxes one bumps into, eight numbers each: middle, half size, turn about y, 1 for walls.
var solids: PackedFloat32Array
## Bodies with more corners: all corners in a row, then for each how many and whether it is part of the stairs.
var prisms: PackedVector3Array
var prism_size: PackedInt32Array
var zones: Array[Zone] = []
var flights: Array[Flight] = []

## Metres the ground outside comes above the floor: the floor is raised by them, whatever stands on it is
## squeezed a little below half a metre (see interior.gdshaderinc).
var lift := 0.0

var _last := 0
var _air: Array[PackedByteArray] = []


func _init(table: WorldTables) -> void:
	data = table.data
	rooms = data["rooms"]
	doors = data["doors"]
	solids = InteriorStore.floats(data, "solids")
	prisms = InteriorStore.vectors(data, "prisms")
	prism_size = InteriorStore.ints(data, "prism_size")
	for s in (data["air"] as Array).size():
		_air.append(InteriorStore.bytes(data, "air%d" % s))
	for z: Dictionary in data["zones"]:
		var zone := Zone.new()
		zone.low = Vector2(INF, INF)
		zone.high = Vector2(-INF, -INF)
		for p: Array in z["poly"]:
			var at := Vector2(p[0], p[1])
			zone.poly.append(at)
			zone.low = zone.low.min(at)
			zone.high = zone.high.max(at)
		for p: Array in z["planes"]:
			zone.planes.append(Vector3(p[0], p[1], p[2]))
		zone.y0 = z["y0"]
		zone.room = int(z["room"])
		zone.has_floor = z["floor"]
		zones.append(zone)
	# What lies between two rooms belongs to one of them.
	for d: Dictionary in doors:
		var middle := vector(d["middle"])
		var normal := vector(d["normal"])
		var zone := Zone.new()
		var half := Vector2(absf(normal.z) * float(d["width"]) * 0.5 + absf(normal.x) * 0.30, absf(normal.x) * float(d["width"]) * 0.5 + absf(normal.z) * 0.30)
		var at := Vector2(middle.x, middle.z)
		zone.low = at - half
		zone.high = at + half
		zone.poly = [zone.low, Vector2(zone.high.x, zone.low.y), zone.high, Vector2(zone.low.x, zone.high.y)]
		zone.y0 = middle.y - float(d["height"]) * 0.5
		zone.planes = [Vector3(0.0, 0.0, zone.y0 + float(d["height"]))]
		zone.room = int(d["a"])
		zone.has_floor = true
		zones.append(zone)
	for f: Dictionary in data["flights"]:
		var flight := Flight.new()
		flight.into = transform(f["M"])
		flight.width = f["width"]
		flight.going = f["going"]
		flight.rise = f["rise"]
		flight.count = int(f["n"])
		flight.y = f["y"]
		flights.append(flight)


static func vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## Rows of a 3 x 4 matrix.
static func transform(m: Array) -> Transform3D:
	return Transform3D(Vector3(m[0], m[4], m[8]), Vector3(m[1], m[5], m[9]), Vector3(m[2], m[6], m[10]), Vector3(m[3], m[7], m[11]))


func raised(y: float) -> float:
	return y + lift * (1.0 - clampf(y * 2.0, 0.0, 1.0))


## The zone a point is in, or -1. Rooms above one another are told apart by their floors.
func zone_at(at: Vector3) -> int:
	if _fits(_last, at):
		return _last
	for i in zones.size():
		if _fits(i, at):
			_last = i
			return i
	return -1


func room_at(at: Vector3) -> int:
	var i := zone_at(at)
	return -1 if i < 0 else zones[i].room


## Height of the floor or of the step under a point, or -INF outside.
func floor_at(at: Vector3) -> float:
	var i := zone_at(at)
	if i < 0:
		return -INF
	var y := zones[i].y0
	for f in flights:
		var p := f.into * at
		if p.x < -0.02 or p.x > f.width + 0.02 or p.z > 0.02 or p.z < -f.going * f.count:
			continue
		var step := f.y + minf(ceilf(maxf(-p.z, 0.001) / f.going), f.count) * f.rise
		if step < at.y + HEAD:
			y = maxf(y, step)
	return raised(y)


## The floor of the storey a point is in.
func level_at(at: Vector3) -> float:
	var out := 0.0
	for level: Array in data["levels"]:
		if at.y > float(level[0]) - 0.6:
			out = level[0]
	return out


## What was baked for the air at breast height near a point, still as fourth roots: daylight, main lamps, small
## lamps, those of the room next door.
func air_at(at: Vector3) -> Color:
	var air: Array = data["air"]
	var s := air.size() - 1
	while s > 0 and at.y < float(data["levels"][s][0]) - 0.6:
		s -= 1
	var g: Dictionary = air[s]
	var i := clampi(int((at.x - float(g["x0"])) / float(g["step"])), 0, int(g["nx"]) - 1)
	var j := clampi(int((at.z - float(g["z0"])) / float(g["step"])), 0, int(g["nz"]) - 1)
	var bytes := _air[s]
	var n := (j * int(g["nx"]) + i) * 4
	return Color(bytes[n] / 255.0, bytes[n + 1] / 255.0, bytes[n + 2] / 255.0, bytes[n + 3] / 255.0)


func on_stairs(at: Vector3) -> bool:
	for f in flights:
		var p := f.into * at
		if p.x > 0.0 and p.x < f.width and p.z < 0.0 and p.z > -f.going * f.count and at.y > f.y + 0.1:
			return true
	return false


func _fits(i: int, at: Vector3) -> bool:
	var zone := zones[i]
	return at.y > zone.y0 - HEAD and at.y < zone.top(at.x, at.z) + 0.15 and zone.covers(at.x, at.z, 0.06)
