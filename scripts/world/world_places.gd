class_name WorldPlaces
extends RefCounted
## Settlements, sites, walking graphs, doors and gathering spots, turned from the tables
## into the contract classes. Built once while loading; read-only afterwards.

var settlements: Array[SettlementInfo] = []

var _sites: Dictionary[StringName, Array] = {}
var _graphs: Array[WalkGraph] = []
var _doors: Array[PackedVector3Array] = []
var _spots: Array = []


func setup(data: WorldData, ground: WorldGround) -> void:
	var t := data.tables
	var kinds: Array = t["spot_kinds"]
	for i: int in (t["settlements"] as Array).size():
		var row: Dictionary = t["settlements"][i]
		var info := SettlementInfo.new()
		info.index = i
		info.name = str(row["name"])
		info.kind = SettlementInfo.Kind[str(row["kind"])]
		info.center = _on_ground(ground, float(row["center"][0]), float(row["center"][1]))
		info.radius = float(row["radius"])
		info.population = int(row["population"])
		info.plaza = _on_ground(ground, float(row["plaza"][0]), float(row["plaza"][1]))
		settlements.append(info)
		_graphs.append(_graph(t.get("walk_points_%d" % i, PackedFloat32Array()), t.get("walk_edges_%d" % i, PackedInt32Array()), ground))
		var doors := PackedVector3Array()
		var flat: PackedFloat32Array = t.get("doors_%d" % i, PackedFloat32Array())
		for k in range(0, flat.size(), 2):
			doors.append(_on_ground(ground, flat[k], flat[k + 1]))
		_doors.append(doors)
		var spots: Array[SocialSpot] = []
		var s: PackedFloat32Array = t.get("spots_%d" % i, PackedFloat32Array())
		for k in range(0, s.size(), 5):
			spots.append(SocialSpot.make(StringName(str(kinds[int(s[k])])), _on_ground(ground, s[k + 1], s[k + 2]), s[k + 3], int(s[k + 4])))
		_spots.append(spots)
	for row: Array in t["sites"]:
		var kind := StringName(str(row[0]))
		if not _sites.has(kind):
			var fresh: Array[SiteInfo] = []
			_sites[kind] = fresh
		_sites[kind].append(SiteInfo.make(kind, str(row[1]), _on_ground(ground, float(row[2]), float(row[3])), float(row[4]), float(row[5])))


func sites(kind: StringName) -> Array[SiteInfo]:
	var found: Array[SiteInfo] = []
	if _sites.has(kind):
		found.assign(_sites[kind])
	return found


func graph(index: int) -> WalkGraph:
	return _graphs[index] if index >= 0 and index < _graphs.size() else null


func doors(index: int) -> PackedVector3Array:
	return _doors[index] if index >= 0 and index < _doors.size() else PackedVector3Array()


func spots(index: int) -> Array[SocialSpot]:
	var none: Array[SocialSpot] = []
	return _spots[index] if index >= 0 and index < _spots.size() else none


func _on_ground(ground: WorldGround, x: float, z: float) -> Vector3:
	return Vector3(x, ground.floor_height(x, z), z)


func _graph(points: PackedFloat32Array, edges: PackedInt32Array, ground: WorldGround) -> WalkGraph:
	var graph_ := WalkGraph.new()
	for k in range(0, points.size(), 3):
		graph_.points.append(_on_ground(ground, points[k], points[k + 1]))
	graph_.edges = edges
	graph_.build()
	return graph_
