class_name InteriorDoorsteps
extends Node3D
## Finds the doors near the player that will not open and lets them answer. Houses with rooms are left out as long as
## nothing is wrong with them: their own doors come when the player does.

const TABLE := "res://resources/interiors/doorsteps.res"
const MOST := 4
const NEAR := 3.6                  ## Metres from a door.
const AROUND := 30.0               ## Middle of the largest building with a door.
const HOT_FOR := 100.0             ## Seconds after the last hit.

var _models: Dictionary = {}
var _doors := PackedFloat32Array()
var _kinds: Array[StringName] = []
var _steps: Array[InteriorDoorstep] = []
var _hurt: Dictionary[int, int] = {}


func _init() -> void:
	name = "Doorsteps"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var table := (load(TABLE) as WorldTables).data
	_models = table["models"]
	_doors = InteriorStore.floats(table, "doors")
	for kind: String in _models:
		_kinds.append(StringName(kind))
	for i in MOST:
		var step := InteriorDoorstep.new()
		step.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(step)
		_steps.append(step)
	Events.object_hurt.connect(func(id: int, _burnt: float, _wrecked: bool) -> void: _hurt[id] = Time.get_ticks_msec())


## `opens` tells whether a building has rooms or will have them.
func look_round(eye: Vector3, opens: Callable) -> void:
	var found: Array[Dictionary] = []
	for object in Game.world.find_objects(_kinds, eye, AROUND):
		if object.wrecked or object.moved:
			continue
		var at := object.place.affine_inverse() * eye
		if absf(at.x) > object.size.x * 0.5 + NEAR or absf(at.z) > object.size.z * 0.5 + NEAR or opens.call(object):
			continue
		var span: Array = _models[String(object.kind)]
		for i in range(int(span[0]), int(span[0]) + int(span[1])):
			var o := i * 7
			var foot := Vector3(_doors[o], _doors[o + 1], _doors[o + 2])
			var far := foot.distance_to(at)
			if far < NEAR:
				var into := Transform3D(Basis.looking_at(Vector3(_doors[o + 3], 0.0, _doors[o + 4])), foot)
				found.append({"far": far, "into": object.place * into, "size": Vector2(_doors[o + 5], _doors[o + 6]), "object": object})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	for i in MOST:
		if i >= found.size():
			_steps[i].put_away()
			continue
		var object: WorldObject = found[i]["object"]
		var words := _words(object)
		_steps[i].show_at(found[i]["into"], found[i]["size"], words[0], words[1])


func put_away() -> void:
	for step in _steps:
		step.put_away()


func _words(object: WorldObject) -> PackedStringArray:
	if object.burnt > 0.0 and Time.get_ticks_msec() - int(_hurt.get(object.id, -1000000)) < HOT_FOR * 1000.0:
		return ["Too hot", "The handle is too hot to touch."]
	if object.burnt >= 0.3:
		return ["Door is jammed", "The heat has warped the frame."]
	if String(object.kind).begins_with("shop") or String(object.kind).begins_with("pub"):
		return ["Closed", "Closed. The door is locked."]
	return ["Locked", "Locked. Nobody answers."]
