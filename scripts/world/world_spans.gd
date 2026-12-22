class_name WorldSpans
extends Node3D
## The long things that cross the valley: bridges and the dam, pylons, poles and wires.
## Few enough to stay loaded; the renderer culls them by distance.

const BRIDGES := "res://models/world/kit/bridges.res"
const DECKS := "res://models/world/ground/decks.res"
const TILE := 512.0
const MAST_REACH: Dictionary[String, float] = {"pylon": 3600.0, "pole_wood": 620.0}

var _rids: Array[RID] = []
var _physics: Array[RID] = []
var _keep: Array[Resource] = []
var _bridges: WorldMeshLibrary
var _decks: WorldMeshLibrary
## [mesh, how far it is drawn]
var _wires: Array[Array] = []


## Worker thread.
func load_all(data: WorldData) -> void:
	_bridges = load(BRIDGES) as WorldMeshLibrary
	_decks = load(DECKS) as WorldMeshLibrary
	_build_wires(data)


func build(world: ValleyWorld) -> void:
	var scenario := world.get_world_3d().scenario
	var t := world.data.tables
	for i: int in (t["decks"] as Array).size():
		var deck: Dictionary = t["decks"][i]
		var at := Transform3D(Basis.IDENTITY, Vector3(float(deck["mid"][0]), 0, float(deck["mid"][1])))
		var name := "deck_%02d" % i
		var body := _bridges.mesh(name)
		if body == null:
			body = _bridges.mesh(StringName(name))
		if body != null:
			_add(body.get_rid(), at, world.materials.prop, scenario, 4500.0 if str(deck["style"]) == "dam" else 1800.0, true)
		var road := _decks.mesh(name)
		if road == null:
			road = _decks.mesh(StringName(name))
		if road != null:
			_add(road.get_rid(), at, world.materials.decks, scenario, 900.0, false)
	_build_masts(world, scenario)
	for wire in _wires:
		var mesh := wire[0] as ArrayMesh
		_keep.append(mesh)
		_add(mesh.get_rid(), Transform3D.IDENTITY, world.materials.wire, scenario, wire[1], false)
	_wires.clear()
	_build_collision(world)


func _build_masts(world: ValleyWorld, scenario: RID) -> void:
	var t := world.data.tables
	var kinds: PackedInt32Array = t["object_kind"]
	var xform: PackedFloat32Array = t["object_xform"]
	for i in kinds.size():
		var kind := kinds[i]
		if not world.kit.resident[kind]:
			continue
		var o := i * 12
		var place := Transform3D(Vector3(xform[o], xform[o + 4], xform[o + 8]), Vector3(xform[o + 1], xform[o + 5], xform[o + 9]), Vector3(xform[o + 2], xform[o + 6], xform[o + 10]), Vector3(xform[o + 3], xform[o + 7], xform[o + 11]))
		_add(world.kit.mesh_for(kind, 0).get_rid(), place, world.materials.prop, scenario, MAST_REACH.get(world.kit.names[kind], 600.0), true)


func _add(mesh: RID, at: Transform3D, material: ShaderMaterial, scenario: RID, far: float, casts: bool) -> void:
	var rid := RenderingServer.instance_create2(mesh, scenario)
	RenderingServer.instance_set_transform(rid, at)
	RenderingServer.instance_geometry_set_material_override(rid, material.get_rid())
	RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, far, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_ON if casts else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	_rids.append(rid)


## One mesh of hanging ribbons per 512 m tile and thickness.
func _build_wires(data: WorldData) -> void:
	var rows: PackedFloat32Array = data.tables["wire_data"]
	var tiles: Dictionary[int, PackedInt32Array] = {}
	for o in range(0, rows.size(), 8):
		var x := (rows[o] + rows[o + 3]) * 0.5
		var z := (rows[o + 2] + rows[o + 5]) * 0.5
		var key := int((z + WorldData.HALF) / TILE) * 16 + int((x + WorldData.HALF) / TILE)
		if rows[o + 7] > 0.015:
			key += 256
		var list: PackedInt32Array = tiles.get(key, PackedInt32Array())
		list.append(o)
		tiles[key] = list
	for key: int in tiles:
		var points := PackedVector3Array()
		var along := PackedVector3Array()
		var edge := PackedVector2Array()
		var info := PackedVector2Array()
		var index := PackedInt32Array()
		var thick := key >= 256
		var parts := 14 if thick else 9
		for o in tiles[key]:
			var a := Vector3(rows[o], rows[o + 1], rows[o + 2])
			var b := Vector3(rows[o + 3], rows[o + 4], rows[o + 5])
			var base := points.size()
			for i in parts + 1:
				var u := float(i) / parts
				var hang := 4.0 * u * (1.0 - u)
				var p := a.lerp(b, u) - Vector3(0, rows[o + 6] * hang, 0)
				var d := (b - a) - Vector3(0, rows[o + 6] * 4.0 * (1.0 - 2.0 * u), 0)
				for s: float in [-1.0, 1.0]:
					points.append(p)
					along.append(d.normalized())
					edge.append(Vector2(u, s))
					info.append(Vector2(rows[o + 7] * 1000.0, hang * (0.5 if thick else 0.22)))
			for i in parts:
				var k := base + i * 2
				index.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = along
		arrays[Mesh.ARRAY_TEX_UV] = edge
		arrays[Mesh.ARRAY_TEX_UV2] = info
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_wires.append([mesh, 1500.0 if thick else 640.0])


## Decks and parapets as boxes; the dam also as a wall down to the valley floor.
func _build_collision(world: ValleyWorld) -> void:
	var space := world.get_world_3d().space
	var points: PackedFloat32Array = world.data.tables["deck_points"]
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, 1)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
	_physics.append(body)
	for deck: Dictionary in world.data.tables["decks"]:
		var wide := float(deck["half"]) + float(deck["foot"])
		var style := str(deck["style"])
		var start := int(deck["start"])
		var count := int(deck["count"])
		var k := start
		while k < start + count - 1:
			var j := mini(k + 3, start + count - 1)
			var a := Vector3(points[k * 3], points[k * 3 + 1], points[k * 3 + 2])
			var b := Vector3(points[j * 3], points[j * 3 + 1], points[j * 3 + 2])
			k = j
			if a.distance_to(b) < 0.01:
				continue
			var x := (b - a).normalized()
			var z := x.cross(Vector3.UP).normalized()
			var turn := Basis(x, z.cross(x), z)
			var mid := (a + b) * 0.5
			var l := a.distance_to(b) * 0.5 + 0.05
			var top := -0.02
			_box(body, turn, mid + Vector3(0, top - 0.4, 0), Vector3(l, 0.4, wide + 0.4))
			for s: float in [-1.0, 1.0]:
				if float(deck["foot"]) > 0.0:
					_box(body, turn, mid + z * s * (wide - float(deck["foot"]) * 0.5) + Vector3(0, 0.05, 0), Vector3(l, 0.06, float(deck["foot"]) * 0.5))
				_box(body, turn, mid + z * s * (wide + 0.22) + Vector3(0, 0.4, 0), Vector3(l, 0.7, 0.2))
			if style == "dam":
				_box(body, turn, mid + Vector3(0, -24.0, 0), Vector3(l, 23.0, 3.6))
	PhysicsServer3D.body_set_space(body, space)


func _box(body: RID, turn: Basis, at: Vector3, half: Vector3) -> void:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, half)
	PhysicsServer3D.body_add_shape(body, shape, Transform3D(turn, at))
	_physics.append(shape)


func _exit_tree() -> void:
	for rid in _rids:
		RenderingServer.free_rid(rid)
	for rid in _physics:
		PhysicsServer3D.free_rid(rid)
	_rids.clear()
	_physics.clear()
	_keep.clear()
